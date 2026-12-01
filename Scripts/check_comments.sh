#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

scope=()
if [[ "${1:-}" == "--staged" ]]; then
  scope=(--cached)
fi

found=$(
  {
    git grep "${scope[@]}" -n -E '(^|[[:space:]])(//|/\*)' -- '*.swift' | grep -v -E '^Package\.swift:1:// swift-tools-version:'
    git grep "${scope[@]}" -n -E '(^|[[:space:]])#' -- '*.sh' | grep -v -E '^[^:]+:1:#!'
    git grep "${scope[@]}" -n -E '(^|[[:space:]])#' -- '*.yml' '*.yaml' | grep -v -E '@[0-9a-f]{40}[[:space:]]#[[:space:]]v[0-9][0-9.]*$'
    git grep "${scope[@]}" -n -E '(^|[[:space:]])(//|/\*)' -- '*.js' '*.mjs' '*.jsonc'
    git grep "${scope[@]}" -n -E '(^|[[:space:]])#' -- '*.py'
    git grep "${scope[@]}" -n -F '<!--' -- '*.svg' '*.xml' '*.html'
  } || true
)

if [[ -n "$found" ]]; then
  printf 'Comments are not allowed in this repository; make the code say it instead:\n%s\n' "$found" >&2
  exit 1
fi
echo "No comments found."
