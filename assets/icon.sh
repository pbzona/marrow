#!/bin/sh
# Rebuild the classic macOS icon from the editable vector using only macOS tools.
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
setdir="$tmp/Marrow.iconset"
mkdir "$setdir"
sips -s format png Marrow.svg --out "$tmp/master.png" >/dev/null
for size in 16 32 128 256 512; do
    sips -Z "$size" "$tmp/master.png" --out "$setdir/icon_${size}x${size}.png" >/dev/null
    sips -Z "$((size * 2))" "$tmp/master.png" --out "$setdir/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$setdir" -o Marrow.icns
