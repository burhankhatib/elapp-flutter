import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../core/config/app_config.dart';
import 'clerk_auth_models.dart';

/// Abstraction over secure key-value storage so Keychain/Keystore can be mocked cleanly in tests.
abstract class SecureKeyStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecureKeyStore implements SecureKeyStore {
  const FlutterSecureKeyStore([
    this._storage = const FlutterSecureStorage(
      aOptions: AndroidOptions(),
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device,
      ),
    ),
  ]);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Native Clerk Frontend API (`?_is_native=1`) + Single-Use Sign-In Ticket OAuth service.
///
/// Solves Flutter's beta `clerk_flutter` limitation by talking directly to Clerk's stable
/// Native Frontend API while storing client credentials in hardware-backed Keychain / Keystore.
class ClerkAuthService {
  ClerkAuthService({
    required SecureKeyStore keyStore,
    http.Client? httpClient,
    String? clerkFapiBaseUrlOverride,
  })  : _keyStore = keyStore,
        _http = httpClient ?? http.Client(),
        _fapiBaseOverride = clerkFapiBaseUrlOverride;

  final SecureKeyStore _keyStore;
  final http.Client _http;
  final String? _fapiBaseOverride;
  static const Uuid _uuid = Uuid();

  static const String _guestIdKey = 'elapp_guest_id_v1';
  static const String _clerkClientTokenKey = 'elapp_clerk_client_token_v1';
  static const String _clerkSessionIdKey = 'elapp_clerk_session_id_v1';
  static const String _clerkCachedUserKey = 'elapp_clerk_user_snapshot_v1';
  static const String _oauthPendingStateKey = 'elapp_clerk_oauth_state_v1';

  String? _cachedSessionJwt;
  DateTime? _cachedSessionJwtExpiresAt;

  String? get _fapiBaseUrl =>
      _fapiBaseOverride ?? AppConfig.clerkFrontendApiBaseUrl;

  bool get isClerkConfigured => _fapiBaseUrl != null;

  /// Ensures a stable, cryptographically random `guest_<uuid>` exists in secure storage.
  Future<String> getOrCreateGuestId() async {
    final existing = await _keyStore.read(_guestIdKey);
    if (existing != null &&
        RegExp(r'^guest_[a-zA-Z0-9_-]{8,128}$').hasMatch(existing)) {
      return existing;
    }
    final generated = 'guest_${_uuid.v4().replaceAll('-', '')}';
    await _keyStore.write(_guestIdKey, generated);
    return generated;
  }

  /// Restores any saved Clerk native session on app boot and refreshes user state from Clerk FAPI.
  Future<({ClerkUserProfile? user, String? sessionId})> restoreSession() async {
    final clientToken = await _keyStore.read(_clerkClientTokenKey);
    if (clientToken == null || clientToken.isEmpty || !isClerkConfigured) {
      return (user: null, sessionId: null);
    }

    try {
      final response = await _fapiRequest(
        method: 'GET',
        path: '/v1/client',
      );
      return await _extractAndPersistActiveSession(response);
    } catch (_) {
      // If offline during boot, fall back to cached user snapshot while keeping client token
      final cachedSessionId = await _keyStore.read(_clerkSessionIdKey);
      final cachedUserRaw = await _keyStore.read(_clerkCachedUserKey);
      if (cachedSessionId != null && cachedUserRaw != null) {
        try {
          final decoded = jsonDecode(cachedUserRaw) as Map<String, dynamic>;
          return (
            user: ClerkUserProfile.fromClerkJson(decoded),
            sessionId: cachedSessionId,
          );
        } catch (_) {}
      }
      return (user: null, sessionId: null);
    }
  }

  /// Mints or returns a valid short-lived Clerk Session JWT (`Authorization: Bearer <jwt>`)
  /// for calls to `https://elapp.ai/api/*`. Refreshes proactively 12s before expiry.
  Future<String?> getValidSessionJwt({String? sessionId}) async {
    final now = DateTime.now();
    if (_cachedSessionJwt != null &&
        _cachedSessionJwtExpiresAt != null &&
        now.isBefore(
          _cachedSessionJwtExpiresAt!.subtract(const Duration(seconds: 12)),
        )) {
      return _cachedSessionJwt;
    }

    final activeSessionId =
        sessionId ?? await _keyStore.read(_clerkSessionIdKey);
    if (activeSessionId == null ||
        activeSessionId.isEmpty ||
        !isClerkConfigured) {
      return null;
    }

    final json = await _fapiRequest(
      method: 'POST',
      path: '/v1/client/sessions/$activeSessionId/tokens',
    );

    final jwt = (json['jwt'] as String?) ??
        ((json['response'] is Map<String, dynamic>)
            ? (json['response'] as Map<String, dynamic>)['jwt'] as String?
            : null);

    if (jwt == null || jwt.isEmpty) {
      return null;
    }

    _cachedSessionJwt = jwt;
    _cachedSessionJwtExpiresAt =
        _parseJwtExpiry(jwt) ?? now.add(const Duration(seconds: 55));
    return jwt;
  }

