#!/usr/bin/env bash
set -euo pipefail

# Build self-contained Flint.app + compressed Flint-<version>-arm64.dmg
# Usage:
#   FLINT_PYTHON_BUNDLE=/path/to/portable/python ./flint/scripts/build_dmg.sh [version]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
VERSION="${1:-0.2.0}"
OUT_DIR="${FLINT_DIST_DIR:-$ROOT/dist}"
PYTHON_SRC="${FLINT_PYTHON_BUNDLE:-}"

if [[ -z "$PYTHON_SRC" ]]; then
  echo "Error: set FLINT_PYTHON_BUNDLE to a relocatable Python 3.13 bundle directory (with huggingface_hub + hf_xet)." >&2
  exit 1
fi

echo "==> [1/5] Ensuring Metal 4 engine binaries are built..."
(cd "$ROOT" && make -j10 build/splash build/splash.metallib build/host-step.metallib)

echo "==> [2/6] Building Flint HeroUI desktop web bundle..."
if [[ -d "$ROOT/flint/webui" ]]; then
  if command -v bun >/dev/null 2>&1; then
    (cd "$ROOT/flint/webui" && { [[ -d node_modules ]] || bun install --frozen-lockfile; } && bun run build)
  else
    (cd "$ROOT/flint/webui" && { [[ -d node_modules ]] || npm ci; } && npm run build)
  fi
fi

echo "==> [3/6] Building Flint SwiftUI menu bar app (release)..."
(cd "$ROOT/flint/app" && swift build -c release)
SWIFT_BIN="$(cd "$ROOT/flint/app" && swift build -c release --show-bin-path)/Flint"

rm -rf "$OUT_DIR/Flint.app" "$OUT_DIR/dmg-stage"
mkdir -p "$OUT_DIR/Flint.app/Contents/MacOS" \
         "$OUT_DIR/Flint.app/Contents/Resources/bin" \
         "$OUT_DIR/Flint.app/Contents/Resources/webui" \
         "$OUT_DIR/Flint.app/Contents/Resources/runtime/engine" \
         "$OUT_DIR/Flint.app/Contents/Resources/runtime/flint"

echo "==> [4/6] Generating Flint.icns and assembling Flint.app..."
swift "$ROOT/flint/scripts/make_icon.swift" "$OUT_DIR/Flint.app/Contents/Resources/Flint.icns"

if [[ -d "$ROOT/flint/webui/dist" ]]; then
  rsync -a "$ROOT/flint/webui/dist/" "$OUT_DIR/Flint.app/Contents/Resources/webui/"
fi

cp "$SWIFT_BIN" "$OUT_DIR/Flint.app/Contents/MacOS/Flint"
chmod +x "$OUT_DIR/Flint.app/Contents/MacOS/Flint"

cat > "$OUT_DIR/Flint.app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>Flint</string>
    <key>CFBundleIconFile</key>
    <string>Flint</string>
    <key>CFBundleIdentifier</key>
    <string>dev.latentmode.flint</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Flint</string>
    <key>CFBundleDisplayName</key>
    <string>Flint</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${VERSION}</string>
    <key>LSMinimumSystemVersion</key>
    <string>26.4</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsLocalNetworking</key>
        <true/>
    </dict>
</dict>
</plist>
PLIST

# Bundle CLI wrapper
cp "$ROOT/flint/bin/flint" "$OUT_DIR/Flint.app/Contents/Resources/bin/flint"
chmod +x "$OUT_DIR/Flint.app/Contents/Resources/bin/flint"

# Bundle Metal 4 engine + server + install + flint python modules + relocatable python
RT="$OUT_DIR/Flint.app/Contents/Resources/runtime"
cp "$ROOT/build/splash" "$ROOT/build/splash.metallib" "$ROOT/build/host-step.metallib" "$RT/engine/"
cp "$ROOT/LICENSE" "$ROOT/THIRD_PARTY_NOTICES" "$RT/"
cat > "$RT/release.json" <<JSON
{
  "version": "${VERSION}"
}
JSON
rsync -a --exclude '__pycache__' --exclude '*.pyc' --exclude '/install/models' "$ROOT/server" "$ROOT/install" "$RT/"
cp "$ROOT/flint/__init__.py" "$ROOT/flint/cli.py" "$ROOT/flint/download.py" "$ROOT/flint/integrations.py" "$RT/flint/"
cp -R "$PYTHON_SRC" "$RT/python"

