#!/usr/bin/env bash
set -euo pipefail

fail() {
  echo "error: $*" >&2
  exit 1
}

(($# == 2)) || fail "usage: make_dmg.sh APP_PATH OUTPUT.dmg (APP_IDENTITY signs the disk image)"
app_path=$1
output_path=$2
identity=${APP_IDENTITY:-}

[[ -d "$app_path" && -f "$app_path/Contents/Info.plist" ]] || fail "not a macOS app bundle: $app_path"
[[ "$output_path" == *.dmg ]] || fail "the output must end in .dmg: $output_path"
[[ ! -e "$output_path" ]] || fail "the output already exists: $output_path"
app_name=$(basename "$app_path" .app)
settings_dir=$(cd "$(dirname "$0")/dmg" && pwd)
dmgbuild=${DMGBUILD:-dmgbuild}
command -v "$dmgbuild" > /dev/null || fail "dmgbuild is missing: python3 -m pip install --require-hashes -r Scripts/dmg/requirements.txt"
[[ -f "$app_path/Contents/Resources/AppIcon.icns" ]] || fail "the app has no AppIcon.icns to use as the volume icon"
[[ -f "$settings_dir/background.png" && -f "$settings_dir/background@2x.png" ]] || fail "the window background is missing: run Scripts/dmg/render_background.sh"

codesign --verify --deep --strict "$app_path"
if [[ -n "$identity" ]]; then
  app_signature=$(codesign -dvvv "$app_path" 2>&1)
  [[ "$app_signature" == *"Authority=Developer ID Application:"* ]] || fail "the app is not signed with a Developer ID Application certificate"
  [[ "$app_signature" == *"Timestamp="* ]] || fail "the app signature has no secure timestamp"
fi

work=$(mktemp -d "${TMPDIR:-/tmp}/verdict-dmg.XXXXXX")
mount_path="$work/mount"
is_mounted=false
cleanup() {
  if [[ "$is_mounted" == true ]]; then
    hdiutil detach "$mount_path" -quiet || true
  fi
  rm -rf "${work:?}"
}
trap cleanup EXIT

mkdir -p "$mount_path" "$(dirname "$output_path")"
image="$work/$app_name.dmg"
"$dmgbuild" -s "$settings_dir/settings.py" -D "app=$app_path" -D "settings_dir=$settings_dir" "$app_name" "$image" > /dev/null

if [[ -n "$identity" ]]; then
  codesign --force --timestamp --sign "$identity" "$image"
  codesign --verify --strict "$image"
  image_signature=$(codesign -dvvv "$image" 2>&1)
  [[ "$image_signature" == *"Authority=Developer ID Application:"* ]] || fail "the disk image is not signed with a Developer ID Application certificate"
  [[ "$image_signature" == *"Timestamp="* ]] || fail "the disk image signature has no secure timestamp"
else
  echo "warning: APP_IDENTITY is not set, so the disk image is unsigned" >&2
fi

hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mount_path" "$image"
is_mounted=true
[[ -d "$mount_path/$app_name.app" ]] || fail "the disk image does not contain $app_name.app"
[[ -L "$mount_path/Applications" && "$(readlink "$mount_path/Applications")" == /Applications ]] || fail "the disk image has no Applications link"
codesign --verify --deep --strict "$mount_path/$app_name.app"
cmp -s "$mount_path/.VolumeIcon.icns" "$app_path/Contents/Resources/AppIcon.icns" || fail "the disk image does not carry the app icon as its volume icon"
finder_flags=$(xattr -px com.apple.FinderInfo "$mount_path" | tr -d ' \n' | cut -c17-20)
(( (16#$finder_flags & 16#0400) != 0 )) || fail "the volume icon is not switched on"
[[ -f "$mount_path/.background.tiff" && -f "$mount_path/.DS_Store" ]] || fail "the disk image has no window layout"
hdiutil detach "$mount_path" -quiet
is_mounted=false

mv "$image" "$output_path"
echo "Created $output_path"
