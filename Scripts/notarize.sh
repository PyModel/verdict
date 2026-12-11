#!/usr/bin/env bash
set -euo pipefail

fail() {
  echo "error: $*" >&2
  exit 1
}

validate_only=false
if [[ "${1:-}" == --validate-only ]]; then
  validate_only=true
  shift
fi
(($# == 1)) || fail "usage: notarize.sh [--validate-only] IMAGE.dmg (auth: NOTARY_KEY_PATH, NOTARY_KEY_ID and NOTARY_ISSUER, or NOTARYTOOL_PROFILE)"

image=$1
[[ -f "$image" && "$image" == *.dmg ]] || fail "not a disk image: $image"
image="$(cd "$(dirname "$image")" && pwd -P)/$(basename "$image")"

key_path=${NOTARY_KEY_PATH:-}
key_id=${NOTARY_KEY_ID:-}
issuer=${NOTARY_ISSUER:-}
profile=${NOTARYTOOL_PROFILE:-}
if [[ -n "$profile" ]]; then
  [[ -z "$key_path$key_id$issuer" ]] || fail "use either NOTARYTOOL_PROFILE or an API key, not both"
  auth=(--keychain-profile "$profile")
elif [[ "$validate_only" == false ]]; then
  [[ -n "$key_path" && -n "$key_id" && -n "$issuer" ]] || fail "set NOTARY_KEY_PATH, NOTARY_KEY_ID and NOTARY_ISSUER, or NOTARYTOOL_PROFILE"
  [[ -f "$key_path" ]] || fail "API key file not found: $key_path"
  auth=(--key "$key_path" --key-id "$key_id" --issuer "$issuer")
fi

work=$(mktemp -d "${TMPDIR:-/tmp}/verdict-notary.XXXXXX")
mount_path="$work/mount"
is_mounted=false
cleanup() {
  if [[ "$is_mounted" == true ]]; then
    hdiutil detach "$mount_path" -quiet || true
  fi
  rm -rf "${work:?}"
}
trap cleanup EXIT

developer_id_team() {
  local signature
  signature=$(codesign -dvvv "$1" 2>&1)
  [[ "$signature" == *"Authority=Developer ID Application:"* ]] || fail "not signed with a Developer ID Application certificate: $1"
  [[ "$signature" == *"Timestamp="* ]] || fail "the signature has no secure timestamp: $1"
  sed -n 's/^TeamIdentifier=//p' <<< "$signature" | head -n 1
}

codesign --verify --strict "$image"
image_team=$(developer_id_team "$image")
[[ -n "$image_team" && "$image_team" != "not set" ]] || fail "the disk image signature has no Team ID"

mkdir -p "$mount_path"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mount_path" "$image"
is_mounted=true
apps=()
while IFS= read -r -d '' candidate; do
  apps+=("$candidate")
done < <(find "$mount_path" -maxdepth 1 -type d -name '*.app' -print0)
((${#apps[@]} == 1)) || fail "the disk image must hold exactly one app"
app=${apps[0]}

codesign --verify --deep --strict "$app"
app_team=$(developer_id_team "$app")
[[ "$app_team" == "$image_team" ]] || fail "the app and the disk image have different Team IDs"

native=0
while IFS= read -r -d '' candidate; do
  [[ "$(file -b "$candidate")" == Mach-O* ]] || continue
  codesign --verify --strict "$candidate"
  signature=$(codesign -dvvv "$candidate" 2>&1)
  [[ "$signature" == *"TeamIdentifier=$image_team"* ]] || fail "native code has another Team ID: $candidate"
  [[ "$signature" == *"runtime"* ]] || fail "native code lacks the hardened runtime: $candidate"
  [[ "$signature" == *"Timestamp="* ]] || fail "native code lacks a secure timestamp: $candidate"
  native=$((native + 1))
done < <(find "$app" -type f -print0)
((native > 0)) || fail "the app holds no native code"
echo "Verified $native Developer ID signed Mach-O files."

entitlements=$(codesign -d --entitlements - "$app") || fail "cannot read the app entitlements"
if [[ "$entitlements" == *"com.apple.security.get-task-allow"* ]]; then
  fail "the app has the development-only get-task-allow entitlement"
fi

hdiutil detach "$mount_path" -quiet
is_mounted=false

if [[ "$validate_only" == true ]]; then
  echo "Notarization preflight passed: $image"
  exit 0
fi

result="${image%.dmg}-notary-result.json"
log="${image%.dmg}-notary-log.json"
status=""
submission=""
read_result() {
  status=$(plutil -extract status raw -o - "$result" 2>/dev/null || true)
  submission=$(plutil -extract id raw -o - "$result" 2>/dev/null || true)
}

exit_code=0
for attempt in 1 2 3; do
  echo "Submitting $(basename "$image") to the Apple notary service..."
  exit_code=0
  xcrun notarytool submit "${auth[@]}" --wait --timeout 30m --no-progress --output-format json "$image" > "$result" || exit_code=$?
  read_result
  [[ -z "$submission" && "$attempt" -lt 3 ]] || break
  echo "warning: the upload failed (exit $exit_code) before Apple assigned a submission id; retrying" >&2
  sleep $((attempt * 30))
done

case "$status" in
  Accepted|Invalid|Rejected) ;;
  *)
    if [[ -n "$submission" ]]; then
      echo "Waiting again on submission $submission (status '${status:-unknown}')..."
      exit_code=0
      xcrun notarytool wait "${auth[@]}" --timeout 30m --output-format json "$submission" > "$result" || exit_code=$?
      read_result
    fi
    ;;
esac

if [[ "$status" != Accepted ]]; then
  if [[ -n "$submission" ]]; then
    xcrun notarytool log "${auth[@]}" "$submission" "$log" || true
  fi
  fail "notarization ended with exit $exit_code and status '${status:-unknown}'; see $result and $log"
fi

staple_and_assess() {
  xcrun stapler staple "$image" &&
    xcrun stapler validate "$image" &&
    spctl --assess --type open --context context:primary-signature --verbose=4 "$image"
}

delay=15
for attempt in 1 2 3 4 5 6; do
  staple_and_assess && break
  ((attempt < 6)) || fail "could not staple and assess the ticket after $attempt attempts"
  echo "warning: stapling failed; retrying in ${delay}s" >&2
  sleep "$delay"
  delay=$((delay * 2))
done
echo "Notarized and stapled: $image"
