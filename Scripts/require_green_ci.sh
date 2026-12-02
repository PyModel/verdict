#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

sha=${1:?usage: require_green_ci.sh <commit> [minutes to wait]}
minutes=${2:-60}
repo=${GITHUB_REPOSITORY:?GITHUB_REPOSITORY must name the repository}
release_only='^(CHANGELOG\.md|version\.txt|\.release-please-manifest\.json)$'

ci_state() {
  gh api "repos/$repo/actions/workflows/ci.yml/runs?head_sha=$1&per_page=50" --jq "
    [.workflow_runs[]] as \$runs
    | if any(\$runs[]; .conclusion == \"success\") then \"success\"
      elif any(\$runs[]; .status != \"completed\") then \"pending\"
      elif any(\$runs[]; .conclusion == \"failure\" or .conclusion == \"timed_out\" or .conclusion == \"startup_failure\") then \"failure\"
      else \"none\" end"
}

deadline=$((SECONDS + minutes * 60))
commit=$(git rev-parse --verify "$sha^{commit}")
while true; do
  state=$(ci_state "$commit")
  case "$state" in
    success)
      echo "ci passed on $commit, so $sha ships the code it tested."
      exit 0
      ;;
    failure)
      echo "::error::ci failed on $commit. Fix it on main and release again; the release does not rerun the tests."
      exit 1
      ;;
    pending)
      if ((SECONDS >= deadline)); then
        echo "::error::ci on $commit did not finish within $minutes minutes"
        exit 1
      fi
      echo "Waiting for ci on $commit"
      sleep 30
      ;;
    none)
      parent=$(git rev-parse --verify "$commit^" 2>/dev/null || true)
      changed=$(git diff --name-only "$parent" "$commit" 2>/dev/null || true)
      if [[ -n "$parent" && -n "$changed" ]] && ! grep -qvE "$release_only" <<<"$changed"; then
        echo "$commit only changes release files, so its parent's ci decides."
        commit=$parent
        continue
      fi
      echo "::error::ci never finished on $commit, and it changes code, so nothing proves it works"
      exit 1
      ;;
    *)
      echo "::error::unexpected ci state '$state' for $commit"
      exit 1
      ;;
  esac
done
