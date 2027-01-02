#!/bin/sh
set -eu
here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
work="$here/../../../../../.cache/aircraft-atlas/materials-23"
mkdir -p "$work"
xcrun --sdk macosx clang++ -std=c++20 -Wall -O3 -fobjc-arc -Wno-c++11-narrowing -framework Foundation -framework Metal -framework MetalFX -framework CoreGraphics -framework CoreText "$here/atlas.mm" -o "$work/atlas"
