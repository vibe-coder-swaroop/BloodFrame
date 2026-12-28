#!/usr/bin/env bash
# Generates a labeled contact-sheet PNG from `./engine-bin --review-frames`.
# Cleans up all temporary files via trap.
#
# Usage:
#   bash scripts/snapshot.sh --config PATH [options...]
#
# Options:
#   --config PATH   Scene JSON config path (required)
#   --out PATH      Output contact sheet PNG path (default: ./out/snapshot.png)
#   --scale F       Scale multiplier forwarded to engine-bin (default: 0.5)
#   --cols N        Maximum columns in the contact sheet grid (default: 3)
#   --json          Print machine-readable JSON metadata to stdout
#   -h, --help      Show this help message and exit
set -euo pipefail

usage() {
    sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
}

CONFIG=""
OUT_PATH="./out/snapshot.png"
SCALE="0.5"
COLS="3"
JSON_OUT=0

require_value() {
    local flag="$1"
    local remaining="$2"
    if [[ "$remaining" -lt 2 ]]; then
        echo "error: missing value for $flag" >&2
        exit 1
    fi
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        --config)
            require_value "$1" "$#"
            CONFIG="$2"
            shift 2
            ;;
        --config=*)
            CONFIG="${1#*=}"
            shift
            ;;
        --out)
            require_value "$1" "$#"
            OUT_PATH="$2"
            shift 2
            ;;
        --out=*)
            OUT_PATH="${1#*=}"
            shift
            ;;
        --scale)
            require_value "$1" "$#"
            SCALE="$2"
            shift 2
            ;;
        --scale=*)
            SCALE="${1#*=}"
            shift
            ;;
        --cols)
            require_value "$1" "$#"
            COLS="$2"
            shift 2
            ;;
        --cols=*)
            COLS="${1#*=}"
            shift
            ;;
        --json)
            JSON_OUT=1
            shift
            ;;
        *)
            echo "error: unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

if [[ -z "$CONFIG" ]]; then
    echo "error: --config PATH is required" >&2
    exit 1
fi
if [[ ! -f "$CONFIG" ]]; then
    echo "error: config file not found: '$CONFIG'" >&2
    exit 1
fi
if [[ -z "$OUT_PATH" ]]; then
    echo "error: --out PATH must not be empty" >&2
    exit 1
fi
if ! [[ "$COLS" =~ ^[0-9]+$ ]] || [[ "$COLS" -lt 1 ]]; then
    echo "error: --cols must be a positive integer (got '$COLS')" >&2
    exit 1
fi
if ! python3 - "$SCALE" <<'PY'
import math, sys
try:
    v = float(sys.argv[1])
except ValueError:
    sys.exit(1)
sys.exit(0 if math.isfinite(v) and v > 0.0 else 1)
PY
then
    echo "error: --scale must be a positive number (got '$SCALE')" >&2
    exit 1
fi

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

for tool in ffmpeg python3; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "error: required tool not found in PATH: $tool" >&2
        exit 1
    fi
done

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

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/blood-snapshot.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

REVIEW_JSON="${TMP_DIR}/review.json"
"$ENGINE_BIN" --config "$CONFIG" --scale "$SCALE" --review-frames > "$REVIEW_JSON"

if [[ ! -s "$REVIEW_JSON" ]]; then
    echo "error: --review-frames produced empty output" >&2
    exit 1
fi

# Always build a fresh text cache to prevent stale layer-index sprites.
TEXT_ARGS=()
if [[ -n "$TEXT_BRIDGE" ]]; then
    TEXT_CACHE="${TMP_DIR}/text_cache"
    TEXT_MANIFEST="${TMP_DIR}/text_manifest.txt"
    rm -rf "$TEXT_CACHE"
    mkdir -p "$TEXT_CACHE"
    "$ENGINE_BIN" --config "$CONFIG" --scale "$SCALE" \
        --text-manifest "$TEXT_MANIFEST" --text-cache "$TEXT_CACHE" >&2
    if [[ -s "$TEXT_MANIFEST" ]]; then
        "$TEXT_BRIDGE" "$TEXT_MANIFEST" "$TEXT_CACHE" "$FONTS_DIR" >/dev/null 2>&1 || true
    fi
    TEXT_ARGS=(--text-cache "$TEXT_CACHE")
fi

