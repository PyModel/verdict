#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

if (($#)); then
  echo "Scripts/test.sh runs the whole suite the way ci does and takes no arguments. Use swift test --filter while you iterate, then run this before you finish." >&2
  exit 2
fi

python3 -I Scripts/check_source_size.py
tmp=${TMPDIR:-/tmp}
log=$(mktemp "${tmp%/}/verdict-swift-test.XXXXXX")
status=0
swift test -Xswiftc -warnings-as-errors >"$log" 2>&1 || status=$?

grep -E 'error:|✘|recorded an issue| failed \(' "$log" | head -n 60 || true
tail -n 3 "$log"
echo "Full log: $log"
if ((status == 0)); then
  echo "swift test passed."
else
  echo "swift test failed with exit $status." >&2
fi
exit "$status"
