#!/bin/bash
# Run in a directory containing the two source archives, or fetch them here.
# The release includes this script and both archives for offline rebuilding.
set -euo pipefail
export MACOSX_DEPLOYMENT_TARGET=15.0
jobs=$(sysctl -n hw.logicalcpu)
work=$(mktemp -d /tmp/marrow-media.XXXXXXXX)
trap 'rm -rf "$work"' EXIT
prefix="$work/install"

fetch() {
    local url=$1 digest=$2 file=${1##*/}
    if [[ ! -f $file ]]; then
        curl --fail --location --silent --show-error --retry 3 --proto '=https' "$url" -o "$work/$file"
        mv "$work/$file" "$file"
    fi
    echo "$digest  $file" | shasum -a 256 -c -
    tar -xf "$file" -C "$work"
}
fetch https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz 1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433
fetch https://downloads.sourceforge.net/project/lame/lame/4.1/lame-4.1.tar.gz 9e429838b6f7d222c1c8b13aba22adf51a3dbb5e85ef835a1a9dc3d17967bb11
(
    cd "$work/lame-4.1"
    ac_cv_prog_cc_c23=no ./configure --prefix="$prefix" --disable-shared --disable-decoder --disable-frontend
    make -j"$jobs"
    make install
)
(
    cd "$work/ffmpeg-9.1"
    # Local audio files and PCM pipes only. No Homebrew libraries or network protocols.
    ./configure --disable-autodetect --disable-network --disable-doc --disable-debug \
        --disable-ffplay --disable-everything --enable-libmp3lame \
        --extra-cflags="-I$prefix/include" --extra-ldflags="-L$prefix/lib" \
        --enable-protocol=file,pipe --enable-demuxer=pcm_f32le,wav,mov,matroska,ogg,flac,mp3,aac \
        --enable-muxer=wav,ipod,mp4,flac,mp3,adts,null --enable-bsf=aac_adtstoasc \
        --enable-parser=aac,opus,vorbis,flac,mpegaudio \
        --enable-decoder=pcm_f32le,pcm_s16le,pcm_s24le,pcm_s32le,aac,opus,vorbis,mp3,flac \
        --enable-encoder=pcm_f32le,pcm_s16le,aac,flac,libmp3lame \
        --enable-filter=anull,aformat,asetrate,aresample,apad,atempo,atrim
    make -j"$jobs" ffmpeg ffprobe
)
mkdir -p bin licenses
cp "$work/ffmpeg-9.1/"{ffmpeg,ffprobe} bin/
cp "$work/ffmpeg-9.1/"{COPYING.LGPLv2.1,LICENSE.md} licenses/
cp "$work/lame-4.1/LICENSE" licenses/LAME-LICENSE.txt
cp "$work/lame-4.1/COPYING" licenses/LAME-COPYING.txt