  /// Native Email + Password Sign-In (with automatic 2FA / Email OTP detection).
  Future<AuthStepOutcome> signInWithPassword({
    required String email,
    required String password,
  }) async {
    _requireClerkConfigured();
    final json = await _fapiRequest(
      method: 'POST',
      path: '/v1/client/sign_ins',
      formBody: {
        'identifier': email.trim(),
        'password': password,
        'strategy': 'password',
      },
    );

    return _handleSignInPayload(
      json,
      email: email.trim(),
      password: password,
    );
  }

  /// Requests a passwordless 6-digit Email OTP code for Sign-In.
  Future<AuthStepOutcome> sendSignInEmailCode({required String email}) async {
    _requireClerkConfigured();
    final createJson = await _fapiRequest(
      method: 'POST',
      path: '/v1/client/sign_ins',
      formBody: {'identifier': email.trim()},
    );
    final signInObj = _unwrapResponseObject(createJson);
    final signInId = signInObj['id'] as String? ?? '';
    final emailAddressId = _findEmailFactorId(signInObj['supported_first_factors']);
    if (signInId.isEmpty || emailAddressId == null) {
      throw const ClerkAuthException(
        'Email code sign-in is not enabled for this account.',
      );
    }

    await _fapiRequest(
      method: 'POST',
      path: '/v1/client/sign_ins/$signInId/prepare_first_factor',
      formBody: {
        'strategy': 'email_code',
        'email_address_id': emailAddressId,
      },
    );

    return AuthStepOutcome.needsCode(
      kind: PendingVerificationKind.signInFirstFactorEmailCode,
      attemptId: signInId,
      email: email.trim(),
    );
  }

  /// Native Email + Password Sign-Up (triggers 6-digit email verification when required).
  Future<AuthStepOutcome> signUpWithPassword({
    required String email,
    required String password,
    String? firstName,
    String? lastName,
  }) async {
    _requireClerkConfigured();
    final json = await _fapiRequest(
      method: 'POST',
      path: '/v1/client/sign_ups',
      formBody: {
        'email_address': email.trim(),
        'password': password,
        if (firstName != null && firstName.trim().isNotEmpty)
          'first_name': firstName.trim(),
        if (lastName != null && lastName.trim().isNotEmpty)
          'last_name': lastName.trim(),
      },
    );

    final signUpObj = _unwrapResponseObject(json);
    final status = signUpObj['status'] as String? ?? '';
    final signUpId = signUpObj['id'] as String? ?? '';

    if (status == 'complete') {
      final session = await _extractAndPersistActiveSession(json);
      return AuthStepOutcome.completed(
        user: session.user!,
        sessionId: session.sessionId!,
      );
    }

    if (signUpId.isNotEmpty) {
      await _fapiRequest(
        method: 'POST',
        path: '/v1/client/sign_ups/$signUpId/prepare_verification',
        formBody: {'strategy': 'email_code'},
      );
      return AuthStepOutcome.needsCode(
        kind: PendingVerificationKind.signUpEmailCode,
        attemptId: signUpId,
        email: email.trim(),
      );
    }

    throw const ClerkAuthException('Additional sign-up verification required.');
  }

  /// Verifies a 6-digit email code for Sign-In (1FA or 2FA) or Sign-Up.
  Future<AuthStepOutcome> verifyEmailCode({
    required PendingVerificationKind kind,
    required String attemptId,
    required String code,
  }) async {
    _requireClerkConfigured();
    final cleanCode = code.trim();
    late final Map<String, dynamic> json;

    switch (kind) {
      case PendingVerificationKind.signInFirstFactorEmailCode:
        json = await _fapiRequest(
          method: 'POST',
          path: '/v1/client/sign_ins/$attemptId/attempt_first_factor',
          formBody: {'strategy': 'email_code', 'code': cleanCode},
        );
        break;
      case PendingVerificationKind.signInSecondFactorEmailCode:
        json = await _fapiRequest(
          method: 'POST',
          path: '/v1/client/sign_ins/$attemptId/attempt_second_factor',
          formBody: {'strategy': 'email_code', 'code': cleanCode},
        );
        break;
      case PendingVerificationKind.signUpEmailCode:
        json = await _fapiRequest(
          method: 'POST',
          path: '/v1/client/sign_ups/$attemptId/attempt_verification',
          formBody: {'strategy': 'email_code', 'code': cleanCode},
        );
        break;
      case PendingVerificationKind.none:
        throw const ClerkAuthException('No verification is currently pending.');
    }

    final obj = _unwrapResponseObject(json);
    if (obj['status'] == 'complete') {
      final session = await _extractAndPersistActiveSession(json);
      if (session.user != null && session.sessionId != null) {
        return AuthStepOutcome.completed(
          user: session.user!,
          sessionId: session.sessionId!,
        );
      }
    }

    throw const ClerkAuthException('Verification code could not be completed.');
  }

