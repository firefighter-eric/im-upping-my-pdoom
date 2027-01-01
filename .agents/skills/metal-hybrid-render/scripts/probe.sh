#!/bin/sh
set -eu
dir=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/hybrid-skill.XXXXXX")
trap 'rm -f "$work/probe"; rmdir "$work"' EXIT
xcrun --sdk macosx clang++ -std=c++20 -fobjc-arc -O2 -framework Foundation -framework Metal -framework MetalFX "$dir/probe.mm" -o "$work/probe"
"$work/probe" "$dir"
