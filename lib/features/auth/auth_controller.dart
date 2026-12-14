import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_language.dart';
import '../../core/network/elapp_api_client.dart';
import '../../core/storage/offline_cache_service.dart';
import 'clerk_auth_models.dart';
import 'clerk_auth_service.dart';

/// Holds the latest `/api/preferences` payload fetched on sign-in or session restore
/// so Bible, Chat, and Study controllers synchronize reactively without circular imports.
class SyncedPreferencesNotifier extends Notifier<Map<String, dynamic>?> {
  @override
  Map<String, dynamic>? build() => null;

  void setPreferences(Map<String, dynamic>? prefs) {
    state = prefs == null ? null : Map<String, dynamic>.unmodifiable(prefs);
  }
}

final syncedPreferencesProvider =
    NotifierProvider<SyncedPreferencesNotifier, Map<String, dynamic>?>(
  SyncedPreferencesNotifier.new,
);

final secureKeyStoreProvider = Provider<SecureKeyStore>((ref) {
  return const FlutterSecureKeyStore();
});

final clerkAuthServiceProvider = Provider<ClerkAuthService>((ref) {
  final store = ref.watch(secureKeyStoreProvider);
  return ClerkAuthService(keyStore: store);
});

class AuthController extends Notifier<AuthSessionState> {
  @override
  AuthSessionState build() {
    Future.microtask(_bootstrap);
    return const AuthSessionState(
      isInitialized: false,
      guestId: 'guest_initializing',
    );
  }

  ClerkAuthService get _service => ref.read(clerkAuthServiceProvider);

  Future<void> _bootstrap() async {
    try {
      final guestId = await _service.getOrCreateGuestId();
      final restored = await _service.restoreSession();
      if (!ref.mounted) return;
      state = AuthSessionState(
        isInitialized: true,
        guestId: guestId,
        user: restored.user,
        activeSessionId: restored.sessionId,
      );

      if (restored.user != null && restored.sessionId != null) {
        await _syncRemotePreferences();
      }
    } catch (_) {
      if (!ref.mounted) return;
      state = const AuthSessionState(
        isInitialized: true,
        guestId: 'guest_fallback',
      );
    }
  }

  /// Resolves a fresh Clerk Bearer JWT (when signed in) + stable `guestId` for API calls.
  Future<({String? bearerToken, String guestId})> resolveApiCredentials() async {
    var guestId = state.guestId;
    if (guestId == 'guest_initializing') {
      guestId = await _service.getOrCreateGuestId();
    }
    if (!state.isSignedIn) {
      return (bearerToken: null, guestId: guestId);
    }
    try {
      final token = await _service.getValidSessionJwt(
        sessionId: state.activeSessionId,
      );
      return (bearerToken: token, guestId: guestId);
    } catch (_) {
      return (bearerToken: null, guestId: guestId);
    }
  }

