#!/bin/bash
# Refreshes the asset catalog from the originals in assets/ (the source of truth).
# The About banners are downscaled to 2x of the 320 pt window, like before.
set -e
cd "$(dirname "$0")/.."
CAT=macPiano/Resources/Assets.xcassets
cp assets/macPiano.svg "$CAT/Logo.imageset/macPiano.svg"
sync() { sips --resampleWidth "$3" "assets/about/$2" --out "$CAT/$1.imageset/$1@2x.png" >/dev/null; }
sync AboutMacPianoLight macPiano_banner_light.png 640
sync AboutMacPianoDark macPiano_banner_dark.png 640
sync AboutLeafLight Leaf_Company._banner_light.png 640
sync AboutLeafDark Leaf_Company._banner_dark.png 640
sync AboutKofiLight Support_me_on_Ko-fi_badge_light.png 520
sync AboutKofiDark Support_me_on_Ko-fi_badge_dark.png 520
echo "Asset catalog updated"
