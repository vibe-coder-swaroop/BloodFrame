#!/usr/bin/env bash
# Renders video.json to an MP4 (default: out.mp4) without a temporary frame file.
# This script is intentionally the only place that invokes ffmpeg so the encoder
# can later be swapped out for a native Blood exporter without touching scenes.
set -euo pipefail

OUT="${1:-out.mp4}"

if ! command -v blood >/dev/null 2>&1; then
    echo "error: 'blood' compiler not found on PATH (see https://github.com/anomalyco/blood)" >&2
    exit 1
fi
if ! command -v ffmpeg >/dev/null 2>&1; then
    echo "error: 'ffmpeg' not found on PATH" >&2
    exit 1
fi

mkdir -p "$(dirname "$OUT")"
blood build -o engine-bin >&2
./engine-bin | ffmpeg -y -loglevel error -f rawvideo -pix_fmt rgb24 -s 640x360 -r 30 -i - -pix_fmt yuv420p "$OUT"
echo "wrote $OUT"
