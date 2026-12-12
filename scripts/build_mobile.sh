#!/usr/bin/env bash
set -euo pipefail

# Turnkey EL App Mobile setup & build helper (macOS & Linux)
# Usage:
#   ./scripts/build_mobile.sh run       # Run on open iOS Simulator, Android Emulator, or connected phone
#   ./scripts/build_mobile.sh apk       # Build Android Release APK (build/app/outputs/flutter-apk/app-release.apk)
#   ./scripts/build_mobile.sh aab       # Build Google Play App Bundle (build/app/outputs/bundle/release/app-release.aab)
#   ./scripts/build_mobile.sh ios-sim   # Build iOS Simulator app bundle (macOS)
#   ./scripts/build_mobile.sh ios       # Build unsigned iOS Release Runner.app (macOS)
#   ./scripts/build_mobile.sh ipa       # Build signed App Store IPA archive (macOS + Apple Team configured in Xcode)
#   ./scripts/build_mobile.sh xcode     # Open iOS project in Xcode (macOS)

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

if [[ ! -f ".env.json" ]]; then
  echo "ℹ️  Creating .env.json from .env.example.json..."
  cp .env.example.json .env.json
  echo "⚠️  Remember to paste your elapp.ai CLERK_PUBLISHABLE_KEY into .env.json!"
fi

echo "📦 Resolving Flutter packages..."
flutter pub get

# Note: Flutter 3.50+ resolves all 10 iOS plugins natively via Swift Package Manager
# (FlutterGeneratedPluginSwiftPackage), so ios/Podfile & CocoaPods are NOT needed!
# Only run pod install if a future third-party plugin explicitly creates ios/Podfile.
if [[ "$(uname -s)" == "Darwin" && -f "ios/Podfile" ]]; then
  if ! command -v pod >/dev/null 2>&1; then
    echo "📦 Installing CocoaPods via Homebrew..."
    brew install cocoapods
  fi
  echo "🍎 Running pod install (legacy CocoaPods plugin detected)..."
  (cd ios && pod install)
elif [[ "$(uname -s)" == "Darwin" ]]; then
  echo "🍎 Swift Package Manager active for iOS plugins — skipping CocoaPods (no pod install required)."
fi

CMD="${1:-help}"
DART_DEFINES=(--dart-define-from-file=.env.json)

case "$CMD" in
  run)
    flutter run "${DART_DEFINES[@]}"
    ;;
  apk)
    flutter build apk --release "${DART_DEFINES[@]}" \
      --obfuscate --split-debug-info=symbol-debug-info/android-apk
    echo "✅ Built Android APK: build/app/outputs/flutter-apk/app-release.apk"
    ;;
  aab)
    flutter build appbundle --release "${DART_DEFINES[@]}" \
      --obfuscate --split-debug-info=symbol-debug-info/android-aab
    echo "✅ Built Google Play Bundle: build/app/outputs/bundle/release/app-release.aab"
    ;;
  ios-sim)
    flutter build ios --simulator "${DART_DEFINES[@]}"
    echo "✅ Built iOS Simulator bundle: build/ios/iphonesimulator/Runner.app"
    ;;
  ios)
    flutter build ios --release --no-codesign "${DART_DEFINES[@]}"
    echo "✅ Built unsigned iOS device app: build/ios/iphoneos/Runner.app"
    ;;
  ipa)
    flutter build ipa --release "${DART_DEFINES[@]}" \
      --obfuscate --split-debug-info=symbol-debug-info/ios
    echo "✅ Built App Store IPA: build/ios/ipa/"
    ;;
  xcode)
    open ios/Runner.xcworkspace
    ;;
  *)
    echo "Usage: ./scripts/build_mobile.sh {run|apk|aab|ios-sim|ios|ipa|xcode}"
    ;;
esac