  Future<bool> signInWithPassword({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final outcome = await _service.signInWithPassword(
        email: email,
        password: password,
      );
      return await _applyOutcome(outcome);
    } catch (err) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: _cleanError(err),
      );
      return false;
    }
  }

  Future<bool> sendEmailOtpCode({required String email}) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final outcome = await _service.sendSignInEmailCode(email: email);
      return await _applyOutcome(outcome);
    } catch (err) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: _cleanError(err),
      );
      return false;
    }
  }

  Future<bool> signUpWithPassword({
    required String email,
    required String password,
    String? firstName,
    String? lastName,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final outcome = await _service.signUpWithPassword(
        email: email,
        password: password,
        firstName: firstName,
        lastName: lastName,
      );
      return await _applyOutcome(outcome);
    } catch (err) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: _cleanError(err),
      );
      return false;
    }
  }

  Future<bool> verifyPendingCode(String code) async {
    final attemptId = state.pendingAttemptId;
    if (state.pendingVerification == PendingVerificationKind.none ||
        attemptId == null) {
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final outcome = await _service.verifyEmailCode(
        kind: state.pendingVerification,
        attemptId: attemptId,
        code: code,
      );
      return await _applyOutcome(outcome);
    } catch (err) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: _cleanError(err),
      );
      return false;
    }
  }

  Future<void> startBrowserSso({bool isSignUp = false}) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final lang = ref.read(appLanguageProvider);
      await _service.startBrowserSsoFlow(
        languageCode: lang.code,
        isSignUp: isSignUp,
      );
      state = state.copyWith(isBusy: false);
    } catch (err) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: _cleanError(err),
      );
    }
  }

  Future<bool> handleOAuthDeepLink(Uri uri) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final completed = await _service.completeOAuthTicketHandoff(uri);
      state = state.copyWith(
        isBusy: false,
        user: completed.user,
        activeSessionId: completed.sessionId,
        clearPending: true,
        clearError: true,
      );
      await _syncRemotePreferences();
      return true;
    } catch (err) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: _cleanError(err),
      );
      return false;
    }
  }

  void cancelPendingVerification() {
    state = state.copyWith(clearPending: true, clearError: true);
  }

  Future<void> signOut() async {
    state = state.copyWith(isBusy: true, clearError: true);
    await _service.signOut();
    await ref.read(offlineCacheServiceProvider).clearPersonalCaches();
    ref.read(syncedPreferencesProvider.notifier).setPreferences(null);
    state = state.copyWith(
      isBusy: false,
      clearUser: true,
      clearSessionId: true,
      clearPending: true,
    );
  }

  Future<void> deleteAccountPermanently() async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      await ref.read(elAppApiClientProvider).deleteAccountPermanently();
      await _service.signOut();
      await ref.read(offlineCacheServiceProvider).clearPersonalCaches();
      ref.read(syncedPreferencesProvider.notifier).setPreferences(null);
      state = state.copyWith(
        isBusy: false,
        clearUser: true,
        clearSessionId: true,
        clearPending: true,
      );
    } catch (err) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: _cleanError(err),
      );
      rethrow;
    }
  }

  Future<bool> _applyOutcome(AuthStepOutcome outcome) async {
    if (outcome.isComplete &&
        outcome.user != null &&
        outcome.sessionId != null) {
      state = state.copyWith(
        isBusy: false,
        user: outcome.user,
        activeSessionId: outcome.sessionId,
        clearPending: true,
        clearError: true,
      );
      await _syncRemotePreferences();
      return true;
    }
    state = state.copyWith(
      isBusy: false,
      pendingVerification: outcome.pendingKind,
      pendingAttemptId: outcome.attemptId,
      pendingEmail: outcome.email,
      clearError: true,
    );
    return false;
  }

  Future<void> _syncRemotePreferences() async {
    try {
      final prefs = await ref.read(elAppApiClientProvider).fetchPreferences();
      final remoteLang = prefs['interface_language'] as String?;
      if (remoteLang != null && remoteLang.isNotEmpty) {
        await ref
            .read(appLanguageProvider.notifier)
            .setLanguage(AppLanguage.fromCode(remoteLang));
      }
      final remoteTheme = prefs['theme_mode'] as String?;
      if (remoteTheme != null && remoteTheme.isNotEmpty) {
        final mode = switch (remoteTheme) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          'system' => ThemeMode.system,
          _ => null,
        };
        if (mode != null) {
          await ref.read(appThemeModeProvider.notifier).setThemeMode(mode);
        }
      }
      ref.read(syncedPreferencesProvider.notifier).setPreferences(prefs);
    } catch (_) {}
  }

  String _cleanError(Object err) {
    if (err is ClerkAuthException) return err.message;
    if (err is ElAppApiException) return err.message;
    return err.toString();
  }
}

final authControllerProvider =
    NotifierProvider<AuthController, AuthSessionState>(AuthController.new);

final elAppApiClientProvider = Provider<ElAppApiClient>((ref) {
  return ElAppApiClient(
    credentialResolver: () =>
        ref.read(authControllerProvider.notifier).resolveApiCredentials(),
  );
});
