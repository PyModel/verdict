#!/usr/bin/env bash
set -euo pipefail

APP=${1:?Expected path to Verdict.app}
BIN_DIR=${2:?Expected Swift build directory}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SOURCE="$ROOT/Sources/Verdict/Automation/DecisionIntent.swift"
TARGET=${MACOS_MIN_VERSION:-14.0}
TRIPLE="$(uname -m)-apple-macosx$TARGET"
SDK=$(xcrun --sdk macosx --show-sdk-path)
TOOLCHAIN=$(dirname "$(dirname "$(dirname "$(xcrun --find swiftc)")")")
XCODE_BUILD=$(xcodebuild -version | awk '/Build version/ {print $3}')
TMP=$(mktemp -d "${TMPDIR:-/tmp}/verdict-intents.XXXXXX")
trap 'rm -rf "${TMP:?}"' EXIT

printf '%s\n' '["AppIntent"]' > "$TMP/protocols.json"
printf '%s\n' "$SOURCE" > "$TMP/sources"
printf '%s\n' "$TMP/DecisionIntent.swiftconstvalues" > "$TMP/constants"
xcrun swiftc -frontend -typecheck -parse-as-library -swift-version 6 \
  -module-name Verdict -I "$BIN_DIR" -I "$BIN_DIR/Modules" -sdk "$SDK" -target "$TRIPLE" \
  -const-gather-protocols-list "$TMP/protocols.json" \
  -emit-const-values-path "$TMP/DecisionIntent.swiftconstvalues" "$SOURCE"

OPTIONS=$(xcrun appintentsmetadataprocessor --help 2>&1 || true)
EXTRA=()
if [[ "$OPTIONS" == *--binary-file* ]]; then
  EXTRA+=(--binary-file "$APP/Contents/MacOS/Verdict")
fi
if [[ "$OPTIONS" == *--bundle-identifier* ]]; then
  EXTRA+=(--bundle-identifier "$(plutil -extract CFBundleIdentifier raw "$APP/Contents/Info.plist")")
fi
if [[ "$OPTIONS" == *--compile-time-extraction* ]]; then
  EXTRA+=(--compile-time-extraction)
fi
xcrun appintentsmetadataprocessor --output "$APP/Contents/Resources" \
  --toolchain-dir "$TOOLCHAIN" --module-name Verdict --sdk-root "$SDK" \
  --xcode-version "$XCODE_BUILD" --platform-family macOS --deployment-target "$TARGET" \
  --target-triple "$TRIPLE" --source-file-list "$TMP/sources" \
  --swift-const-vals-list "$TMP/constants" ${EXTRA[@]+"${EXTRA[@]}"}

METADATA="$APP/Contents/Resources/Metadata.appintents/extract.actionsdata"
if ! grep -q 'DecisionIntent' "$METADATA"; then
  echo "ERROR: Ask Verdict is missing from App Intents metadata" >&2
  exit 1
fi