# Ensure relocatable python binaries & dylibs have clean permissions and no __pycache__ bloat
find "$RT/python" -name '__pycache__' -type d -exec rm -rf {} + 2>/dev/null || true

SIGN_ID="${FLINT_SIGN_IDENTITY:--}"
NOTARY_PROFILE="${FLINT_NOTARY_PROFILE:-}"
ENTITLEMENTS="$ROOT/flint/scripts/entitlements.plist"

if [[ "$SIGN_ID" != "-" ]]; then
  echo "==> [5/6] Developer ID signing Flint.app (inside-out, Hardened Runtime)..."
  # Sign all nested shared libraries (.dylib / .so) first
  while IFS= read -r -d '' f; do
    if file -b "$f" | grep -q "Mach-O"; then
      codesign --force --timestamp --sign "$SIGN_ID" "$f"
    fi
  done < <(find "$OUT_DIR/Flint.app/Contents/Resources" -type f \( -name '*.dylib' -o -name '*.so' \) -print0)

  # Sign all remaining nested Mach-O executables (engine/splash, python3, etc.) with Hardened Runtime
  while IFS= read -r -d '' f; do
    if file -b "$f" | grep -q "Mach-O"; then
      codesign --force --options runtime --timestamp --entitlements "$ENTITLEMENTS" --sign "$SIGN_ID" "$f"
    fi
  done < <(find "$OUT_DIR/Flint.app/Contents/Resources" -type f ! -name '*.dylib' ! -name '*.so' -perm +111 -print0)

  # Sign main executable & outer app bundle
  codesign --force --options runtime --timestamp --entitlements "$ENTITLEMENTS" --sign "$SIGN_ID" \
    "$OUT_DIR/Flint.app/Contents/MacOS/Flint"
  codesign --force --options runtime --timestamp --entitlements "$ENTITLEMENTS" --sign "$SIGN_ID" \
    "$OUT_DIR/Flint.app"
else
  echo "==> [5/6] Ad-hoc signing Flint.app..."
  codesign --force --deep --sign - "$OUT_DIR/Flint.app"
fi

codesign --verify --deep --strict "$OUT_DIR/Flint.app"

echo "==> [6/6] Creating compressed DMG..."
DMG_PATH="$OUT_DIR/Flint-${VERSION}-arm64.dmg"
rm -f "$DMG_PATH"
mkdir -p "$OUT_DIR/dmg-stage"
cp -R "$OUT_DIR/Flint.app" "$OUT_DIR/dmg-stage/Flint.app"
ln -s /Applications "$OUT_DIR/dmg-stage/Applications"

hdiutil create \
  -volname "Flint ${VERSION}" \
  -srcfolder "$OUT_DIR/dmg-stage" \
  -ov -format UDZO \
  -imagekey zlib-level=9 \
  "$DMG_PATH"

rm -rf "$OUT_DIR/dmg-stage"

if [[ "$SIGN_ID" != "-" ]]; then
  echo "==> Signing DMG with Developer ID..."
  codesign --force --timestamp --sign "$SIGN_ID" "$DMG_PATH"
fi

if [[ -n "$NOTARY_PROFILE" ]]; then
  echo "==> Submitting DMG to Apple Notary Service (profile: $NOTARY_PROFILE)..."
  xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
  echo "==> Stapling notarization ticket to DMG..."
  xcrun stapler staple "$DMG_PATH"
  xcrun stapler validate "$DMG_PATH"
fi

echo ""
echo "=== BUILT ==="
ls -lh "$DMG_PATH"
shasum -a 256 "$DMG_PATH"
