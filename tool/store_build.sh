#!/usr/bin/env bash
# Build locally only. No uploads, credentials in arguments or release tags.
set -euo pipefail
cd "$(dirname "$0")/.."
fail() { echo "$*" >&2; exit 1; }
version=$(awk '/^version: /{print $2}' pubspec.yaml)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+$ ]] || fail "Invalid app version"
project=ios/Runner.xcodeproj/project.pbxproj
for pair in "MARKETING_VERSION = ${version%+*}" "CURRENT_PROJECT_VERSION = ${version#*+}"; do
  grep -Fq "$pair;" "$project" || fail "Missing $pair"
  if grep -F "${pair%% =*} = " "$project" | grep -vF '$(' | grep -vF "$pair;"; then
    fail "Xcode targets have inconsistent versions"
  fi
done
bash .github/scripts/check_sibling_pins.sh
cmp assets/images/icon.png ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png
case "${1:-check}" in
  check) echo "Metadata and pins OK for $version. Signing not checked."; exit 0 ;;
  play)
    [[ ! -e android/key.properties ]] || fail "Use a clean checkout without android/key.properties to avoid credential precedence"
    : "${ANDROID_KEYSTORE_PATH:?Set absolute path to the Play upload keystore}"
    : "${ANDROID_KEYSTORE_PASSWORD:?Missing store password}"
    : "${ANDROID_KEY_ALIAS:?Missing upload alias}"
    : "${ANDROID_KEY_PASSWORD:?Missing key password}"
    : "${UPLOAD_CERT_SHA256:?Set expected upload certificate SHA-256 without colons}"
    [[ "$ANDROID_KEYSTORE_PATH" = /* && -f "$ANDROID_KEYSTORE_PATH" ]] || fail "Missing absolute keystore path"
    [[ "$ANDROID_KEY_ALIAS" != androiddebugkey ]] || fail "Debug key forbidden"
    ;;
  testflight)
    [[ $(uname -s) = Darwin ]] || fail "TestFlight requires macOS and Xcode"
    grep -Eq '^APPLE_DEVELOPMENT_TEAM[[:space:]]*=[[:space:]]*[A-Z0-9]{10}[[:space:]]*$' ios/Config/Signing.xcconfig || fail "Configure your Apple team locally"
    ;;
  *) fail "Use check, play or testflight" ;;
esac
flutter --version | grep -F 'Flutter 3.41.6 ' || fail "Use Flutter 3.41.6"
flutter pub get --enforce-lockfile
if [[ "$1" = testflight ]]; then
  flutter build ipa --release --no-pub --export-method app-store
else
  flutter build appbundle --release --no-pub
  bundle=build/app/outputs/bundle/release/app-release.aab
  jarsigner -verify "$bundle"
  cert=$(keytool -J-Duser.language=en -printcert -jarfile "$bundle")
  fingerprint=$(printf '%s\n' "$cert" | awk '/SHA256:/{gsub(/:/,"",$2);print tolower($2);exit}')
  [[ "$fingerprint" =~ ^[0-9a-f]{64}$ && "$fingerprint" = "$(printf %s "$UPLOAD_CERT_SHA256" | tr A-F a-f)" ]] || fail "Unexpected signing certificate. Do not upload."
  [[ "$cert" != *"CN=Android Debug"* ]] || fail "Debug certificate. Do not upload."
  echo "Verified upload certificate for $bundle"
fi
