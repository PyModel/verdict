#!/usr/bin/env bash
# Builds the llama-server that Verdict bundles: one static binary that links only macOS system libraries.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
# Decider v1.3 support (protocol v4) lives on this branch of a llama.cpp fork, pinned to one commit.
LLAMA_REPO=https://github.com/vblanco20-1/llama.cpp
LLAMA_COMMIT=a87069d5ec4a1ad46c2f0d43e0f5b2c3f97e8629
LLAMA_DIR=${LLAMA_DIR:-$ROOT/build/llama.cpp}
BUILD_DIR="$LLAMA_DIR/build-verdict"
MACOS_MIN_VERSION=${MACOS_MIN_VERSION:-14.0}
OUT="$ROOT/build/llama-server"

if [[ ! -d "$LLAMA_DIR/.git" ]]; then
  echo "Fetching llama.cpp $LLAMA_COMMIT into $LLAMA_DIR"
  git init -q "$LLAMA_DIR"
  git -C "$LLAMA_DIR" remote add origin "$LLAMA_REPO"
  git -C "$LLAMA_DIR" fetch -q --depth 1 origin "$LLAMA_COMMIT"
  git -C "$LLAMA_DIR" checkout -q FETCH_HEAD
  git -C "$LLAMA_DIR" apply "$ROOT"/patches/*.patch
fi

# The web UI is off: it is not needed, and its prebuilt download breaks this branch's build.
cmake -S "$LLAMA_DIR" -B "$BUILD_DIR" -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_DEPLOYMENT_TARGET="$MACOS_MIN_VERSION" -DBUILD_SHARED_LIBS=OFF -DGGML_METAL=ON -DGGML_METAL_EMBED_LIBRARY=ON -DGGML_NATIVE=OFF -DLLAMA_OPENSSL=OFF -DLLAMA_BUILD_TESTS=OFF -DLLAMA_USE_PREBUILT_UI=OFF -DLLAMA_BUILD_UI=OFF -DLLAMA_BUILD_HTML=OFF
cmake --build "$BUILD_DIR" --target llama-server -j "$(sysctl -n hw.ncpu)"

mkdir -p "$ROOT/build"
cp "$BUILD_DIR/bin/llama-server" "$OUT"

# Another Mac has no Homebrew libraries, so any non-system dylib is a packaging bug.
if otool -L "$OUT" | tail -n +2 | grep -vE '^[[:space:]]+/(System/Library|usr/lib)/' >/dev/null; then
  echo "ERROR: $OUT links non-system libraries:" >&2
  otool -L "$OUT" >&2
  exit 1
fi

echo "Built $OUT from llama.cpp $(git -C "$LLAMA_DIR" rev-parse --short HEAD)$(git -C "$LLAMA_DIR" diff --quiet || echo ' + patches')"
