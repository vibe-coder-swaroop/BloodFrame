#!/usr/bin/env bash
# SSIM reference-picture regression suite for blood-video-engine.
# Renders 4 representative frames (blueprint, neon, bar_charts, harbor_morning) at
# --scale 0.25 (320x180 / 480x270), stores compact lossless 16:9 240x135 PNGs
# (< 60 KB each even with procedural grain/scanlines), and compares via ffmpeg ssim.
#
# Usage:
#   bash scripts/test_pictures.sh [options...]
#
# Options:
#   --update             Regenerate reference PNGs in --pictures-dir
#   --min-ssim FLOAT     Minimum allowed SSIM score (default: 0.985)
#   --pictures-dir DIR   Reference PNG directory (default: tests/pictures)
#   --help, -h           Show this help message and exit
set -euo pipefail

usage() {
    sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'
}

MODE="verify"
MIN_SSIM="0.985"
PICTURES_DIR="tests/pictures"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --update)
            MODE="update"; shift ;;
        --min-ssim)
            [[ $# -ge 2 ]] || { echo "error: --min-ssim requires a value" >&2; exit 1; }
            MIN_SSIM="$2"; shift 2 ;;
        --pictures-dir)
            [[ $# -ge 2 ]] || { echo "error: --pictures-dir requires a value" >&2; exit 1; }
            PICTURES_DIR="$2"; shift 2 ;;
        --help|-h)
            usage; exit 0 ;;
        *)
            echo "error: unknown argument '$1'" >&2
            usage >&2
            exit 1 ;;
    esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

if [[ -x "./engine-bin" ]]; then
    ENGINE_BIN="./engine-bin"
elif [[ -x "${REPO_ROOT}/engine-bin" ]]; then
    ENGINE_BIN="${REPO_ROOT}/engine-bin"
else
    echo "error: engine-bin not found (looked in ./engine-bin and ${REPO_ROOT}/engine-bin)" >&2
    exit 1
fi

if [[ -x "./tools/text_bridge" ]]; then
    TEXT_BRIDGE="./tools/text_bridge"
elif [[ -x "${REPO_ROOT}/tools/text_bridge" ]]; then
    TEXT_BRIDGE="${REPO_ROOT}/tools/text_bridge"
else
    TEXT_BRIDGE=""
fi

if [[ -d "./fonts" ]]; then
    FONTS_DIR="./fonts"
elif [[ -d "${REPO_ROOT}/fonts" ]]; then
    FONTS_DIR="${REPO_ROOT}/fonts"
else
    FONTS_DIR="fonts"
fi

for tool in ffmpeg ffprobe python3; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "error: required command '$tool' not found on PATH" >&2
        exit 1
    fi
done

python3 - "$MIN_SSIM" <<'PY'
import sys
try:
    v = float(sys.argv[1])
except ValueError:
    print(f"error: invalid --min-ssim '{sys.argv[1]}'", file=sys.stderr)
    sys.exit(1)
if not (0.0 <= v <= 1.0):
    print(f"error: --min-ssim must be between 0.0 and 1.0 (got {v})", file=sys.stderr)
    sys.exit(1)
PY

# name|config|frame|scale|target_w|target_h
SCENES=(
    "blueprint|styles/blueprint/demo.json|120|0.25|240|135"
    "neon|styles/neon/demo.json|120|0.25|240|135"
    "bar_charts|styles/bar_charts/demo.json|120|0.25|240|135"
    "harbor_morning|examples/harbor_morning.json|1380|0.25|240|135"
)

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/blood_pictures.XXXXXX")"
cleanup() {
    if [[ -n "${TMP_DIR:-}" && -d "$TMP_DIR" ]]; then
        rm -rf "$TMP_DIR"
    fi
}
trap cleanup EXIT

if [[ "$MODE" == "update" ]]; then
    mkdir -p "$PICTURES_DIR"
fi

MAX_REF_BYTES=61440
FAIL=0

printf "%-16s %6s %9s %8s %10s %8s  %s\n" "SCENE" "FRAME" "SIZE" "BYTES" "SSIM" "MIN" "STATUS"
echo "------------------------------------------------------------------------"

for entry in "${SCENES[@]}"; do
    IFS='|' read -r NAME CFG FRAME SCALE TW TH <<< "$entry"
    if [[ ! -f "$CFG" ]]; then
        echo "error: scene config not found: '$CFG'" >&2
        exit 1
    fi

    read -r W H _FPS_N _FPS_D TOTAL _AUD _CODEC _CRF _GRAIN _BT _PIX _POSTER \
        < <("$ENGINE_BIN" --config "$CFG" --scale "$SCALE" --info)

    if (( FRAME >= TOTAL )); then
        echo "error: frame $FRAME out of range for $CFG (total=$TOTAL)" >&2
        exit 1
    fi

    VIDEO_ARGS=()
    VIDEO_LIST="$("$ENGINE_BIN" --config "$CFG" --scale "$SCALE" --list-videos || true)"
    if [[ -n "$VIDEO_LIST" ]]; then
        VC_DIR="${TMP_DIR}/vc_${NAME}"
        mkdir -p "$VC_DIR"
        while read -r V_IDX V_SRC V_NF; do
            [[ -z "$V_IDX" ]] && continue
            mkdir -p "${VC_DIR}/v${V_IDX}"
            ffmpeg -nostdin -y -loglevel error -i "$V_SRC" -frames:v "$V_NF" "${VC_DIR}/v${V_IDX}/frame_%05d.png"
        done <<< "$VIDEO_LIST"
        VIDEO_ARGS=(--video-cache "$VC_DIR")
    fi

    TEXT_ARGS=()
    if [[ -n "$TEXT_BRIDGE" ]]; then
        TC_DIR="${TMP_DIR}/tc_${NAME}"
        MF_PATH="${TMP_DIR}/mf_${NAME}.txt"
        rm -rf "$TC_DIR"
        mkdir -p "$TC_DIR"
        "$ENGINE_BIN" --config "$CFG" --scale "$SCALE" --text-manifest "$MF_PATH" --text-cache "$TC_DIR" >/dev/null
        "$TEXT_BRIDGE" "$MF_PATH" "$TC_DIR" "$FONTS_DIR" >/dev/null 2>&1
        TEXT_ARGS=(--text-cache "$TC_DIR")
    fi

    CUR_PNG="${TMP_DIR}/${NAME}.png"
    VF_ARGS=()
    if [[ "$W" != "$TW" || "$H" != "$TH" ]]; then
        VF_ARGS=(-vf "scale=${TW}:${TH}:flags=area")
    fi

    "$ENGINE_BIN" --config "$CFG" --scale "$SCALE" "${TEXT_ARGS[@]}" "${VIDEO_ARGS[@]}" --frame "$FRAME" \
        | ffmpeg -nostdin -y -loglevel error \
            -f rawvideo -pix_fmt rgb24 -s "${W}x${H}" -i - \
            "${VF_ARGS[@]}" -frames:v 1 -pred mixed -compression_level 9 "$CUR_PNG"

    CUR_BYTES="$(wc -c < "$CUR_PNG" | tr -d ' ')"
    REF_PNG="${PICTURES_DIR}/${NAME}.png"

    if [[ "$MODE" == "update" ]]; then
        mv -f "$CUR_PNG" "$REF_PNG"
        STATUS="UPDATED"
        if (( CUR_BYTES >= MAX_REF_BYTES )); then
            STATUS="FAIL(>=60KB)"
            FAIL=1
        fi
        printf "%-16s %6d %9s %8d %10s %8s  %s\n" "$NAME" "$FRAME" "${TW}x${TH}" "$CUR_BYTES" "n/a" "$MIN_SSIM" "$STATUS"
        continue
    fi

    if [[ ! -f "$REF_PNG" ]]; then
        printf "%-16s %6d %9s %8d %10s %8s  %s\n" "$NAME" "$FRAME" "${TW}x${TH}" "$CUR_BYTES" "missing" "$MIN_SSIM" "FAIL(no ref)"
        FAIL=1
        continue
    fi

    REF_DIMS="$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=s=x:p=0 "$REF_PNG")"
    CUR_DIMS="$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=s=x:p=0 "$CUR_PNG")"
    if [[ "$REF_DIMS" != "$CUR_DIMS" ]]; then
        printf "%-16s %6d %9s %8d %10s %8s  %s\n" "$NAME" "$FRAME" "$CUR_DIMS" "$CUR_BYTES" "mismatch" "$MIN_SSIM" "FAIL(ref=$REF_DIMS)"
        FAIL=1
        continue
    fi

    SSIM_OUT="$(ffmpeg -nostdin -hide_banner -i "$CUR_PNG" -i "$REF_PNG" -lavfi ssim -f null - 2>&1)"
    CHECK_LINE="$(python3 - "$SSIM_OUT" "$MIN_SSIM" <<'PY'
import re, sys
log, min_s = sys.argv[1], float(sys.argv[2])
m = re.search(r"All:([0-9]+(?:\.[0-9]+)?)", log)
if not m:
    print("parse_err FAIL")
    sys.exit(0)
val = float(m.group(1))
status = "PASS" if val >= min_s else "FAIL"
print(f"{val:.6f} {status}")
PY
)"
    read -r SSIM_VAL STATUS <<< "$CHECK_LINE"
    if [[ "$STATUS" != "PASS" ]]; then
        FAIL=1
    fi
    printf "%-16s %6d %9s %8d %10s %8s  %s\n" "$NAME" "$FRAME" "$CUR_DIMS" "$CUR_BYTES" "$SSIM_VAL" "$MIN_SSIM" "$STATUS"
done

echo "------------------------------------------------------------------------"
if [[ "$FAIL" -ne 0 ]]; then
    echo "FAIL: picture regression check failed (mode=$MODE)" >&2
    exit 1
fi
if [[ "$MODE" == "update" ]]; then
    echo "OK: updated ${#SCENES[@]} reference PNG(s) in ${PICTURES_DIR}/"
else
    echo "OK: all ${#SCENES[@]} reference pictures passed SSIM >= ${MIN_SSIM}"
fi
