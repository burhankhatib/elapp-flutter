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
  static const String appVersionLabel = 'v1.0.2 (Build 3)';
  static const String deepLinkScheme = 'elapp';
  static const String oauthCallbackHost = 'oauth-callback';
  static const String oauthCallbackUri = 'elapp://oauth-callback';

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

  /// Resolves relative asset paths (such as `/uploads/...` or `/images/...`) against [apiBaseUrl].
  static String resolveUrl(String pathOrUrl) {
    final trimmed = pathOrUrl.trim();
    if (trimmed.isEmpty) return apiBaseUrl;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('/')) {
      return '$apiBaseUrl$trimmed';
    }
    return '$apiBaseUrl/$trimmed';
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
