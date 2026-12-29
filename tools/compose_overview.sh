#!/usr/bin/env bash
# Puts three pictures side by side in phone frames, for the top of the README:
#   bash tools/compose_overview.sh screenshots
set -euo pipefail
dir=$1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

for name in network jwt build-info; do
  # Round the screen, add a frame, then a soft shadow.
  magick "$dir/$name.png" -resize 500x "$work/screen.png"
  height=$(magick identify -format %h "$work/screen.png")
  magick "$work/screen.png" \
    \( -size "500x$height" xc:black -fill white \
      -draw "roundrectangle 0,0,499,$((height - 1)),58,58" \) \
    -alpha off -compose CopyOpacity -composite "$work/round.png"
  magick -size "524x$((height + 24))" xc:none -fill '#3a4160' \
    -draw "roundrectangle 0,0,523,$((height + 23)),70,70" -fill '#05060a' \
    -draw "roundrectangle 3,3,520,$((height + 20)),67,67" \
    "$work/round.png" -geometry +12+12 -compose over -composite "$work/framed.png"
  magick "$work/framed.png" \( +clone -background black -shadow 60x24+0+18 \) \
    +swap -background none -layers merge +repage "$work/$name.png"
done

magick -size 1900x1180 gradient:'#4c5bd4-#1b2050' \
  "$work/network.png" -geometry +50+110 -compose over -composite \
  "$work/build-info.png" -geometry +1226+110 -compose over -composite \
  "$work/jwt.png" -geometry +638+40 -compose over -composite \
  \( -size 1900x1180 xc:black -fill white -draw 'roundrectangle 0,0,1899,1179,40,40' \) \
  -alpha off -compose CopyOpacity -composite -strip -quality 90 \
  "$dir/overview.webp"
