#!/usr/bin/env bash
set -euo pipefail

dir=$(cd "$(dirname "$0")" && pwd)
command -v rsvg-convert > /dev/null || { echo "error: rsvg-convert is missing (brew install librsvg)" >&2; exit 1; }
rsvg-convert --width 640 --height 400 --output "$dir/background.png" "$dir/background.svg"
rsvg-convert --width 1280 --height 800 --output "$dir/background@2x.png" "$dir/background.svg"
echo "Rendered $dir/background.png and $dir/background@2x.png"
