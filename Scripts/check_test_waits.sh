#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

root=${1:-Tests}
minimum=30
found=""

while IFS= read -r hit; do
  seconds=$(sed -E 's/.*within\(\.seconds\(([0-9]+)\).*/\1/' <<<"$hit")
  ((seconds >= minimum)) || found+="$hit"$'\n'
done < <(grep -rn --include='*.swift' -E 'within\(\.seconds\([0-9]+\)' "$root" || true)

while IFS= read -r hit; do
  seconds=$(sed -E 's/.*Duration = \.seconds\(([0-9]+)\).*/\1/' <<<"$hit")
  ((seconds >= minimum)) || found+="$hit"$'\n'
done < <(grep -rn --include='*.swift' -E 'func within\(_ limit: Duration = \.seconds\([0-9]+\)' "$root" || true)

found+=$(grep -rn --include='*.swift' -E 'within\(\.(milliseconds|microseconds|nanoseconds)\(' "$root" || true)$'\n'
found+=$(grep -rn --include='*.swift' -E '(ContinuousClock|SuspendingClock)\.now( \+|\.advanced\(by:)' "$root" | grep -v -E 'let deadline = ContinuousClock\.now \+ limit$' || true)$'\n'

if [[ -n "${found//$'\n'/}" ]]; then
  printf 'Tests run in parallel and a busy main actor can stall them for seconds, so a wait must not give up early.\nWait with within { } and a limit of at least %s seconds; it returns as soon as the condition holds:\n%s\n' "$minimum" "$found" >&2
  exit 1
fi
echo "Every test wait allows at least $minimum seconds."
