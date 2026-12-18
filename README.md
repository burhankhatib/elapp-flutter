# EL App for iOS & Android (Flutter)

Native iOS and Android client for **[EL App (elapp.ai)](https://elapp.ai)** built with Flutter, Riverpod, GoRouter, and Clerk authentication.

## Key Capabilities

- **Streaming Theological AI Chat (`/api/chat`, `/api/history`):** Real-time Vercel AI SDK SSE consumer with 32ms frame throttling, per-paragraph RTL/LTR Bidi markdown rendering, tappable scripture/comparative citation lookup sheets (`/api/lookup`), theological tradition selector, and synthesized read-aloud (`/api/audio/speech`).
- **66-Book Bible Reader & Multi-Source Search (`/api/bible`, `/api/search`):** Old & New Testament picker (English & Arabic), translation selector (`ESV`, `SVD`, `KJV`, `NIV`, `NLT`), automatic offline chapter cache, stylized PNG verse share-card exporter, and cross-corpus search (Bible, Quran, Hadith, Theological Books).
- **Personal Bible Study & Comparative Theology (`/api/bible-study*`, `/api/comparative*`):** Custom lesson generator, simplify & practical examples modes, lesson Q&A, and objective comparative theology reader.
- **Explore & Worship Audio Dock (`/api/sources`, `/api/articles`, `/api/music*`):** Theological book library reader, articles, worship music albums/tracks, and persistent mini audio dock.
- **Dual-Engine Clerk Authentication + Guest Mode:**
  - Immediate Guest Mode on launch (`guest_<uuid>` stored in Keychain / EncryptedSharedPreferences).
  - Native Clerk Frontend API (`?_is_native=1`) Email+Password, Email OTP, 2FA, and 60-second Bearer JWT auto-refresh.
  - Secure System-Browser Google / Apple / Passkey SSO via `https://elapp.ai/mobile-auth` → single-use sign-in ticket via verified Android App Links (`https://elapp.ai/oauth-callback`, iOS fallback `elapp://oauth-callback`) with strict CSRF `state` verification.
  - Store-compliant permanent in-app Account Deletion (`DELETE /api/mobile/account`).

---

## Quick Start on Your Mac (`/Users/burhan/Documents/Websites`)

```bash
cd /Users/burhan/Documents/Websites
git clone https://github.com/burhankhatib/elapp-flutter.git
cd elapp-flutter

cp .env.example.json .env.json
```

`.env.json` is pre-configured with `https://elapp.ai` and its public Clerk Publishable Key (`pk_live_Y2xlcmsuZWxhcHAuYWkk`), and `AppConfig` also embeds this key as a built-in fallback:

```json
{
  "ELAPP_API_URL": "https://elapp.ai",
  "CLERK_PUBLISHABLE_KEY": "pk_live_Y2xlcmsuZWxhcHAuYWkk"
}
```

Install dependencies and run on an iOS Simulator, Android Emulator, or connected phone *(Flutter 3.50 resolves all iOS plugins natively via **Swift Package Manager**, so `pod install` is not required)*:

```bash
flutter pub get
flutter run --dart-define-from-file=.env.json
```

Or use the turnkey build helper script:

```bash
./scripts/build_mobile.sh run       # Run on Simulator / Emulator / Device
./scripts/build_mobile.sh apk       # Build Android Release APK
./scripts/build_mobile.sh aab       # Build Google Play App Bundle (.aab)
./scripts/build_mobile.sh ios-sim   # Build iOS Simulator .app (macOS)
./scripts/build_mobile.sh ipa       # Build signed App Store .ipa (macOS)
```

---

## Testing & Verification

```bash
flutter analyze
flutter test
```

## App Identity

- **App Name:** `EL App` (`ال أپ` in Arabic UI)
- **Bundle ID (iOS) / Application ID (Android):** `ai.elapp.app`
- **Verified App Links / Deep Links:** `https://elapp.ai/oauth-callback`, `https://elapp.ai/chat` (iOS fallback: `elapp://oauth-callback`)
- **Store Deployment Guide:** See [`docs/STORE_DEPLOYMENT_GUIDE.md`](docs/STORE_DEPLOYMENT_GUIDE.md)
