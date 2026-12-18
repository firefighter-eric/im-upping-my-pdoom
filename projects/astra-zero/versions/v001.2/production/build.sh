#!/bin/sh
set -eu
clang++ -O3 -std=c++20 -ffp-contract=off -framework CoreGraphics -framework CoreText -framework CoreFoundation "$(dirname "$0")/zero.cpp" -o "$1"