  /// Launches EL App's `/mobile-auth` Clerk SSO flow (Google, Apple, Passkey) in a secure
  /// system browser tab (`SFSafariViewController` / Chrome Custom Tabs) with CSRF `state`.
  Future<void> startBrowserSsoFlow({
    required String languageCode,
    bool isSignUp = false,
  }) async {
    _requireClerkConfigured();
    final stateNonce = 'st_${_uuid.v4().replaceAll('-', '')}';
    await _keyStore.write(_oauthPendingStateKey, stateNonce);

    final platformTag = switch (defaultTargetPlatform) {
      TargetPlatform.iOS => 'ios',
      TargetPlatform.android => 'android',
      _ => 'other',
    };

    final uri = Uri.parse('${AppConfig.apiBaseUrl}/mobile-auth').replace(
      queryParameters: {
        'state': stateNonce,
        'mode': isSignUp ? 'sign-up' : 'sign-in',
        'lang': languageCode,
        if (platformTag != 'other') 'platform': platformTag,
      },
    );

    final launched = await launchUrl(
      uri,
      mode: LaunchMode.inAppBrowserView,
    );
    if (!launched) {
      final fallbackLaunched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!fallbackLaunched) {
        throw const ClerkAuthException('Could not open authentication browser.');
      }
    }
  }

  /// Consumes `https://elapp.ai/oauth-callback?ticket=<single_use_ticket>&state=<nonce>`
  /// (verified Android App Link / Universal Link, or `elapp://oauth-callback` iOS fallback),
  /// validates the CSRF `state`, and exchanges the ticket for a native Clerk session.
  Future<({ClerkUserProfile user, String sessionId})> completeOAuthTicketHandoff(
    Uri callbackUri,
  ) async {
    _requireClerkConfigured();
    final ticket = callbackUri.queryParameters['ticket']?.trim() ?? '';
    final returnedState = callbackUri.queryParameters['state']?.trim() ?? '';

    if (ticket.isEmpty) {
      throw const ClerkAuthException('Missing sign-in ticket in callback URL.');
    }

    final expectedState = await _keyStore.read(_oauthPendingStateKey);
    await _keyStore.delete(_oauthPendingStateKey);

    if (expectedState == null ||
        expectedState.isEmpty ||
        expectedState != returnedState) {
      throw const ClerkAuthException(
        'Security check failed (OAuth state mismatch). Please try signing in again.',
      );
    }

    // Close in-app browser sheet if still visible on iOS/Android
    try {
      await closeInAppWebView();
    } catch (_) {}

    final json = await _fapiRequest(
      method: 'POST',
      path: '/v1/client/sign_ins',
      formBody: {
        'strategy': 'ticket',
        'ticket': ticket,
      },
    );

    final session = await _extractAndPersistActiveSession(json);
    if (session.user == null || session.sessionId == null) {
      throw const ClerkAuthException(
        'Sign-in ticket accepted, but no active Clerk session was created.',
      );
    }
    return (user: session.user!, sessionId: session.sessionId!);
  }

  Future<void> signOut() async {
    final sessionId = await _keyStore.read(_clerkSessionIdKey);
    if (isClerkConfigured && sessionId != null && sessionId.isNotEmpty) {
      try {
        await _fapiRequest(
          method: 'POST',
          path: '/v1/client/sessions/$sessionId/remove',
        );
      } catch (_) {}
    }
    _cachedSessionJwt = null;
    _cachedSessionJwtExpiresAt = null;
    await _keyStore.delete(_clerkClientTokenKey);
    await _keyStore.delete(_clerkSessionIdKey);
    await _keyStore.delete(_clerkCachedUserKey);
    await _keyStore.delete(_oauthPendingStateKey);
  }

  Future<AuthStepOutcome> _handleSignInPayload(
    Map<String, dynamic> json, {
    required String email,
    String? password,
  }) async {
    final signInObj = _unwrapResponseObject(json);
    final status = signInObj['status'] as String? ?? '';
    final signInId = signInObj['id'] as String? ?? '';

    if (status == 'complete') {
      final session = await _extractAndPersistActiveSession(json);
      if (session.user != null && session.sessionId != null) {
        return AuthStepOutcome.completed(
          user: session.user!,
          sessionId: session.sessionId!,
        );
      }
    }

    if (status == 'needs_first_factor' && signInId.isNotEmpty) {
      final factors = signInObj['supported_first_factors'];
      if (_hasStrategy(factors, 'password') &&
          password != null &&
          password.isNotEmpty) {
        final factorJson = await _fapiRequest(
          method: 'POST',
          path: '/v1/client/sign_ins/$signInId/attempt_first_factor',
          formBody: {
            'strategy': 'password',
            'password': password,
          },
        );
        return _handleSignInPayload(factorJson, email: email);
      }
      throw const ClerkAuthException(
        'This account uses Google or a one-time email code (no password set). Tap "Continue with Google" or "Email me a one-time sign-in code".',
      );
    }

    if (status == 'needs_second_factor' && signInId.isNotEmpty) {
      await _fapiRequest(
        method: 'POST',
        path: '/v1/client/sign_ins/$signInId/prepare_second_factor',
        formBody: {'strategy': 'email_code'},
      );
      return AuthStepOutcome.needsCode(
        kind: PendingVerificationKind.signInSecondFactorEmailCode,
        attemptId: signInId,
        email: email,
      );
    }

    throw const ClerkAuthException(
      'Additional verification is required. Tap "Continue with Google" or "Email me a one-time sign-in code".',
    );
  }

  bool _hasStrategy(Object? factors, String strategy) {
    if (factors is! List) return false;
    for (final factor in factors) {
      if (factor is Map<String, dynamic> && factor['strategy'] == strategy) {
        return true;
      }
    }
    return false;
  }

  String? _findEmailFactorId(Object? factors) {
    if (factors is! List) return null;
    for (final factor in factors) {
      if (factor is Map<String, dynamic> &&
          factor['strategy'] == 'email_code' &&
          factor['email_address_id'] is String) {
        return factor['email_address_id'] as String;
      }
    }
    return null;
  }

  Map<String, dynamic> _unwrapResponseObject(Map<String, dynamic> json) {
    final resp = json['response'];
    if (resp is Map<String, dynamic>) return resp;
    return json;
  }

  Future<({ClerkUserProfile? user, String? sessionId})>
      _extractAndPersistActiveSession(Map<String, dynamic> json) async {
    Map<String, dynamic>? clientObj;
    if (json['client'] is Map<String, dynamic>) {
      clientObj = json['client'] as Map<String, dynamic>;
    } else if (json['response'] is Map<String, dynamic>) {
      final resp = json['response'] as Map<String, dynamic>;
      if (resp['sessions'] is List) {
        clientObj = resp;
      }
    }

    if (clientObj == null) {
      final refreshed = await _fapiRequest(method: 'GET', path: '/v1/client');
      clientObj = (refreshed['response'] as Map<String, dynamic>?) ??
          (refreshed['client'] as Map<String, dynamic>?);
    }

    if (clientObj == null) return (user: null, sessionId: null);

    final lastActiveId = clientObj['last_active_session_id'] as String?;
    final sessions = clientObj['sessions'];
    Map<String, dynamic>? chosenSession;

    if (sessions is List) {
      for (final s in sessions) {
        if (s is Map<String, dynamic>) {
          final status = s['status'] as String? ?? '';
          if (lastActiveId != null && s['id'] == lastActiveId) {
            chosenSession = s;
            break;
          }
          if (status == 'active' && chosenSession == null) {
            chosenSession = s;
          }
        }
      }
    }

    if (chosenSession == null) {
      return (user: null, sessionId: null);
    }

    final sessionId = chosenSession['id'] as String? ?? '';
    final userJson = chosenSession['user'];
    if (sessionId.isEmpty || userJson is! Map<String, dynamic>) {
      return (user: null, sessionId: null);
    }

    final profile = ClerkUserProfile.fromClerkJson(userJson);
    await _keyStore.write(_clerkSessionIdKey, sessionId);
    await _keyStore.write(_clerkCachedUserKey, jsonEncode(profile.toJson()));

    // Check if Clerk embedded a last_active_token JWT right inside the session payload
    final lastToken = chosenSession['last_active_token'];
    if (lastToken is Map<String, dynamic> && lastToken['jwt'] is String) {
      final jwt = lastToken['jwt'] as String;
      if (jwt.isNotEmpty) {
        _cachedSessionJwt = jwt;
        _cachedSessionJwtExpiresAt =
            _parseJwtExpiry(jwt) ?? DateTime.now().add(const Duration(seconds: 55));
      }
    }

    return (user: profile, sessionId: sessionId);
  }

  Future<Map<String, dynamic>> _fapiRequest({
    required String method,
    required String path,
    Map<String, String>? formBody,
  }) async {
    final base = _fapiBaseUrl;
    if (base == null) {
      throw const ClerkAuthException(
        'CLERK_PUBLISHABLE_KEY is not configured yet. Add your elapp.ai Clerk publishable key to .env.json.',
      );
    }

    final uri = Uri.parse('$base$path').replace(
      queryParameters: {'_is_native': '1'},
    );

    final storedClientToken = await _keyStore.read(_clerkClientTokenKey);
    final headers = <String, String>{
      'Accept': 'application/json',
      if (formBody != null)
        'Content-Type': 'application/x-www-form-urlencoded; charset=utf-8',
      if (storedClientToken != null && storedClientToken.isNotEmpty)
        'Authorization': storedClientToken,
    };

    late final http.Response response;
    if (method == 'GET') {
      response = await _http.get(uri, headers: headers);
    } else if (method == 'DELETE') {
      response = await _http.delete(uri, headers: headers);
    } else {
      response = await _http.post(
        uri,
        headers: headers,
        body: formBody,
      );
    }

    final rotatedAuth = response.headers['authorization'] ??
        response.headers['Authorization'];
    if (rotatedAuth != null && rotatedAuth.trim().isNotEmpty) {
      await _keyStore.write(_clerkClientTokenKey, rotatedAuth.trim());
    }

    Map<String, dynamic> decoded = const {};
    if (response.body.isNotEmpty) {
      try {
        final raw = jsonDecode(response.body);
        if (raw is Map<String, dynamic>) decoded = raw;
      } catch (_) {}
    }

    if (response.statusCode >= 400) {
      final errors = decoded['errors'];
      if (errors is List && errors.isNotEmpty && errors.first is Map) {
        final first = errors.first as Map;
        final code = first['code'] as String? ?? '';
        if (code == 'strategy_for_user_invalid' ||
            code == 'form_password_not_set') {
          throw const ClerkAuthException(
            'This account signs in with Google or a one-time email code (no password set). Tap "Continue with Google" or "Email me a one-time sign-in code".',
          );
        }
        final msg = (first['long_message'] as String?) ??
            (first['message'] as String?) ??
            'Authentication request failed (${response.statusCode})';
        throw ClerkAuthException(msg);
      }
      throw ClerkAuthException(
        'Authentication request failed (${response.statusCode})',
      );
    }

    return decoded;
  }

  void _requireClerkConfigured() {
    if (!isClerkConfigured) {
      throw const ClerkAuthException(
        'Clerk publishable key is not set. Pass --dart-define-from-file=.env.json with CLERK_PUBLISHABLE_KEY from your elapp.ai Clerk dashboard.',
      );
    }
  }

  DateTime? _parseJwtExpiry(String jwt) {
    final segments = jwt.split('.');
    if (segments.length != 3) return null;
    try {
      final payloadJson =
          utf8.decode(base64Url.decode(base64Url.normalize(segments[1])));
      final payload = jsonDecode(payloadJson);
      if (payload is Map<String, dynamic> && payload['exp'] is num) {
        final expSeconds = (payload['exp'] as num).toInt();
        return DateTime.fromMillisecondsSinceEpoch(expSeconds * 1000);
      }
    } catch (_) {}
    return null;
  }
}

class AuthStepOutcome {
  const AuthStepOutcome._({
    required this.isComplete,
    this.user,
    this.sessionId,
    this.pendingKind = PendingVerificationKind.none,
    this.attemptId,
    this.email,
  });

  factory AuthStepOutcome.completed({
    required ClerkUserProfile user,
    required String sessionId,
  }) =>
      AuthStepOutcome._(
        isComplete: true,
        user: user,
        sessionId: sessionId,
      );

  factory AuthStepOutcome.needsCode({
    required PendingVerificationKind kind,
    required String attemptId,
    required String email,
  }) =>
      AuthStepOutcome._(
        isComplete: false,
        pendingKind: kind,
        attemptId: attemptId,
        email: email,
      );

  final bool isComplete;
  final ClerkUserProfile? user;
  final String? sessionId;
  final PendingVerificationKind pendingKind;
  final String? attemptId;
  final String? email;
}
