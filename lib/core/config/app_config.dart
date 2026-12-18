import 'dart:convert';

/// Compile-time and runtime configuration for EL App Mobile.
///
/// Configure custom overrides via `--dart-define` or `--dart-define-from-file=.env.json`.
/// Never store backend secret keys (`CLERK_SECRET_KEY`, `SUPABASE_SERVICE_ROLE_KEY`,
/// `OPENAI_API_KEY`, or `ahgpt_live_*`) in client configuration.
class AppConfig {
  const AppConfig._();

  static const String appName = 'EL App';
  static const String appNameArabic = 'ال أپ';
  static const String bundleId = 'ai.elapp.app';
  static const String appVersion = String.fromEnvironment(
    'FLUTTER_BUILD_NAME',
    defaultValue: '1.0.7',
  );
  static const int appBuildNumber = int.fromEnvironment(
    'FLUTTER_BUILD_NUMBER',
    defaultValue: 8,
  );
  static String get appVersionLabel => 'v$appVersion (Build $appBuildNumber)';

  /// Verified Android App Links & iOS Universal Links hosts (`/.well-known/assetlinks.json`).
  static const String appLinkHost = 'elapp.ai';
  static const Set<String> verifiedAppLinkHosts = {
    'elapp.ai',
    'www.elapp.ai',
  };
  static const String oauthCallbackPath = '/oauth-callback';
  static const String oauthAppLinkUri = 'https://elapp.ai/oauth-callback';

  /// Legacy / iOS custom URL scheme fallback (`Info.plist` `CFBundleURLSchemes`).
  static const String deepLinkScheme = 'elapp';
  static const String oauthCallbackHost = 'oauth-callback';
  static const String oauthCallbackUri = 'elapp://oauth-callback';

  /// Returns `true` when [uri] carries a verified `elapp.ai` / `www.elapp.ai` (or configured API host) web link.
  static bool isVerifiedWebDeepLink(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'https' && scheme != 'http') return false;
    final host = uri.host.toLowerCase();
    if (verifiedAppLinkHosts.contains(host)) return true;
    final configuredHost = Uri.tryParse(apiBaseUrl)?.host.toLowerCase() ?? '';
    return configuredHost.isNotEmpty && host == configuredHost;
  }

  /// Returns `true` when [uri] is an OAuth / Clerk SSO ticket callback via either
  /// verified HTTPS App Links (`https://elapp.ai/oauth-callback?...`) or the iOS custom scheme (`elapp://oauth-callback?...`).
  static bool isOAuthCallbackUri(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    if (scheme == deepLinkScheme) {
      return uri.host.toLowerCase() == oauthCallbackHost ||
          uri.path == oauthCallbackPath ||
          uri.path.startsWith('$oauthCallbackPath/');
    }
    if (isVerifiedWebDeepLink(uri)) {
      return uri.path == oauthCallbackPath ||
          uri.path.startsWith('$oauthCallbackPath/');
    }
    return false;
  }

  /// Returns `true` when [uri] is a verified `/chat` workspace or shared worship song App Link.
  static bool isChatDeepLinkUri(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    if (scheme == deepLinkScheme) {
      return uri.host.toLowerCase() == 'chat' ||
          uri.path == '/chat' ||
          uri.path.startsWith('/chat/');
    }
    if (isVerifiedWebDeepLink(uri)) {
      return uri.path == '/chat' || uri.path.startsWith('/chat/');
    }
    return false;
  }

  /// Public production Clerk publishable key for `https://clerk.elapp.ai`.
  static const String defaultClerkPublishableKey =
      'pk_live_Y2xlcmsuZWxhcHAuYWkk';

  static const String _rawApiUrl = String.fromEnvironment(
    'ELAPP_API_URL',
    defaultValue: 'https://elapp.ai',
  );

  static const String _envClerkPublishableKey = String.fromEnvironment(
    'CLERK_PUBLISHABLE_KEY',
    defaultValue: defaultClerkPublishableKey,
  );

  /// Active Clerk publishable key. Automatically falls back to [defaultClerkPublishableKey]
  /// if `--dart-define` or `.env.json` supplies an empty string or placeholder value.
  static String get clerkPublishableKey {
    final candidate = _envClerkPublishableKey.trim();
    if (decodeClerkFrontendApiHost(candidate) != null) {
      return candidate;
    }
    return defaultClerkPublishableKey;
  }

  /// Normalized base origin without trailing slash (e.g. `https://elapp.ai`).
  static String get apiBaseUrl {
    final trimmed = _rawApiUrl.trim();
    if (trimmed.isEmpty) return 'https://elapp.ai';
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  /// Resolves relative asset paths (such as `/uploads/...` or `/images/...`), preserves
  /// `data:image/...;base64,...` data URIs untouched, and safely percent-encodes raw
  /// spaces or Arabic characters in HTTP(S) media URLs.
  static String resolveUrl(String pathOrUrl) {
    final trimmed = pathOrUrl.trim();
    if (trimmed.isEmpty) return apiBaseUrl;
    if (trimmed.startsWith('data:')) {
      return trimmed;
    }
    String rawUrl;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      rawUrl = trimmed;
    } else if (trimmed.startsWith('/')) {
      rawUrl = '$apiBaseUrl$trimmed';
    } else {
      rawUrl = '$apiBaseUrl/$trimmed';
    }
    return safeEncodeUrl(rawUrl);
  }

  /// Safely encodes spaces and non-ASCII characters (such as Arabic filenames in
  /// audio or cover URLs) without double-encoding existing `%XX` sequences.
  static String safeEncodeUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty || trimmed.startsWith('data:')) return trimmed;
    try {
      final decoded = Uri.decodeFull(trimmed);
      return Uri.encodeFull(decoded);
    } catch (_) {
      return Uri.encodeFull(trimmed);
    }
  }

  /// Whether a valid Clerk publishable key (`pk_test_...` or `pk_live_...`) is configured.
  static bool get hasClerkPublishableKey =>
      decodeClerkFrontendApiHost(clerkPublishableKey) != null;

  /// Decodes the Clerk Frontend API hostname embedded in a Clerk Publishable Key.
  ///
  /// Clerk publishable keys have the format `pk_(test|live)_<base64(hostname + '$')>`.
  static String? decodeClerkFrontendApiHost(String publishableKey) {
    final key = publishableKey.trim();
    if (!key.startsWith('pk_test_') && !key.startsWith('pk_live_')) {
      return null;
    }
    final parts = key.split('_');
    if (parts.length < 3) return null;
    final encoded = parts.sublist(2).join('_');
    if (encoded.isEmpty || encoded.startsWith('replace')) return null;

    try {
      final normalized = base64.normalize(encoded);
      final decoded = utf8.decode(base64.decode(normalized));
      final host = decoded.endsWith(r'$')
          ? decoded.substring(0, decoded.length - 1)
          : decoded;
      if (!host.contains('.') || host.contains(' ') || host.contains('/')) {
        return null;
      }
      return host;
    } catch (_) {
      return null;
    }
  }

  /// Clerk Frontend API base URL (e.g. `https://clerk.elapp.ai` or `https://xxx.clerk.accounts.dev`).
  static String? get clerkFrontendApiBaseUrl {
    final host = decodeClerkFrontendApiHost(clerkPublishableKey);
    return host != null ? 'https://$host' : null;
  }
}
