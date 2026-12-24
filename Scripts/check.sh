#!/usr/bin/env bash
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1

group=${1:-all}
if (($# > 1)) || [[ ! "$group" =~ ^(all|lint|test)$ ]]; then
  echo "Usage: Scripts/check.sh [lint|test]. Run it without an argument before a pull request; ci runs one group per job." >&2
  exit 2
fi

failed=()
trap 'exit 130' INT

check() {
  local name=$1 started=$SECONDS result=passed
  shift
  printf '\n==> %s: %s\n' "$name" "$*"
  if ! "$@"; then
    result=FAILED
    failed+=("$name: $*")
  fi
  printf '==> %s %s in %ss\n' "$name" "$result" "$((SECONDS - started))"
}

if [[ "$group" != test ]]; then
  check "Shell scripts" shellcheck --external-sources Scripts/*.sh
  check "Workflow tokens" Scripts/check_workflows.sh
  check "Test waits" Scripts/check_test_waits.sh
  check "Swift package flags" python3 -I -B Scripts/test_package_app.py
  check "Comment finder" python3 -I -B Scripts/test_find_comments.py
  check "Release notes" python3 -I -B Scripts/test_release_notes.py
  check "No comments" Scripts/check_comments.sh
  check "Model evaluation" python3 -I -B Scripts/test_evaluate_model.py
  check "Python SDK" python3 -I -B -m unittest discover -s SDKs/python
  check "TypeScript SDK" node --test SDKs/typescript/test.mjs
  check "Edge worker" node --test edge/test/*.test.js
fi
if [[ "$group" != lint ]]; then
  check "Swift packages" Scripts/resolve_packages.sh
  check "Swift build" swift build -Xswiftc -warnings-as-errors
  check "Swift tests" Scripts/test.sh
fi

echo
if ((${#failed[@]})); then
  echo "Failed:" >&2
  printf '  %s\n' "${failed[@]}" >&2
  exit 1
fi
if [[ "$group" != all ]]; then
  echo "Every $group check passed."
  exit 0
fi
echo "Every check passed. Ready for a pull request."
echo "Only ci covers the pull request title, the llama-server build and the packaged, signed app."
echo "After a change to patches/, Scripts/build_server.sh or Scripts/package_app.sh, run both of those scripts too."
