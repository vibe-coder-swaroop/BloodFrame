#!/usr/bin/env bash
# Renders a JSON video config (default: video.json) to an MP4 (default: out.mp4).
# This script is intentionally the single external-tool boundary:
#   1. `tools/text_bridge` (Pango + HarfBuzz + Cairo + Fontconfig) pre-renders crisp
#      anti-aliased text sprites for ALL fonts, Hindi/Indic/Arabic/CJK scripts & emoji.
#   2. `engine-bin` renders pure deterministic RGB24 frames to stdout (zero temp video file)
#      and synthesizes/masters stereo WAV audio to -14 LUFS.
#   3. `ffmpeg` encodes/muxes H.264 + AAC into the final MP4.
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
TMP_TEXT_DIR=""
TMP_MANIFEST=""
cleanup() {
    [[ -n "$TMP_WAV" && -f "$TMP_WAV" ]] && rm -f "$TMP_WAV"
    [[ -n "$TMP_MANIFEST" && -f "$TMP_MANIFEST" ]] && rm -f "$TMP_MANIFEST"
    [[ -n "$TMP_TEXT_DIR" && -d "$TMP_TEXT_DIR" ]] && rm -rf "$TMP_TEXT_DIR"
}
trap cleanup EXIT

blood build -o engine-bin >&2
read -r WIDTH HEIGHT FPS_NUM FPS_DEN TOTAL AUDIO_ENABLED < <(./engine-bin --config "$CFG" --info)

TEXT_ARGS=()
if [[ -f tools/text_bridge.c ]] && command -v pkg-config >/dev/null 2>&1 && pkg-config --exists pangocairo fontconfig; then
    if [[ ! -x tools/text_bridge || tools/text_bridge.c -nt tools/text_bridge ]]; then
        cc -O2 tools/text_bridge.c -o tools/text_bridge $(pkg-config --cflags --libs pangocairo fontconfig) -lm >&2
    fi
fi
if [[ -x tools/text_bridge ]]; then
    TMP_TEXT_DIR="$(mktemp -d "${OUT_DIR}/.text.XXXXXX")"
    TMP_MANIFEST="$(mktemp "${OUT_DIR}/.manifest.XXXXXX.txt")"
    ./engine-bin --config "$CFG" --text-manifest "$TMP_MANIFEST" --text-cache "$TMP_TEXT_DIR"
    ./tools/text_bridge "$TMP_MANIFEST" "$TMP_TEXT_DIR" fonts >&2
    TEXT_ARGS=(--text-cache "$TMP_TEXT_DIR")
else
    echo "note: tools/text_bridge unavailable; falling back to built-in 5x7 font" >&2
fi

if [[ "$AUDIO_ENABLED" == "1" ]]; then
    TMP_WAV="$(mktemp "${OUT_DIR}/.mix.XXXXXX.wav")"
    ./engine-bin --config "$CFG" --audio "$TMP_WAV" >&2
    ./engine-bin --config "$CFG" "${TEXT_ARGS[@]}" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -r "${FPS_NUM}/${FPS_DEN}" -i - \
        -i "$TMP_WAV" \
        -c:v libx264 -pix_fmt yuv420p \
        -c:a aac -b:a 192k \
        -shortest "$OUT"
else
    ./engine-bin --config "$CFG" "${TEXT_ARGS[@]}" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -r "${FPS_NUM}/${FPS_DEN}" -i - \
        -c:v libx264 -pix_fmt yuv420p "$OUT"
fi

echo "wrote $OUT (${WIDTH}x${HEIGHT}, ${FPS_NUM}/${FPS_DEN} fps, ${TOTAL} frames, audio=${AUDIO_ENABLED})"
