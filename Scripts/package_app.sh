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
if [[ -z "${BUILD_NUMBER:-}" ]]; then
  BUILD_BASE=HEAD
  if git -C "$ROOT" rev-parse --verify --quiet origin/main >/dev/null && ! git -C "$ROOT" merge-base --is-ancestor HEAD origin/main; then
    BUILD_BASE=$(git -C "$ROOT" merge-base HEAD origin/main)
    echo "HEAD is not on origin/main, so this build takes the build number of $(git -C "$ROOT" rev-parse --short "$BUILD_BASE") and never outranks a release" >&2
  fi
  BUILD_NUMBER=$(git -C "$ROOT" rev-list --count "$BUILD_BASE")
fi

SERVER="$ROOT/build/llama-server"
if [[ ! -x "$SERVER" ]]; then
  echo "ERROR: $SERVER is missing; run Scripts/build_server.sh first" >&2
  exit 1
fi

SDK_VERSION=$(xcrun --sdk macosx --show-sdk-version)
BUILD_FLAGS=(-c "$CONF" -Xlinker -platform_version -Xlinker macos -Xlinker "$MACOS_MIN_VERSION" -Xlinker "$SDK_VERSION")
if [[ "$CONF" == debug ]]; then
  BUILD_FLAGS+=(-Xswiftc -warnings-as-errors)
fi
swift build "${BUILD_FLAGS[@]}"
BIN_DIR=$(swift build "${BUILD_FLAGS[@]}" --show-bin-path)

FEED_URL="https://verdict.pymodel.com/appcast.xml"
SPARKLE_PUBLIC_KEY=${SPARKLE_PUBLIC_KEY:-$(tr -d '[:space:]' < "$ROOT/Resources/sparkle-public-ed-key" 2>/dev/null || true)}
if [[ -n "$SPARKLE_PUBLIC_KEY" ]]; then
  UPDATE_KEYS="    <key>SUFeedURL</key><string>${FEED_URL}</string>
    <key>SUPublicEDKey</key><string>${SPARKLE_PUBLIC_KEY}</string>
    <key>SUEnableAutomaticChecks</key><true/>
    <key>SUVerifyUpdateBeforeExtraction</key><true/>"
else
  UPDATE_KEYS=""
  echo "WARNING: Resources/sparkle-public-ed-key is missing, so this build cannot update itself" >&2
fi

DESTINATION="$ROOT/build/$APP_NAME.app"
STAGING=$(mktemp -d "$ROOT/build/package.XXXXXX")
trap 'rm -rf "${STAGING:?}"' EXIT
APP="$STAGING/$APP_NAME.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"

SERVICE_NAME="Decide with Verdict"
if [[ "$BUNDLE_ID" != "com.pymodel.verdict" ]]; then
  SERVICE_NAME="Decide with Verdict ($BUNDLE_ID)"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key><string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
    <key>CFBundleExecutable</key><string>${APP_NAME}</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>${MARKETING_VERSION}</string>
    <key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key><string>${MACOS_MIN_VERSION}</string>
    <key>LSUIElement</key><true/>
    <key>NSServices</key>
    <array><dict>
        <key>NSMenuItem</key><dict><key>default</key><string>$SERVICE_NAME</string></dict>
        <key>NSMessage</key><string>decideSelection</string>
        <key>NSPortName</key><string>$APP_NAME</string>
        <key>NSSendTypes</key><array><string>public.utf8-plain-text</string><string>public.file-url</string></array>
    </dict></array>
    <key>CFBundleDocumentTypes</key>
    <array><dict>
        <key>CFBundleTypeName</key><string>Decision input</string>
        <key>CFBundleTypeRole</key><string>Viewer</string>
        <key>LSHandlerRank</key><string>Alternate</string>
        <key>LSItemContentTypes</key>
        <array><string>public.plain-text</string><string>com.adobe.pdf</string><string>public.png</string><string>public.jpeg</string></array>
    </dict></array>
    <key>NSHumanReadableCopyright</key><string>© $(date +%Y) PyModel LLC. All rights reserved.</string>
${UPDATE_KEYS}
</dict>
</plist>
PLIST

