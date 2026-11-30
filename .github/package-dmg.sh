#!/bin/bash
set -euo pipefail

volume_name="Hum"
image_rw="Hum-rw.dmg"
image_final="Hum.dmg"
mount_dir="$PWD/build/dmg-mount"
stage_dir="$PWD/build/dmg-stage"

rm -rf "$mount_dir" "$stage_dir" "$image_rw" "$image_final"
mkdir -p "$mount_dir" "$stage_dir/.background"
ditto build/DD/Build/Products/Release/Hum.app "$stage_dir/Hum.app"
ln -s /Applications "$stage_dir/Applications"
swift .github/dmg-background.swift "$stage_dir/.background/install.png"

hdiutil create -size 1g -fs HFS+ -volname "$volume_name" -format UDRW "$image_rw"
hdiutil attach -readwrite -nobrowse -mountpoint "$mount_dir" "$image_rw"
mounted=1
cleanup() {
  if [[ "${mounted:-0}" -eq 1 ]]; then
    hdiutil detach "$mount_dir" || hdiutil detach -force "$mount_dir"
  fi
}
trap cleanup EXIT

ditto "$stage_dir/." "$mount_dir/"
osascript .github/layout-dmg.applescript "$volume_name" "$mount_dir/.background/install.png"

bless --folder "$mount_dir" --openfolder "$mount_dir"
sync
sleep 2
hdiutil detach "$mount_dir"
mounted=0
trap - EXIT

hdiutil convert "$image_rw" -format UDZO -o "$image_final"
rm "$image_rw"
