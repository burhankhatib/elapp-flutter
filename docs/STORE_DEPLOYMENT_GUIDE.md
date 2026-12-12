# EL App (Flutter) — Google Play Store & Apple App Store Deployment Guide

This guide walks through every step required to take **EL App (`ai.elapp.app`)** from your local `/Users/burhan/Documents/Websites` folder to live production releases on both the **Google Play Store** and the **Apple App Store**.

---

## 1. Local Setup & Backend Deployment (`elapp.ai`)

### 1.1 Merge the Backend Mobile Auth Branch in `ahgpt2`
Before releasing the mobile app, merge the `feat/flutter-mobile-auth` branch into `main` on [`burhankhatib/ahgpt2`](https://github.com/burhankhatib/ahgpt2) so Vercel deploys:
- Unified Clerk `Authorization: Bearer <jwt>` support across all `/api/*` endpoints (`/api/bible-study*`, `/api/comparative*`, `/api/music/playlists`, `/api/profile/*`, `/api/semantic-search`, etc.).
- `https://elapp.ai/mobile-auth` & `POST /api/mobile/ticket` (single-use 60-second Clerk sign-in ticket handoff for Google/Apple SSO).
- `DELETE /api/mobile/account` (mandatory in-app account & data deletion required by Apple and Google).

```bash
cd /Users/burhan/Documents/Websites/ahgpt2
git fetch origin
git checkout main
git merge origin/feat/flutter-mobile-auth
git push origin main
```

### 1.2 Clone `elapp-flutter` into `/Users/burhan/Documents/Websites`
```bash
cd /Users/burhan/Documents/Websites
git clone https://github.com/burhankhatib/elapp-flutter.git
cd elapp-flutter
cp .env.example.json .env.json
```

Edit `/Users/burhan/Documents/Websites/elapp-flutter/.env.json` (this file is git-ignored so keys are never committed):
```json
{
  "ELAPP_API_URL": "https://elapp.ai",
  "CLERK_PUBLISHABLE_KEY": "pk_live_YOUR_PRODUCTION_CLERK_PUBLISHABLE_KEY"
}
```
*(Use the exact same production `pk_live_...` publishable key configured on Vercel for `elapp.ai` so web and mobile share the same Clerk user pool.)*

---

## 2. Clerk Production Dashboard Configuration

Open your [Clerk Dashboard](https://dashboard.clerk.com) and select the **EL App (`elapp.ai`)** production instance:

1. **Enable Native API (Required for Native Email/Password, OTP & Session Token Refresh):**
   - Go to **Configure → Native Applications** (or **Developers → Native API**).
   - Toggle **Enable Native API** to **ON**.
   - Add iOS Bundle ID: `ai.elapp.app` (and your Apple Team ID once noted from developer.apple.com).
   - Add Android Package Name: `ai.elapp.app` (and your SHA-256 certificate fingerprint from Google Play Console → *Setup → App signing*).
2. **Verify Authentication Strategies:**
   - Under **User & Authentication → Email, Phone, Username**: ensure **Email address**, **Password**, and **Email verification code** are enabled.
   - Under **SSO Connections**:
     - Keep **Google** enabled.
     - **Enable Apple (`Sign in with Apple`)**: Apple **requires** (App Store Guideline 4.8) that any iOS app offering third-party social login (such as Google) must also offer **Sign in with Apple**. Enabling Apple in Clerk automatically makes it appear on `https://elapp.ai/mobile-auth`!
3. **Allowed Redirect URLs:**
   - Under **Configure → Paths / Redirect URLs**, add:
     - `elapp://oauth-callback`
     - `https://elapp.ai/mobile-auth`

---

## 3. Deploying to the Google Play Store (Android)

### 3.1 Prerequisites
- A **Google Play Developer Account** ([play.google.com/console](https://play.google.com/console), one-time \$25 fee).
  - *Note:* Individual developer accounts created after Nov 2023 must run a **Closed Test with at least 12 opted-in testers for 14 continuous days** before unlocking Production access. Organization (D-U-N-S) accounts can publish directly to Production.

### 3.2 Generate Your Production Upload Keystore
Run once on your Mac (store the `.jks` file and passwords safely in 1Password / Keychain—**outside** git):
```bash
keytool -genkey -v \
  -keystore ~/elapp-upload-keystore.jks \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias upload
```

Create `/Users/burhan/Documents/Websites/elapp-flutter/android/key.properties` (already in `.gitignore`):
```properties
storePassword=YOUR_KEYSTORE_PASSWORD
keyPassword=YOUR_KEY_PASSWORD
keyAlias=upload
storeFile=/Users/burhan/elapp-upload-keystore.jks
```
`android/app/build.gradle.kts` is pre-configured to automatically detect `android/key.properties`, sign the release build, and run R8 code/resource shrinking.

### 3.3 Build the Production Android App Bundle (`.aab`)
```bash
cd /Users/burhan/Documents/Websites/elapp-flutter
flutter clean
flutter pub get
flutter build appbundle --release \
  --dart-define-from-file=.env.json \
  --obfuscate \
  --split-debug-info=symbol-debug-info/android
```
Your signed bundle is generated at:
`build/app/outputs/bundle/release/app-release.aab`

### 3.4 Google Play Console Submission Checklist
1. **Create App:**
   - Default language: `English (United States)` (add `Arabic` under *Store Listing → Translations*).
   - App name: `EL App` | App or game: `App` | Free or paid: `Free`.
2. **Complete "App Content" Declarations (Dashboard → Policy → App content):**
   - **Privacy Policy:** `https://elapp.ai/privacy`
   - **App Access:** Select *"All or some functionality is restricted"* → Add instructions noting that **Guest Mode works immediately without login**, and optionally provide a test email/password account for testing Personal Files & Cloud Sync.
   - **Ads:** Select *"No, my app does not contain ads."*
   - **Advertising ID:** Select *"No"* (the app uses no ad SDKs).
   - **Content Rating:** Complete the IARC questionnaire (Category: *Reference, News, or Educational* → zero violence/gambling).
   - **Target Audience:** Select `13+` (or `16+`/`18+`; avoid selecting under-13 unless you intend to comply with Google's Families Policy).
   - **Data Safety Form:**
     - Data collected (optional, only when user signs in): *Name*, *Email address* (Purpose: *App functionality, Account management*; Encrypted in transit: *Yes*; Shared with third parties for marketing: *No*).
     - *User-generated content*: Chat messages & optional uploaded Personal RAG documents (Purpose: *App functionality*; Encrypted in transit: *Yes*).
     - **Account Deletion:** Check *"Yes, users can request that their account and associated data be deleted"* (in-app under **Account → Delete Account Permanently**, and provide `https://elapp.ai/privacy` or your contact/deletion web URL).
3. **Store Listing Graphics Required:**
   - App icon: `512 × 512` PNG (`assets/icons/icon-512.png`).
   - Feature graphic: `1024 × 500` PNG/JPG.
   - Phone screenshots: 2–8 screenshots (`1080 × 1920` or `1080 × 2400`) + 7-inch & 10-inch tablet screenshots.
4. **Upload & Roll Out:**
   - Go to **Test and release → Production** (or **Closed testing** first) → **Create new release**.
   - Opt in to **Play App Signing** when prompted.
   - Upload `build/app/outputs/bundle/release/app-release.aab`.
   - Submit for review (typical Google review time: 1–4 days).

---

## 4. Deploying to the Apple App Store (iOS & iPadOS)

### 4.1 Prerequisites
- **Apple Developer Program** membership ([developer.apple.com](https://developer.apple.com), \$99/year).
- **Xcode** (latest stable from Mac App Store) + CocoaPods (`sudo gem install cocoapods` or `brew install cocoapods`).

### 4.2 Register Bundle ID & Capabilities
1. Sign in to [developer.apple.com/account/resources/identifiers](https://developer.apple.com/account/resources/identifiers/list).
2. Register (or edit) App ID **`ai.elapp.app`** (`EL App`).
3. Enable capabilities if you use Universal Links:
   - **Associated Domains** (optional, for `applinks:elapp.ai`).
   - *(Note: Because SSO runs through `https://elapp.ai/mobile-auth` in Clerk, remember to also configure Apple as an SSO provider in your Clerk Dashboard under Step 2.2.)*

### 4.3 Configure Signing in Xcode (One-Time on Your Mac)
```bash
cd /Users/burhan/Documents/Websites/elapp-flutter
flutter pub get
cd ios && pod install && cd ..
open ios/Runner.xcworkspace
```
Inside Xcode:
1. Click **Runner** in the left navigator → select the **Runner** target → **Signing & Capabilities** tab.
2. Check **Automatically manage signing**.
3. Select your **Team** (your Apple Developer account).
4. Confirm **Bundle Identifier** is `ai.elapp.app`.
5. Confirm `Runner/PrivacyInfo.xcprivacy` is listed under **Build Phases → Copy Bundle Resources** (if Xcode hasn't added it automatically, drag `ios/Runner/PrivacyInfo.xcprivacy` into the `Runner` group in Xcode and check target `Runner`).

### 4.4 Build & Upload the Signed iOS Archive (`.ipa`)
```bash
cd /Users/burhan/Documents/Websites/elapp-flutter
flutter build ipa --release \
  --dart-define-from-file=.env.json \
  --obfuscate \
  --split-debug-info=symbol-debug-info/ios
```
This produces:
- Xcode Archive: `build/ios/archive/Runner.xcarchive`
- Exported IPA: `build/ios/ipa/*.ipa`

**To upload to App Store Connect:**
- **Option A (Xcode Organizer):** Double-click `build/ios/archive/Runner.xcarchive` → click **Distribute App** → **App Store Connect** → **Upload**.
- **Option B (Apple Transporter app):** Open the free **Transporter** app from the Mac App Store, drag `build/ios/ipa/elapp_flutter.ipa` into it, and click **Deliver**.

### 4.5 App Store Connect Submission Checklist
1. Go to [appstoreconnect.apple.com](https://appstoreconnect.apple.com) → **Apps → + → New App**:
   - Platforms: `iOS`
   - Name: `EL App` (or `EL App - Bible & Theology AI`)
   - Primary Language: `English (U.S.)` (add `Arabic` localization as well)
   - Bundle ID: `ai.elapp.app`
   - SKU: `elapp-ios-001`
2. **Pre-configured Compliance Items (Already Handled in Code):**
   - **Export Compliance:** `ITSAppUsesNonExemptEncryption` is already set to `false` in `ios/Runner/Info.plist`, so TestFlight builds skip manual encryption prompts.
   - **Privacy Manifest (ITMS-91053):** `ios/Runner/PrivacyInfo.xcprivacy` declares `UserDefaults` (`CA92.1`), `FileTimestamp` (`C617.1`), and non-tracking email/name usage.
   - **No Forced Login Wall (Guideline 5.1.1):** App opens directly in Guest Mode with full Chat, Bible, Search, Study, and Explore capabilities.
   - **In-App Account Deletion (Guideline 5.1.1(v)):** Signed-in users have **Delete Account Permanently** right inside the **Account** tab.
3. **App Privacy ("Nutrition Labels") in App Store Connect:**
   - Do you track users across third-party apps/websites? **No**.
   - Data Linked to User (when signed in):
     - *Contact Info → Email Address, Name* (App Functionality).
     - *User Content → Other User Content* (Saved chats & optional uploaded study files — App Functionality).
4. **Required Screenshots:**
   - **6.9-inch iPhone Display** (e.g. iPhone 16 Pro Max Simulator — `1320 × 2868`): 3–6 screenshots showing Theological Chat, Arabic RTL view, Bible Reader + Share Card, and Personal Bible Study.
   - **13-inch iPad Display** (e.g. iPad Pro 13-inch Simulator — `2064 × 2752`): 3–6 screenshots (required because `supportsTablet` / iPad orientations are enabled).
5. **App Review Information:**
   - Provide a demo Clerk test email & password so Apple's reviewer can test both Guest Mode and Signed-In Mode (including locating `Account → Delete Account Permanently`).
   - Privacy Policy URL: `https://elapp.ai/privacy`
   - Terms of Use URL: `https://elapp.ai/terms`
   - Support URL: `https://elapp.ai/about`
6. Select your uploaded build, click **Add for Review**, and **Submit to App Review** (typical Apple review time: 12–36 hours).

---

## 5. Updating Future Versions

Before every subsequent store upload, bump both the semantic version and the integer build number (`+N`) in `pubspec.yaml`:

```yaml
version: 1.0.1+2
```
Both Google Play (`versionCode = 2`) and App Store Connect (`CFBundleVersion = 2`) require the `+N` integer to strictly increase on every upload.
