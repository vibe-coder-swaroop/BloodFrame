#!/usr/bin/env bash
# Renders a JSON video config (default: video.json) to an MP4 (default: out.mp4).
# Streams raw RGB24 video directly into ffmpeg (zero temp video file) and muxes
# Blood-synthesized/mastered WAV audio when enabled.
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

OUT_DIR="$(dirname "$OUT")"
mkdir -p "$OUT_DIR"
TMP_WAV=""
cleanup() {
    if [[ -n "$TMP_WAV" && -f "$TMP_WAV" ]]; then
        rm -f "$TMP_WAV"
    fi
}
trap cleanup EXIT

blood build -o engine-bin >&2
read -r WIDTH HEIGHT FPS_NUM FPS_DEN TOTAL AUDIO_ENABLED < <(./engine-bin --config "$CFG" --info)

if [[ "$AUDIO_ENABLED" == "1" ]]; then
    TMP_WAV="$(mktemp "${OUT_DIR}/.mix.XXXXXX.wav")"
    ./engine-bin --config "$CFG" --audio "$TMP_WAV" >&2
    ./engine-bin --config "$CFG" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -r "${FPS_NUM}/${FPS_DEN}" -i - \
        -i "$TMP_WAV" \
        -c:v libx264 -pix_fmt yuv420p \
        -c:a aac -b:a 192k \
        -shortest "$OUT"
else
    ./engine-bin --config "$CFG" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -r "${FPS_NUM}/${FPS_DEN}" -i - \
        -c:v libx264 -pix_fmt yuv420p "$OUT"
fi

echo "wrote $OUT (${WIDTH}x${HEIGHT}, ${FPS_NUM}/${FPS_DEN} fps, ${TOTAL} frames, audio=${AUDIO_ENABLED})"