# Detect optional drawtext + font file once for clean tile labels (avoid grep -q SIGPIPE under pipefail).
DRAWTEXT_FONT=""
FF_FILTERS="$(ffmpeg -hide_banner -filters 2>/dev/null || true)"
if [[ "$FF_FILTERS" == *" drawtext "* ]]; then
    if command -v fc-match >/dev/null 2>&1; then
        CANDIDATE_FONT="$(fc-match -f '%{file}\n' "DejaVu Sans" 2>/dev/null || true)"
        if [[ -n "$CANDIDATE_FONT" && -f "$CANDIDATE_FONT" ]]; then
            DRAWTEXT_FONT="$CANDIDATE_FONT"
        fi
    fi
    if [[ -z "$DRAWTEXT_FONT" ]]; then
        for fp in \
            /usr/share/fonts/truetype/dejavu/DejaVuSans.ttf \
            /usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf; do
            if [[ -f "$fp" ]]; then
                DRAWTEXT_FONT="$fp"
                break
            fi
        done
    fi
fi

# Parse review metadata and render each selected frame tile.
META_OUT="${TMP_DIR}/meta.json"
python3 - "$REVIEW_JSON" "$TMP_DIR" "$ENGINE_BIN" "$CONFIG" "$SCALE" "$COLS" "$OUT_PATH" "$DRAWTEXT_FONT" "$META_OUT" "${TEXT_ARGS[@]}" <<'PY'
import json
import math
import os
import struct
import subprocess
import sys

(
    review_path,
    tmp_dir,
    engine_bin,
    config_path,
    scale_str,
    cols_str,
    out_path,
    font_path,
    meta_out,
    *text_args,
) = sys.argv[1:]

cols_req = int(cols_str)
with open(review_path, "r", encoding="utf-8") as fh:
    review = json.load(fh)

frames = review.get("frames", [])
if not isinstance(frames, list) or not frames:
    print("error: --review-frames returned no frames", file=sys.stderr)
    sys.exit(1)

expected_w = int(review.get("width", 0))
expected_h = int(review.get("height", 0))
if expected_w <= 0 or expected_h <= 0:
    print("error: invalid frame dimensions in --review-frames output", file=sys.stderr)
    sys.exit(1)

def infer_dims_from_raw(raw_len: int, base_w: int, base_h: int) -> tuple[int, int]:
    pixels = raw_len // 3
    if raw_len == 0 or raw_len % 3 != 0 or pixels <= 0:
        raise ValueError(f"unexpected raw RGB24 byte length: {raw_len}")
    if base_w * base_h == pixels:
        return base_w, base_h
    ratio = math.sqrt(pixels / float(base_w * base_h))
    est_w = max(1, int(round(base_w * ratio)))
    for dw in range(-4, 5):
        cand_w = est_w + dw
        if cand_w > 0 and pixels % cand_w == 0:
            return cand_w, pixels // cand_w
    raise ValueError(f"cannot infer dimensions for {pixels} pixels from {base_w}x{base_h}")

def read_png_dims(path: str) -> tuple[int, int]:
    with open(path, "rb") as fh:
        hdr = fh.read(24)
    if len(hdr) < 24 or hdr[:8] != b"\x89PNG\r\n\x1a\n" or hdr[12:16] != b"IHDR":
        raise ValueError(f"not a valid PNG: {path}")
    w, h = struct.unpack(">II", hdr[16:24])
    return w, h

def escape_ff_path(p: str) -> str:
    return p.replace("\\", "\\\\").replace(":", "\\:").replace("'", "\\'")

tile_w = 0
tile_h = 0
labeled_count = 0

