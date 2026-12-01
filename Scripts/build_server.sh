#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
DECIDER_FORK_REPO=https://github.com/vblanco20-1/llama.cpp
DECIDER_FORK_COMMIT=a87069d5ec4a1ad46c2f0d43e0f5b2c3f97e8629
LLAMA_DIR=${LLAMA_DIR:-$ROOT/build/llama.cpp}
BUILD_DIR="$LLAMA_DIR/build-verdict"
MACOS_MIN_VERSION=${MACOS_MIN_VERSION:-14.0}
OUT="$ROOT/build/llama-server"

if [[ ! -d "$LLAMA_DIR/.git" ]]; then
  echo "Fetching llama.cpp $DECIDER_FORK_COMMIT into $LLAMA_DIR"
  git init -q "$LLAMA_DIR"
  git -C "$LLAMA_DIR" remote add origin "$DECIDER_FORK_REPO"
  git -C "$LLAMA_DIR" fetch -q --depth 1 origin "$DECIDER_FORK_COMMIT"
  git -C "$LLAMA_DIR" checkout -q FETCH_HEAD
  git -C "$LLAMA_DIR" apply "$ROOT"/patches/*.patch
fi

cmake -S "$LLAMA_DIR" -B "$BUILD_DIR" -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_DEPLOYMENT_TARGET="$MACOS_MIN_VERSION" -DBUILD_SHARED_LIBS=OFF -DGGML_METAL=ON -DGGML_METAL_EMBED_LIBRARY=ON -DGGML_NATIVE=OFF -DLLAMA_OPENSSL=OFF -DLLAMA_BUILD_TESTS=OFF -DLLAMA_USE_PREBUILT_UI=OFF -DLLAMA_BUILD_UI=OFF -DLLAMA_BUILD_HTML=OFF
cmake --build "$BUILD_DIR" --target llama-server -j "$(sysctl -n hw.ncpu)"

mkdir -p "$ROOT/build"
cp "$BUILD_DIR/bin/llama-server" "$OUT"

"$ROOT/Scripts/check_server.sh" "$OUT"

echo "Built $OUT from llama.cpp $(git -C "$LLAMA_DIR" rev-parse --short HEAD)$(git -C "$LLAMA_DIR" diff --quiet || echo ' + patches')"
