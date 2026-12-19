#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
test ! -e outputs/Tingting-preview.wav
say -v 'Tingting (中文（中国大陆）)' -r 178 -o outputs/Tingting-preview.aiff '当我用 Skydive 疯狂点击 Nano Banana，会发生什么？'
ffmpeg -v error -n -i outputs/Tingting-preview.aiff -c:a pcm_s16le outputs/Tingting-preview.wav
