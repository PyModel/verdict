#!/usr/bin/env bash
set -euo pipefail

CONF=${1:-release}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

APP_NAME=Verdict
BUNDLE_ID=${BUNDLE_ID:-com.pymodel.verdict}
MACOS_MIN_VERSION=${MACOS_MIN_VERSION:-14.0}
APP_IDENTITY=${APP_IDENTITY:-}
MARKETING_VERSION=$(tr -d '[:space:]' < "$ROOT/version.txt")
if [[ -z "${BUILD_NUMBER:-}" && "$(git -C "$ROOT" rev-parse --is-shallow-repository)" == true ]]; then
  echo "ERROR: a shallow clone cannot count commits for the build number; fetch the full history or set BUILD_NUMBER" >&2
  exit 1
fi
BUILD_NUMBER=${BUILD_NUMBER:-$(git -C "$ROOT" rev-list --count HEAD)}

SERVER="$ROOT/build/llama-server"
if [[ ! -x "$SERVER" ]]; then
  echo "ERROR: $SERVER is missing; run Scripts/build_server.sh first" >&2
  exit 1
fi

SDK_VERSION=$(xcrun --sdk macosx --show-sdk-version)
LINK_FLAGS=(-Xlinker -platform_version -Xlinker macos -Xlinker "$MACOS_MIN_VERSION" -Xlinker "$SDK_VERSION")
swift build -c "$CONF" "${LINK_FLAGS[@]}"
BIN_DIR=$(swift build -c "$CONF" "${LINK_FLAGS[@]}" --show-bin-path)

APP="$ROOT/build/$APP_NAME.app"
rm -rf "${APP:?}"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key><string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
    <key>CFBundleExecutable</key><string>${APP_NAME}</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>${MARKETING_VERSION}</string>
    <key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key><string>${MACOS_MIN_VERSION}</string>
    <key>LSUIElement</key><true/>
    <key>NSHumanReadableCopyright</key><string>© $(date +%Y) PyModel LLC</string>
</dict>
</plist>
PLIST

cp "$BIN_DIR/$APP_NAME" "$APP/Contents/MacOS/$APP_NAME"
cp "$SERVER" "$APP/Contents/MacOS/llama-server"
cp "$ROOT/THIRD_PARTY_NOTICES" "$APP/Contents/Resources/"
cp -R "$ROOT/Resources/AgentIcons" "$APP/Contents/Resources/"

chmod -R u+w "$APP"
xattr -cr "$APP"

if [[ -z "$APP_IDENTITY" ]]; then
  SIGN=(--force --sign -)
else
  SIGN=(--force --timestamp --options runtime --sign "$APP_IDENTITY")
fi
codesign "${SIGN[@]}" "$APP/Contents/MacOS/llama-server"
codesign "${SIGN[@]}" "$APP"
codesign --verify --deep --strict "$APP"

echo "Created $APP"
