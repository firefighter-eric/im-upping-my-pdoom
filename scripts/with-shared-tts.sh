#!/bin/sh
# Run historical voice scripts without changing their recorded source hashes.
# Example from the repository root:
# scripts/with-shared-tts.sh python projects/magic-metro/versions/v001.4/production/voice.py
set -eu
if [ "$#" -eq 0 ]; then
  echo "Usage: $0 COMMAND [ARG ...]" >&2
  exit 2
fi
root=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
model=${QWEN_TTS_MODEL:-"$root/.cache/models/mlx-community/Qwen3-TTS-12Hz-1.7B-CustomVoice-8bit/41d3337e8b7f2843a75841595fc14e4b9a7a4b96"}
export METRO_TTS="${METRO_TTS:-$model}"
export BANANA_TTS="${BANANA_TTS:-$model}"
export ASTRA_TTS="${ASTRA_TTS:-$model}"
export RATTLE_TTS="${RATTLE_TTS:-$model}"
exec "$@"
