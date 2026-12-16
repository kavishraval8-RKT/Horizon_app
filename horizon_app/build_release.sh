#!/usr/bin/env bash
# Builds the release APKs members download from GitHub Releases.
# Put the Supabase project URL and publishable key in supabase.local.json,
# or set SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY in the environment.
# Output: dist/Horizon.apk (all phones) and dist/Horizon-arm64.apk (smaller, most phones).
# Bump `version:` in pubspec.yaml first; the in-app update check compares against it.
set -euo pipefail
cd "$(dirname "$0")"

VERSION="$(sed -n 's/^version: *\([0-9.]*\)+.*/\1/p' pubspec.yaml)"
[ -f android/key.properties ] || { echo "android/key.properties missing: restore the signing key first (see Documents/Horizon-signing-key)"; exit 1; }

if [[ -n "${SUPABASE_URL:-}" || -n "${SUPABASE_PUBLISHABLE_KEY:-}" ]]; then
  : "${SUPABASE_URL:?Set the Supabase project URL}"
  : "${SUPABASE_PUBLISHABLE_KEY:?Set the Supabase publishable key}"
  [[ "$SUPABASE_PUBLISHABLE_KEY" == sb_publishable_* ]] || { echo "Use the Supabase publishable key."; exit 1; }
  DEFINES=(--dart-define=SUPABASE_URL="$SUPABASE_URL" --dart-define=SUPABASE_PUBLISHABLE_KEY="$SUPABASE_PUBLISHABLE_KEY")
else
  [ -f supabase.local.json ] || { echo "supabase.local.json is missing. See the README for setup."; exit 1; }
  DEFINES=(--dart-define-from-file=supabase.local.json)
fi
DEFINES+=(--dart-define=APP_VERSION="$VERSION")
mkdir -p dist
flutter build apk --release "${DEFINES[@]}"
cp build/app/outputs/flutter-apk/app-release.apk dist/Horizon.apk

# Keep the Android build code the same in both APKs so users can switch variants.
HORIZON_ANDROID_ARM64_ONLY=true flutter build apk --release --target-platform android-arm64 "${DEFINES[@]}"
cp build/app/outputs/flutter-apk/app-release.apk dist/Horizon-arm64.apk
echo "Built Horizon v$VERSION -> dist/"
ls -la dist
