#!/bin/sh
set -eu
clang++ -O3 -DPIXEL_SCALE=${2:-2} -std=c++20 -ffp-contract=off -framework CoreGraphics -framework CoreText -framework CoreFoundation "$(dirname "$0")/rattle.cpp" -o "$1"
