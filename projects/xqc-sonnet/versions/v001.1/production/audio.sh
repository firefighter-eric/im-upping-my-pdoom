#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
# Remove packets [1365,2305) in pauses, retaining original AAC payloads.
ffmpeg -v error -i sources/clip-v001.m4a -map 0:a -c:a copy -bsf:a "noise=drop='between(n,1365,2304)'" -f adts - |
ffmpeg -n -v error -f aac -i - -c:a copy -bsf:a aac_adtstoasc sources/clip-v002.m4a
