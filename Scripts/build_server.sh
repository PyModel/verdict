#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
LLAMA_REPO=https://github.com/ggml-org/llama.cpp
LLAMA_COMMIT=9d6f04fa99936708b9df140b7b2df62a8925afd5
DEFAULT_LLAMA_DIR="$ROOT/build/llama.cpp"
LLAMA_DIR=${LLAMA_DIR:-$DEFAULT_LLAMA_DIR}
BUILD_DIR="$LLAMA_DIR/build-verdict"
MACOS_MIN_VERSION=${MACOS_MIN_VERSION:-14.0}
OUT="$ROOT/build/llama-server"
PATCHES=("$ROOT"/patches/*.patch)
SOURCE_ID="$LLAMA_COMMIT $(cat "${PATCHES[@]}" | shasum -a 256 | cut -d' ' -f1)"
STAMP=.verdict-source

patches_applied() (
  local snapshot i
  snapshot=$(mktemp -d) || return 1
  trap 'rm -rf "$snapshot"' EXIT
  git init -q "$snapshot" || return 1
  git -C "$1" apply --numstat "${PATCHES[@]}" | cut -f3- | sort -u > "$snapshot/paths" || return 1
  tar -C "$1" -cf - -T "$snapshot/paths" | tar -C "$snapshot" -xf - || return 1
  for ((i=${#PATCHES[@]} - 1; i >= 0; i--)); do
    git -C "$snapshot" apply --reverse "${PATCHES[i]}" 2>/dev/null || return 1
  done
)

fetch_patched_source() {
  local target=$1
  local staging="$target.staging"
  rm -rf "${staging:?}"
  echo "Fetching llama.cpp $LLAMA_COMMIT and applying ${#PATCHES[@]} patches"
  git init -q "$staging"
  git -C "$staging" remote add origin "$LLAMA_REPO"
  git -C "$staging" fetch -q --depth 1 origin "$LLAMA_COMMIT"
  git -C "$staging" checkout -q FETCH_HEAD
  git -C "$staging" apply "${PATCHES[@]}"
  printf '%s\n' "$SOURCE_ID" > "$staging/$STAMP"
  rm -rf "${target:?}"
  mv "$staging" "$target"
}

if [[ "$LLAMA_DIR" == "$DEFAULT_LLAMA_DIR" ]]; then
  if [[ "$(cat "$LLAMA_DIR/$STAMP" 2>/dev/null)" != "$SOURCE_ID" ]]; then
    if [[ ! -e "$LLAMA_DIR/$STAMP" && -d "$LLAMA_DIR/.git" && "$(git -C "$LLAMA_DIR" rev-parse HEAD)" == "$LLAMA_COMMIT" ]] && patches_applied "$LLAMA_DIR"; then
      printf '%s\n' "$SOURCE_ID" > "$LLAMA_DIR/$STAMP"
    else
      fetch_patched_source "$LLAMA_DIR"
    fi
  fi
else
  if [[ ! -d "$LLAMA_DIR/.git" ]] || ! patches_applied "$LLAMA_DIR"; then
    echo "ERROR: $LLAMA_DIR must be a llama.cpp checkout with every patch in patches/ applied" >&2
    exit 1
  fi
  if [[ "$(git -C "$LLAMA_DIR" rev-parse HEAD)" != "$LLAMA_COMMIT" ]]; then
    echo "WARNING: $LLAMA_DIR is not at the pinned commit $LLAMA_COMMIT" >&2
  fi
fi

cmake -S "$LLAMA_DIR" -B "$BUILD_DIR" -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_DEPLOYMENT_TARGET="$MACOS_MIN_VERSION" -DBUILD_SHARED_LIBS=OFF -DGGML_METAL=ON -DGGML_METAL_EMBED_LIBRARY=ON -DGGML_NATIVE=OFF -DLLAMA_OPENSSL=OFF -DLLAMA_BUILD_TESTS=OFF -DLLAMA_USE_PREBUILT_UI=OFF -DLLAMA_BUILD_UI=OFF -DLLAMA_BUILD_HTML=OFF -DVERDICT_SERVER_TESTS="$ROOT/Scripts"
CCACHE_BASEDIR=${CCACHE_BASEDIR-$(realpath "$LLAMA_DIR")} \
  cmake --build "$BUILD_DIR" --target llama-server verdict-queue-test -j "$(sysctl -n hw.ncpu)"

"$BUILD_DIR/bin/verdict-queue-test"

mkdir -p "$ROOT/build"
cp "$BUILD_DIR/bin/llama-server" "$OUT"

MACOS_MIN_VERSION="$MACOS_MIN_VERSION" "$ROOT/Scripts/check_server.sh" "$OUT"

echo "Built $OUT from llama.cpp $(git -C "$LLAMA_DIR" rev-parse --short HEAD) with ${#PATCHES[@]} patches"
