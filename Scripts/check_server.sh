#!/usr/bin/env bash
set -euo pipefail

SERVER=${1:?usage: check_server.sh path/to/llama-server}
MACOS_MIN_VERSION=${MACOS_MIN_VERSION:-14.0}

fail() {
  echo "ERROR: $SERVER $1" >&2
  exit 1
}

if otool -L "$SERVER" | tail -n +2 | grep -vE '^[[:space:]]+/(System/Library|usr/lib)/' >/dev/null; then
  otool -L "$SERVER" >&2
  fail "links non-system libraries"
fi

archs=$(lipo -archs "$SERVER")
[[ " $archs " == *" arm64 "* ]] || fail "has no arm64 slice"

minos=$(vtool -show-build "$SERVER" | awk '$1 == "minos" { print $2; exit }')
[[ "$minos" == "$MACOS_MIN_VERSION" ]] || fail "targets macOS ${minos:-unknown}, expected $MACOS_MIN_VERSION"

embedded=$(strings - "$SERVER")
for marker in /v1/decisions macaq.hadamard_block 'must be "separate" or "isolated"' clef2 'failed a test decode (ret = %d, completion = %s)'; do
  grep -qF "$marker" <<<"$embedded" || fail "lacks the patched '$marker' support"
done

if grep -qF VERDICT_METAL_FAULT <<<"$embedded"; then
  fail "contains the Metal test harness"
fi

"$SERVER" --version
