#!/bin/sh
# Renders the word pictures in this folder into Assets.xcassets/WordArt (2x and 3x of 220 pt).
# Needs Google Chrome; run after editing an SVG.
set -eu
cd "$(dirname "$0")"
chrome="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
assets="../../KashirWords/Assets.xcassets/WordArt"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$assets"
printf '{\n  "info" : { "author" : "xcode", "version" : 1 },\n  "properties" : { "provides-namespace" : true }\n}\n' > "$assets/Contents.json"
for svg in *.svg; do
  name="${svg%.svg}"
  set_dir="$assets/$name.imageset"
  mkdir -p "$set_dir"
  # Chrome may linger after writing the file, hence the alarm.
  perl -e 'alarm 40; exec @ARGV' "$chrome" --headless --disable-gpu --no-first-run --user-data-dir="$work/profile" \
    --default-background-color=00000000 --hide-scrollbars --window-size=512,512 --force-device-scale-factor=2 \
    --screenshot="$work/$name.png" "file://$PWD/$svg" >/dev/null 2>&1 || true
  test -s "$work/$name.png"
  sips -z 440 440 "$work/$name.png" --out "$set_dir/$name@2x.png" >/dev/null
  sips -z 660 660 "$work/$name.png" --out "$set_dir/$name@3x.png" >/dev/null
  printf '{\n  "images" : [\n    { "idiom" : "universal", "scale" : "1x" },\n    { "filename" : "%s@2x.png", "idiom" : "universal", "scale" : "2x" },\n    { "filename" : "%s@3x.png", "idiom" : "universal", "scale" : "3x" }\n  ],\n  "info" : { "author" : "xcode", "version" : 1 }\n}\n' "$name" "$name" > "$set_dir/Contents.json"
done