cp "$BIN_DIR/$APP_NAME" "$APP/Contents/MacOS/$APP_NAME"
while IFS= read -r RPATH; do
  install_name_tool -delete_rpath "$RPATH" "$APP/Contents/MacOS/$APP_NAME"
done < <(otool -l "$APP/Contents/MacOS/$APP_NAME" | awk '$1 == "path" { p = $0; sub(/^ *path /, "", p); sub(/ \(offset [0-9]+\)$/, "", p); if (p ~ /^\// && p != "/usr/lib/swift") print p }')
MACOS_MIN_VERSION="$MACOS_MIN_VERSION" Scripts/package_intents.sh "$APP" "$BIN_DIR"
SHARE="$APP/Contents/PlugIns/VerdictShare.appex"
mkdir -p "$SHARE/Contents/MacOS"
xcrun swiftc -swift-version 6 -warnings-as-errors -parse-as-library -application-extension -O \
  -target "arm64-apple-macosx$MACOS_MIN_VERSION" -Xlinker -e -Xlinker _NSExtensionMain \
  Extensions/Share/ShareViewController.swift -o "$SHARE/Contents/MacOS/VerdictShare"
cat > "$SHARE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>VerdictShare</string>
    <key>CFBundleDisplayName</key><string>Verdict</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID.share</string>
    <key>CFBundleExecutable</key><string>VerdictShare</string>
    <key>CFBundlePackageType</key><string>XPC!</string>
    <key>CFBundleShortVersionString</key><string>$MARKETING_VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
    <key>LSMinimumSystemVersion</key><string>$MACOS_MIN_VERSION</string>
    <key>VerdictService</key><string>$SERVICE_NAME</string>
    <key>NSExtension</key><dict>
        <key>NSExtensionPointIdentifier</key><string>com.apple.share-services</string>
        <key>NSExtensionPrincipalClass</key><string>ShareViewController</string>
        <key>NSExtensionAttributes</key><dict>
            <key>NSExtensionActivationRule</key><dict>
                <key>NSExtensionActivationSupportsText</key><true/>
            </dict>
        </dict>
    </dict>
</dict>
</plist>
PLIST
plutil -lint "$SHARE/Contents/Info.plist" "$APP/Contents/Info.plist"
cp "$SERVER" "$APP/Contents/MacOS/llama-server"
cp "$ROOT/THIRD_PARTY_NOTICES" "$APP/Contents/Resources/"
mkdir -p "$APP/Contents/Resources/AgentIcons"
cp "$ROOT"/Resources/AgentIcons/*.svg "$ROOT/Resources/AgentIcons/NOTICE.md" "$APP/Contents/Resources/AgentIcons/"
mkdir -p "$APP/Contents/Resources/Illustrations"
cp "$ROOT/Resources/Illustrations/agent-analytics-3d-transparent.svg" "$APP/Contents/Resources/Illustrations/"
cp "$ROOT/assets/verdict/04-macos/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
ditto "$BIN_DIR/Sparkle.framework" "$SPARKLE"
rm -rf "${SPARKLE:?}/XPCServices" "${SPARKLE:?}/Versions/B/XPCServices"

chmod -R u+w "$APP"
xattr -cr "$APP"

if [[ -z "$APP_IDENTITY" ]]; then
  SIGN=(--force --sign -)
else
  SIGN=(--force --timestamp --options runtime --sign "$APP_IDENTITY")
fi
codesign "${SIGN[@]}" "$SPARKLE/Versions/B/Autoupdate"
codesign "${SIGN[@]}" "$SPARKLE/Versions/B/Updater.app"
codesign "${SIGN[@]}" "$SPARKLE"
codesign "${SIGN[@]}" "$APP/Contents/MacOS/llama-server"
codesign "${SIGN[@]}" --entitlements Extensions/Share/Share.entitlements "$SHARE"
codesign "${SIGN[@]}" "$APP"
codesign --verify --deep --strict "$APP"

if [[ -e "$DESTINATION" ]]; then
  mv "$DESTINATION" "$STAGING/previous.app"
fi
if ! mv "$APP" "$DESTINATION"; then
  if [[ -e "$STAGING/previous.app" ]]; then
    trap - EXIT
    mv "$STAGING/previous.app" "$DESTINATION"
  fi
  exit 1
fi
echo "Created $DESTINATION"
