#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
fail() { echo "generate_appcast: $*" >&2; exit 1; }

DMG="${1:?usage: generate_appcast.sh <Verdict-<version>.dmg> <appcast.xml>}"
OUTPUT="${2:?usage: generate_appcast.sh <Verdict-<version>.dmg> <appcast.xml>}"
ACCOUNT="${BUNDLE_ID:-com.pymodel.verdict}"
FEED_URL="https://verdict.pymodel.com/appcast.xml"
[[ -f "$DMG" ]] || fail "no disk image at $DMG"
TOOL="${SPARKLE_GENERATE_APPCAST:-.build/artifacts/sparkle/Sparkle/bin/generate_appcast}"
[[ -x "$TOOL" ]] || swift package resolve > /dev/null
[[ -x "$TOOL" ]] || fail "Sparkle's generate_appcast is not at $TOOL; run swift package resolve"

WORK=$(mktemp -d "${TMPDIR:-/tmp}/verdict-appcast.XXXXXX")
MOUNT="$WORK/mount"
trap 'hdiutil detach "$MOUNT" -quiet 2>/dev/null || true; rm -rf "${WORK:?}"' EXIT

mkdir -p "$MOUNT"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$MOUNT" "$DMG"
PLISTS=()
while IFS= read -r -d '' PLIST; do PLISTS+=("$PLIST"); done \
  < <(find "$MOUNT" -maxdepth 3 -path '*.app/Contents/Info.plist' -print0)
(( ${#PLISTS[@]} == 1 )) || fail "the image must hold exactly one app"
VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "${PLISTS[0]}")
BUILD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "${PLISTS[0]}")
IMAGE_FEED=$(/usr/libexec/PlistBuddy -c 'Print :SUFeedURL' "${PLISTS[0]}" 2>/dev/null || true)
IMAGE_KEY=$(/usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' "${PLISTS[0]}" 2>/dev/null || true)
hdiutil detach "$MOUNT" -quiet
[[ "$BUILD" =~ ^[1-9][0-9]*$ ]] || fail "build '$BUILD' is not a positive integer; Sparkle orders updates by it"
[[ "$IMAGE_FEED" == "$FEED_URL" ]] || fail "the app in the image reads its updates from '$IMAGE_FEED', not $FEED_URL"
[[ -n "$IMAGE_KEY" ]] || fail "the app in the image has no SUPublicEDKey, so it would refuse every update"
[[ "$(basename "$DMG")" == "Verdict-$VERSION.dmg" ]] || fail "the image must be named Verdict-$VERSION.dmg"

PREFIX="https://github.com/PyModel/verdict/releases/download/v$VERSION/"
STAGE="$WORK/release"
mkdir -p "$STAGE"
ln "$DMG" "$STAGE/" 2>/dev/null || cp "$DMG" "$STAGE/"
python3 -I -B Scripts/release_notes.py "$VERSION" CHANGELOG.md > "$STAGE/Verdict-$VERSION.html" || fail "CHANGELOG.md has no notes for $VERSION"
ARGS=(--download-url-prefix "$PREFIX" --link "https://github.com/PyModel/verdict/releases/tag/v$VERSION"
      --embed-release-notes --full-release-notes-url "https://github.com/PyModel/verdict/releases"
      --maximum-versions 1 --maximum-deltas 0 -o "$STAGE/appcast.xml" "$STAGE")
if [[ -n "${SPARKLE_PRIVATE_KEY:-}" ]]; then
  printf '%s\n' "$SPARKLE_PRIVATE_KEY" | "$TOOL" --ed-key-file - "${ARGS[@]}"
else
  "$TOOL" --account "$ACCOUNT" "${ARGS[@]}"
fi

FEED="$STAGE/appcast.xml"
[[ -s "$FEED" ]] || fail "generate_appcast wrote no feed"
xmllint --noout "$FEED"
grep -Fq "url=\"${PREFIX}Verdict-$VERSION.dmg\"" "$FEED" || fail "the feed does not point at ${PREFIX}Verdict-$VERSION.dmg"
grep -Fq 'sparkle:edSignature=' "$FEED" || fail "the feed is not EdDSA-signed"
grep -Fq '<description>' "$FEED" || fail "the feed carries no release notes"
grep -Fq "<sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>" "$FEED" || fail "the feed does not name version $VERSION"
grep -Fq "<sparkle:version>$BUILD</sparkle:version>" "$FEED" || fail "the feed does not name build $BUILD"
SIGNATURE=$(sed -n 's/.*sparkle:edSignature="\([^"]*\)".*/\1/p' "$FEED" | head -n 1)
swift Scripts/verify_update_signature.swift "$DMG" "$SIGNATURE" "$IMAGE_KEY" || fail "installed copies would reject this update"
mkdir -p "$(dirname "$OUTPUT")"
mv "$FEED" "$OUTPUT"
echo "Signed appcast for Verdict $VERSION ($BUILD): $OUTPUT"
