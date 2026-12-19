#!/bin/sh
set -eu
# Run from project root. Preserve the composer's download locally.
ffmpeg -v error -n -i sources/monkeys-v001.mp3 -map_metadata -1 -af 'aresample=48000,atrim=end_sample=1315920,asetpts=N/SR/TB,volume=2.5dB,afade=t=in:d=0.025,afade=t=out:st=26.67:d=0.745' -c:a aac -b:a 256k sources/score-v001.m4a
