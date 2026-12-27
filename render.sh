#!/usr/bin/env bash
# Renders a JSON video config (default: video.json) to an MP4 (default: out.mp4)
# without any temporary frame file. Dimensions and rational frame rate are read
# straight from the engine's `--info` mode.
# This script is intentionally the only place that invokes ffmpeg.
set -euo pipefail

OUT="${1:-out.mp4}"
CFG="${2:-video.json}"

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
read -r WIDTH HEIGHT FPS_NUM FPS_DEN TOTAL < <(./engine-bin --config "$CFG" --info)
./engine-bin --config "$CFG" | ffmpeg -y -loglevel error \
    -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -r "${FPS_NUM}/${FPS_DEN}" \
    -i - -pix_fmt yuv420p "$OUT"
echo "wrote $OUT (${WIDTH}x${HEIGHT}, ${FPS_NUM}/${FPS_DEN} fps, ${TOTAL} frames)"