for idx, entry in enumerate(frames):
    frame_no = int(entry["frame"])
    time_s = str(entry.get("time_s", "0.000"))
    reason = str(entry.get("reason", ""))
    raw_path = os.path.join(tmp_dir, f"frame_{idx:04d}.rgb")
    tile_path = os.path.join(tmp_dir, f"tile_{idx:04d}.png")

    cmd = [
        engine_bin,
        "--config",
        config_path,
        "--scale",
        scale_str,
        *text_args,
        "--frame",
        str(frame_no),
    ]
    with open(raw_path, "wb") as raw_fh:
        res = subprocess.run(cmd, stdout=raw_fh, stderr=subprocess.PIPE)
    if res.returncode != 0:
        sys.stderr.buffer.write(res.stderr)
        print(f"error: failed rendering frame {frame_no}", file=sys.stderr)
        sys.exit(res.returncode or 1)

    raw_size = os.path.getsize(raw_path)
    if tile_w == 0:
        tile_w, tile_h = infer_dims_from_raw(raw_size, expected_w, expected_h)
    elif raw_size != tile_w * tile_h * 3:
        print(
            f"error: frame {frame_no} size {raw_size} != expected {tile_w * tile_h * 3}",
            file=sys.stderr,
        )
        sys.exit(1)

    # Try labeled PNG via drawtext + textfile; fall back cleanly to plain frame.
    wrote_tile = False
    if font_path:
        label_file = os.path.join(tmp_dir, f"label_{idx:04d}.txt")
        label = f"#{frame_no}  {time_s}s  {reason}"[:48]
        with open(label_file, "w", encoding="utf-8") as lf:
            lf.write(label)
        font_size = max(11, min(18, tile_h // 14))
        vf = (
            f"drawtext=fontfile='{escape_ff_path(font_path)}'"
            f":textfile='{escape_ff_path(label_file)}'"
            f":expansion=none"
            f":x=8:y=h-th-6:fontsize={font_size}:fontcolor=white"
            f":box=1:boxcolor=black@0.65:boxborderw=4"
        )
        ff_cmd = [
            "ffmpeg",
            "-nostdin",
            "-y",
            "-loglevel",
            "error",
            "-f",
            "rawvideo",
            "-pix_fmt",
            "rgb24",
            "-s",
            f"{tile_w}x{tile_h}",
            "-i",
            raw_path,
            "-vf",
            vf,
            "-frames:v",
            "1",
            "-update",
            "1",
            tile_path,
        ]
        if subprocess.run(ff_cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0 and os.path.isfile(tile_path):
            wrote_tile = True
            labeled_count += 1

    if not wrote_tile:
        ff_plain = [
            "ffmpeg",
            "-nostdin",
            "-y",
            "-loglevel",
            "error",
            "-f",
            "rawvideo",
            "-pix_fmt",
            "rgb24",
            "-s",
            f"{tile_w}x{tile_h}",
            "-i",
            raw_path,
            "-frames:v",
            "1",
            "-update",
            "1",
            tile_path,
        ]
        subprocess.run(ff_plain, check=True)
    os.remove(raw_path)

count = len(frames)
eff_cols = min(cols_req, count)
rows = (count + eff_cols - 1) // eff_cols

out_parent = os.path.dirname(out_path)
if out_parent:
    os.makedirs(out_parent, exist_ok=True)

tile_cmd = [
    "ffmpeg",
    "-nostdin",
    "-y",
    "-loglevel",
    "error",
    "-framerate",
    "1",
    "-i",
    os.path.join(tmp_dir, "tile_%04d.png"),
    "-vf",
    f"tile={eff_cols}x{rows}:padding=6:margin=8:color=0x11131a",
    "-frames:v",
    "1",
    out_path,
]
subprocess.run(tile_cmd, check=True)
sheet_w, sheet_h = read_png_dims(out_path)

meta = {
    "ok": True,
    "config": config_path,
    "out": out_path,
    "sheet_width": sheet_w,
    "sheet_height": sheet_h,
    "tile_width": tile_w,
    "tile_height": tile_h,
    "cols": eff_cols,
    "rows": rows,
    "labeled": labeled_count == count,
    "total_frames": int(review.get("total_frames", 0)),
    "count": count,
    "frames": frames,
}
with open(meta_out, "w", encoding="utf-8") as mf:
    json.dump(meta, mf, indent=2)
    mf.write("\n")
PY

if [[ "$JSON_OUT" -eq 1 ]]; then
    cat "$META_OUT"
else
    python3 - "$META_OUT" <<'PY'
import json, sys
m = json.load(open(sys.argv[1], encoding="utf-8"))
nums = ", ".join(f"{f['frame']}@{f['time_s']}s" for f in m["frames"])
print(
    f"wrote {m['out']} ({m['sheet_width']}x{m['sheet_height']}, "
    f"{m['count']} tiles in {m['cols']}x{m['rows']}, "
    f"tile={m['tile_width']}x{m['tile_height']}, labeled={str(m['labeled']).lower()})"
)
print(f"frames: {nums}")
PY
fi
