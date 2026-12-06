#!/usr/bin/env bash
# Generates the Android scaffold and applies the required patches.
# Safe to re-run. Run from anywhere: bash tool/setup.sh
set -euo pipefail
cd "$(dirname "$0")/.."

# Keep our sources; let `flutter create` generate everything else.
TMP="$(mktemp -d)"
cp -r lib "$TMP/lib"
cp pubspec.yaml analysis_options.yaml "$TMP/"
flutter create --org com.ideaatlas --project-name idea_atlas --platforms android .
rm -rf lib && cp -r "$TMP/lib" lib
cp "$TMP/pubspec.yaml" pubspec.yaml
cp "$TMP/analysis_options.yaml" analysis_options.yaml
rm -rf test   # the generated counter test does not match this app

# 1. INTERNET permission in the MAIN manifest.
MANIFEST=android/app/src/main/AndroidManifest.xml
if ! grep -q 'android.permission.INTERNET' "$MANIFEST"; then
  sed -i 's#<application#<uses-permission android:name="android.permission.INTERNET"/>\n    <application#' "$MANIFEST"
fi
sed -i 's#android:label="idea_atlas"#android:label="Idea Atlas"#' "$MANIFEST"

# 2. minSdk = 24 (Kotlin DSL or Groovy).
for f in android/app/build.gradle.kts android/app/build.gradle; do
  [ -f "$f" ] || continue
  sed -i 's/minSdk = flutter.minSdkVersion/minSdk = 24/; s/minSdkVersion flutter.minSdkVersion/minSdkVersion 24/' "$f"
  grep -Eq 'minSdk(Version)?[ =]+24' "$f" || { echo "ERROR: could not set minSdk in $f"; exit 1; }
done

# 3. Plugins that still compile against old Android APIs.
bash tool/patch_compile_sdk.sh

# 4. App icon (root node + two nodes).
pip install pillow --break-system-packages -q 2>/dev/null || pip install pillow -q || true
python3 tool/make_icon.py

flutter pub get
echo "Setup done. Next: flutter analyze && flutter build apk --release"
