#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

attempts=${RESOLVE_ATTEMPTS:-4}
delay=5
for attempt in $(seq 1 "$attempts"); do
  if swift package resolve; then
    exit 0
  fi
  if (( attempt == attempts )); then
    echo "::error::swift package resolve failed $attempts times" >&2
    exit 1
  fi
  echo "swift package resolve failed (attempt $attempt of $attempts); retrying in ${delay}s" >&2
  sleep "$delay"
  delay=$((delay * 3))
done
