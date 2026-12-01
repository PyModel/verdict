#!/usr/bin/env bash
set -euo pipefail

SERVER=${1:?usage: check_server.sh path/to/llama-server}

if otool -L "$SERVER" | tail -n +2 | grep -vE '^[[:space:]]+/(System/Library|usr/lib)/' >/dev/null; then
  echo "ERROR: $SERVER links non-system libraries:" >&2
  otool -L "$SERVER" >&2
  exit 1
fi

"$SERVER" --version
