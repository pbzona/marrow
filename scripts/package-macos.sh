#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=${1:-}
if [[ $# != 1 || ! $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo 'Usage: bash scripts/package-macos.sh 1.2.3' >&2
    exit 2
fi
[[ $(uname -sm) == 'Darwin arm64' ]] || { echo 'Requires Apple Silicon macOS' >&2; exit 1; }
export MACOSX_DEPLOYMENT_TARGET=15.0
mkdir -p build/{dist,media-src}
stage=$(mktemp -d "$PWD/build/package.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/image/Marrow.app"
bin="$app/Contents/MacOS"
resources="$app/Contents/Resources"
plist="$app/Contents/Info.plist"
mkdir -p "$bin" "$resources/Licenses"
cp assets/Info.plist "$plist"
plutil -insert CFBundleShortVersionString -string "$version" "$plist"
plutil -insert CFBundleVersion -string "$version" "$plist"
plutil -lint "$plist"
cp assets/Marrow.icns "$resources/"
cp assets/{Blood-LICENSE,Media-Notices}.txt "$resources/Licenses/"
blood build -o "$bin/Marrow"

(
    cd build/media-src
    bash ../../scripts/build-media.sh
)
cp build/media-src/bin/{ffmpeg,ffprobe} "$bin/"
cp build/media-src/licenses/* "$resources/Licenses/"
for exe in "$bin/"{Marrow,ffmpeg,ffprobe}; do
    [[ $(lipo -archs "$exe") == arm64 ]]
    otool -L "$exe" | awk 'NR > 1 && $1 !~ /^\/(usr\/lib|System\/Library)\// {print "Unexpected dependency: " $1; exit 1}'
done
# Sign embedded code inside out. No Developer ID credentials required.
codesign --force --sign - "$bin/ffmpeg" "$bin/ffprobe"
codesign --force --sign - "$app"
codesign --verify --deep --strict --verbose "$app"

# An empty cache and failing PATH stub ensure pitch rendering uses the bundle.
ln -s /usr/bin/false "$stage/ffmpeg"
MARROW_BINARY="$bin/Marrow" MARROW_MEDIA_CACHE="$stage/cache" PATH="$stage:$PATH" python3 tests/roundtrip.py
"$bin/ffmpeg" -v error -i fixtures/pulse.wav -c:a libmp3lame "$stage/check.mp3"
[[ $("$bin/ffprobe" -v error -show_entries stream=codec_name -of csv=p=0 "$stage/check.mp3") == mp3 ]]

base="Marrow-$version"
dmg="$base-macos-arm64.dmg"
sources="$base-media-sources"
mkdir "$stage/$sources"
cp scripts/build-media.sh assets/Media-Notices.txt build/media-src/{ffmpeg-9.1.tar.xz,lame-4.1.tar.gz} "$stage/$sources/"
COPYFILE_DISABLE=1 tar -czf "$stage/$sources.tar.gz" -C "$stage" "$sources"
ln -s /Applications "$stage/image/Applications"
hdiutil create -volname Marrow -srcfolder "$stage/image" -fs HFS+ -format UDZO "$stage/$dmg"
hdiutil verify "$stage/$dmg"
(cd "$stage" && shasum -a 256 "$dmg" > "$dmg.sha256")
mv "$stage/$dmg" "$stage/$dmg.sha256" "$stage/$sources.tar.gz" build/dist/
