#!/usr/bin/env bash
# Parallel multi-core renderer with SHA256-keyed chunk disk cache.
# Mirrors render.sh's proven H.264/BT.709/TV-range yuv420p + loudnorm AAC +faststart pipeline.
#
# Usage:
#   bash scripts/render_parallel.sh --config PATH --out PATH [options...]
#
# Options:
#   --config PATH         Scene JSON config path (required)
#   --out PATH            Output MP4 path (required unless --batch-json is set)
#   --workers N           Number of parallel render workers (default: nproc)
#   --cache-dir DIR       Optional SHA256-keyed chunk cache directory for reusing segments
#   --frame-cache DIR     Optional per-frame cache dir forwarded to engine-bin (ignored with --full)
#   --full                Bypass segment cache and --frame-cache; force clean full render
#   --resolution SPEC     Output resolution override forwarded to engine-bin (WxH|720p|1080p|4k)
#   --fps N               Output FPS override forwarded to engine-bin
#   --batch-json FILE     JSON array of flat row objects for batch rendering
#   --out-pattern PATTERN Output path template for --batch-json (e.g. out/{name}.mp4)
#   --crf N               H.264 CRF quality factor 0..51 (default: 18)
#   --preset P            libx264 speed preset (default: fast)
#   --scale F             Output scale multiplier forwarded to engine-bin
#   --muted               Omit audio track even if enabled in config
#   --help, -h            Show this help message and exit
set -euo pipefail

usage() {
    sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'
}

CONFIG=""
OUT=""
WORKERS="$(nproc 2>/dev/null || echo 1)"
CACHE_DIR=""
FRAME_CACHE_DIR=""
FULL=0
RESOLUTION=""
FPS_OVERRIDE=""
BATCH_JSON=""
OUT_PATTERN=""
CRF="18"
PRESET="fast"
SCALE=""
MUTED=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --config)
            [[ $# -ge 2 ]] || { echo "error: --config requires a value" >&2; exit 1; }
            CONFIG="$2"; shift 2 ;;
        --out)
            [[ $# -ge 2 ]] || { echo "error: --out requires a value" >&2; exit 1; }
            OUT="$2"; shift 2 ;;
        --workers)
            [[ $# -ge 2 ]] || { echo "error: --workers requires a value" >&2; exit 1; }
            WORKERS="$2"; shift 2 ;;
        --cache-dir)
            [[ $# -ge 2 ]] || { echo "error: --cache-dir requires a value" >&2; exit 1; }
            CACHE_DIR="$2"; shift 2 ;;
        --frame-cache)
            [[ $# -ge 2 ]] || { echo "error: --frame-cache requires a value" >&2; exit 1; }
            FRAME_CACHE_DIR="$2"; shift 2 ;;
        --full)
            FULL=1; shift ;;
        --resolution)
            [[ $# -ge 2 ]] || { echo "error: --resolution requires a value" >&2; exit 1; }
            RESOLUTION="$2"; shift 2 ;;
        --fps)
            [[ $# -ge 2 ]] || { echo "error: --fps requires a value" >&2; exit 1; }
            FPS_OVERRIDE="$2"; shift 2 ;;
        --batch-json)
            [[ $# -ge 2 ]] || { echo "error: --batch-json requires a value" >&2; exit 1; }
            BATCH_JSON="$2"; shift 2 ;;
        --out-pattern)
            [[ $# -ge 2 ]] || { echo "error: --out-pattern requires a value" >&2; exit 1; }
            OUT_PATTERN="$2"; shift 2 ;;
        --crf)
            [[ $# -ge 2 ]] || { echo "error: --crf requires a value" >&2; exit 1; }
            CRF="$2"; shift 2 ;;
        --preset)
            [[ $# -ge 2 ]] || { echo "error: --preset requires a value" >&2; exit 1; }
            PRESET="$2"; shift 2 ;;
        --scale)
            [[ $# -ge 2 ]] || { echo "error: --scale requires a value" >&2; exit 1; }
            SCALE="$2"; shift 2 ;;
        --muted)
            MUTED=1; shift ;;
        --help|-h)
            usage; exit 0 ;;
        *)
            echo "error: unknown argument '$1'" >&2
            usage >&2
            exit 1 ;;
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
if [[ -n "$BATCH_JSON" || -n "$OUT_PATTERN" ]]; then
    if [[ -z "$BATCH_JSON" || -z "$OUT_PATTERN" ]]; then
        echo "error: --batch-json and --out-pattern must be provided together" >&2
        exit 1
    fi
    if [[ ! -f "$BATCH_JSON" ]]; then
        echo "error: batch JSON file not found: '$BATCH_JSON'" >&2
        exit 1
    fi
elif [[ -z "$OUT" ]]; then
    echo "error: --out PATH is required" >&2
    exit 1
fi
if ! [[ "$WORKERS" =~ ^[0-9]+$ ]] || [[ "$WORKERS" -lt 1 ]]; then
    echo "error: --workers must be a positive integer (got '$WORKERS')" >&2
    exit 1
fi
if ! [[ "$CRF" =~ ^[0-9]+$ ]] || [[ "$CRF" -lt 0 || "$CRF" -gt 51 ]]; then
    echo "error: --crf must be an integer between 0 and 51 (got '$CRF')" >&2
    exit 1
fi
if [[ -n "$SCALE" ]] && ! [[ "$SCALE" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
    echo "error: --scale must be a positive number (got '$SCALE')" >&2
    exit 1
fi
if [[ -n "$RESOLUTION" ]] && ! [[ "$RESOLUTION" =~ ^(720p|1080p|4k|[0-9]+x[0-9]+)$ ]]; then
    echo "error: --resolution must be WxH, 720p, 1080p, or 4k (got '$RESOLUTION')" >&2
    exit 1
fi
if [[ -n "$FPS_OVERRIDE" ]] && ( ! [[ "$FPS_OVERRIDE" =~ ^[0-9]+$ ]] || [[ "$FPS_OVERRIDE" -lt 1 ]] ); then
    echo "error: --fps must be a positive integer (got '$FPS_OVERRIDE')" >&2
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

if [[ -d "./styles" ]]; then
    STYLES_DIR="./styles"
elif [[ -d "${REPO_ROOT}/styles" ]]; then
    STYLES_DIR="${REPO_ROOT}/styles"
else
    STYLES_DIR=""
fi

for tool in ffmpeg ffprobe sha256sum python3; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "error: required command '$tool' not found on PATH" >&2
        exit 1
    fi
done

# Batch JSON mode: expand {key} output paths safely (reject traversal) and render each row.
if [[ -n "$BATCH_JSON" ]]; then
    BATCH_TMP="$(mktemp -d "${TMPDIR:-/tmp}/render_parallel_batch.XXXXXX")"
    cleanup_batch() {
        if [[ -n "${BATCH_TMP:-}" && -d "$BATCH_TMP" ]]; then
            rm -rf "$BATCH_TMP"
        fi
    }
    trap cleanup_batch EXIT

    PLAN_TSV="${BATCH_TMP}/plan.tsv"
    python3 - "$CONFIG" "$BATCH_JSON" "$OUT_PATTERN" "$BATCH_TMP" "$PLAN_TSV" <<'PY'
import json, os, re, sys

cfg_path, batch_path, pattern, tmp_dir, plan_path = sys.argv[1:6]
with open(cfg_path, "r", encoding="utf-8") as f:
    base_cfg = json.load(f)
if not isinstance(base_cfg, dict):
    sys.exit("error: base config must be a JSON object")

with open(batch_path, "r", encoding="utf-8") as f:
    rows = json.load(f)
if not isinstance(rows, list) or len(rows) == 0:
    sys.exit("error: --batch-json must be a non-empty JSON array of objects")

placeholder_re = re.compile(r"\{([A-Za-z0-9_]+)\}")
keys_needed = placeholder_re.findall(pattern)
if not keys_needed:
    sys.exit("error: --out-pattern must contain at least one {key} placeholder")

# Static prefix directory used to enforce resolved output path containment.
first_ph = pattern.find("{")
static_prefix = pattern[:first_ph]
if "/" in static_prefix:
    base_dir = os.path.realpath(static_prefix.rsplit("/", 1)[0] or "/")
else:
    base_dir = os.path.realpath(".")

def validate_token_value(k, val):
    if val == "" or "\x00" in val or any(ord(ch) < 32 for ch in val):
        sys.exit(f"error: unsafe value for '{{{k}}}' in --batch-json")
    if "/" in val or "\\" in val or val in (".", "..") or ".." in val:
        sys.exit(f"error: path traversal rejected for '{{{k}}}'='{val}'")

def subst_obj(obj, row_map):
    if isinstance(obj, str):
        for rk, rv in row_map.items():
            obj = obj.replace("{{" + rk + "}}", rv)
        return obj
    if isinstance(obj, list):
        return [subst_obj(x, row_map) for x in obj]
    if isinstance(obj, dict):
        return {k: subst_obj(v, row_map) for k, v in obj.items()}
    return obj

seen_outs = set()
lines = []
for idx, row in enumerate(rows):
    if not isinstance(row, dict):
        sys.exit(f"error: --batch-json row {idx} must be a JSON object")
    row_map = {}
    for k, v in row.items():
        if isinstance(v, (dict, list)) or v is None:
            sys.exit(f"error: --batch-json row {idx} field '{k}' must be a scalar")
        row_map[str(k)] = "true" if v is True else ("false" if v is False else str(v))

    for k in keys_needed:
        if k not in row_map:
            sys.exit(f"error: --batch-json row {idx} missing key '{k}' required by --out-pattern")
        validate_token_value(k, row_map[k])

    out_rel = placeholder_re.sub(lambda m: row_map[m.group(1)], pattern)
    if "\x00" in out_rel or "\\" in out_rel or ".." in out_rel.replace("\\", "/").split("/"):
        sys.exit(f"error: resolved output path rejected (traversal): '{out_rel}'")
    out_abs = os.path.realpath(out_rel)
    if os.path.commonpath([base_dir, out_abs]) != base_dir or out_abs == base_dir:
        sys.exit(f"error: resolved output path escapes output directory: '{out_rel}'")
    if out_abs in seen_outs:
        sys.exit(f"error: duplicate resolved output path in --batch-json: '{out_rel}'")
    seen_outs.add(out_abs)

    row_cfg = subst_obj(base_cfg, row_map)
    if isinstance(row_cfg.get("props"), list):
        existing = {p.get("key"): p for p in row_cfg["props"] if isinstance(p, dict) and "key" in p}
        for rk, rv in row_map.items():
            if rk in existing:
                existing[rk]["value"] = rv
            else:
                row_cfg["props"].append({"key": rk, "value": rv})
    row_cfg_path = os.path.join(tmp_dir, f"row_{idx:04d}.json")
    with open(row_cfg_path, "w", encoding="utf-8") as rf:
        json.dump(row_cfg, rf, indent=2)
    lines.append(f"{row_cfg_path}\t{out_rel}")

with open(plan_path, "w", encoding="utf-8") as pf:
    pf.write("\n".join(lines) + "\n")
PY

    EXTRA_ARGS=(--workers "$WORKERS" --crf "$CRF" --preset "$PRESET")
    [[ -n "$CACHE_DIR" ]] && EXTRA_ARGS+=(--cache-dir "$CACHE_DIR")
    [[ -n "$FRAME_CACHE_DIR" ]] && EXTRA_ARGS+=(--frame-cache "$FRAME_CACHE_DIR")
    [[ "$FULL" == "1" ]] && EXTRA_ARGS+=(--full)
    [[ -n "$RESOLUTION" ]] && EXTRA_ARGS+=(--resolution "$RESOLUTION")
    [[ -n "$FPS_OVERRIDE" ]] && EXTRA_ARGS+=(--fps "$FPS_OVERRIDE")
    [[ -n "$SCALE" ]] && EXTRA_ARGS+=(--scale "$SCALE")
    [[ "$MUTED" == "1" ]] && EXTRA_ARGS+=(--muted)

    BATCH_COUNT=0
    while IFS=$'\t' read -r ROW_CFG ROW_OUT; do
        [[ -z "$ROW_CFG" ]] && continue
        bash "$0" --config "$ROW_CFG" --out "$ROW_OUT" "${EXTRA_ARGS[@]}" </dev/null
        BATCH_COUNT=$(( BATCH_COUNT + 1 ))
    done < "$PLAN_TSV"
    echo "batch complete: rendered ${BATCH_COUNT} video(s)"
    exit 0
fi

OUT_DIR="$(dirname "$OUT")"
mkdir -p "$OUT_DIR"

RUN_TMP="$(mktemp -d "${OUT_DIR}/.render_parallel.XXXXXX")"
cleanup() {
    if [[ -n "${RUN_TMP:-}" && -d "$RUN_TMP" ]]; then
        rm -rf "$RUN_TMP"
    fi
}
trap cleanup EXIT

# Collect forwarded engine-bin flags (feature-gated cleanly against engine-bin --help).
ENG_HELP="$("$ENGINE_BIN" --help 2>&1 || true)"
CLI_FLAGS=()
if [[ -n "$SCALE" ]]; then
    CLI_FLAGS+=(--scale "$SCALE")
fi
if [[ "$MUTED" == "1" ]]; then
    CLI_FLAGS+=(--muted)
fi
if [[ -n "$RESOLUTION" ]]; then
    if ! grep -q -- '--resolution' <<< "$ENG_HELP"; then
        echo "error: engine-bin does not support --resolution yet" >&2
        exit 1
    fi
    CLI_FLAGS+=(--resolution "$RESOLUTION")
fi
if [[ -n "$FPS_OVERRIDE" ]]; then
    if ! grep -q -- '--fps' <<< "$ENG_HELP"; then
        echo "error: engine-bin does not support --fps yet" >&2
        exit 1
    fi
    CLI_FLAGS+=(--fps "$FPS_OVERRIDE")
fi
if [[ "$FULL" == "1" ]]; then
    if grep -q -- '--full' <<< "$ENG_HELP"; then
        CLI_FLAGS+=(--full)
    fi
elif [[ -n "$FRAME_CACHE_DIR" ]]; then
    if ! grep -q -- '--frame-cache' <<< "$ENG_HELP"; then
        echo "error: engine-bin does not support --frame-cache yet" >&2
        exit 1
    fi
    mkdir -p "$FRAME_CACHE_DIR"
    CLI_FLAGS+=(--frame-cache "$FRAME_CACHE_DIR")
fi

read -r WIDTH HEIGHT FPS_NUM FPS_DEN TOTAL AUDIO_ENABLED _CFG_CODEC _CFG_CRF CFG_GRAIN _CFG_BT709 _CFG_PIXFMT _CFG_POSTER \
    < <("$ENGINE_BIN" --config "$CONFIG" "${CLI_FLAGS[@]}" --info)

if [[ "$MUTED" == "1" ]]; then
    AUDIO_ENABLED=0
fi

if ! [[ "$TOTAL" =~ ^[0-9]+$ ]] || [[ "$TOTAL" -lt 1 ]]; then
    echo "error: invalid frame count '$TOTAL' from engine-bin --info" >&2
    exit 1
fi
if (( WIDTH % 2 != 0 || HEIGHT % 2 != 0 )); then
    echo "error: yuv420p requires even dimensions (got ${WIDTH}x${HEIGHT}; adjust config or --scale)" >&2
    exit 1
fi

# Pre-decode video clip layers into temp PNG frames (zero FFI in Blood).
VIDEO_ARGS=()
VIDEO_LIST="$("$ENGINE_BIN" --config "$CONFIG" "${CLI_FLAGS[@]}" --list-videos || true)"
VIDEO_CACHE_DIR=""
if [[ -n "$VIDEO_LIST" ]]; then
    VIDEO_CACHE_DIR="${RUN_TMP}/video_cache"
    mkdir -p "$VIDEO_CACHE_DIR"
    while read -r V_IDX V_SRC V_NF; do
        [[ -z "$V_IDX" ]] && continue
        mkdir -p "${VIDEO_CACHE_DIR}/v${V_IDX}"
        ffmpeg -nostdin -y -loglevel error -i "$V_SRC" -frames:v "$V_NF" "${VIDEO_CACHE_DIR}/v${V_IDX}/frame_%05d.png"
    done <<< "$VIDEO_LIST"
    VIDEO_ARGS=(--video-cache "$VIDEO_CACHE_DIR")
fi

# Always regenerate text cache cleanly so stale layer-index sprites can never happen.
TEXT_DIR="${RUN_TMP}/text_cache"
TEXT_MANIFEST="${RUN_TMP}/text_manifest.txt"
TEXT_ARGS=()
rm -rf "$TEXT_DIR"
mkdir -p "$TEXT_DIR"
if [[ -n "$TEXT_BRIDGE" ]]; then
    "$ENGINE_BIN" --config "$CONFIG" "${CLI_FLAGS[@]}" --text-manifest "$TEXT_MANIFEST" --text-cache "$TEXT_DIR"
    "$TEXT_BRIDGE" "$TEXT_MANIFEST" "$TEXT_DIR" "$FONTS_DIR" >&2
    TEXT_ARGS=(--text-cache "$TEXT_DIR")
fi

# Compute deterministic content fingerprint shared by every chunk.
CFG_SHA="$(sha256sum "$CONFIG" | awk '{print $1}')"
ENG_SHA="$(sha256sum "$ENGINE_BIN" | awk '{print $1}')"
MANIFEST_SHA="none"
if [[ -f "$TEXT_MANIFEST" ]]; then
    MANIFEST_SHA="$(python3 - "$TEXT_MANIFEST" "$TEXT_DIR" <<'PY'
import hashlib, sys
mf_path, text_dir = sys.argv[1], sys.argv[2]
with open(mf_path, "r", encoding="utf-8", errors="replace") as f:
    raw = f.read()
if text_dir:
    raw = raw.replace(text_dir, "<TEXT_CACHE>")
print(hashlib.sha256(raw.encode("utf-8")).hexdigest())
PY
)"
fi
BRIDGE_SHA="none"
if [[ -n "$TEXT_BRIDGE" ]]; then
    BRIDGE_SHA="$(sha256sum "$TEXT_BRIDGE" | awk '{print $1}')"
fi
SPRITES_SHA="$(python3 - "$TEXT_DIR" <<'PY'
import hashlib, os, sys
root = sys.argv[1]
h = hashlib.sha256()
if os.path.isdir(root):
    for name in sorted(os.listdir(root)):
        path = os.path.join(root, name)
        if os.path.isfile(path):
            h.update(name.encode("utf-8"))
            h.update(b"\0")
            with open(path, "rb") as f:
                for chunk in iter(lambda: f.read(65536), b""):
                    h.update(chunk)
            h.update(b"\0")
print(h.hexdigest())
PY
)"
EXTRA_INPUT_SHA="$(python3 - "$CONFIG" "$STYLES_DIR" "$VIDEO_LIST" <<'PY'
import hashlib, json, os, sys

cfg_path, styles_dir, video_list = sys.argv[1], sys.argv[2], sys.argv[3]
h = hashlib.sha256()

def hash_file(tag, path):
    if not path or not os.path.isfile(path):
        return
    h.update(f"{tag}:{path}\0".encode("utf-8"))
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    h.update(b"\0")

try:
    with open(cfg_path, "r", encoding="utf-8") as f:
        data = json.load(f)
except Exception:
    data = {}

style_slug = data.get("style", "")
effective_styles_dir = data.get("style_dir") if isinstance(data.get("style_dir"), str) and data.get("style_dir") else styles_dir
if isinstance(style_slug, str) and style_slug and effective_styles_dir:
    hash_file("style", os.path.join(effective_styles_dir, style_slug, "style.json"))
    if styles_dir and effective_styles_dir != styles_dir:
        hash_file("style", os.path.join(styles_dir, style_slug, "style.json"))

# Hash referenced local files (images, SVGs, LUTs, captions, style files, videos) if present.
cfg_dir = os.path.dirname(os.path.abspath(cfg_path))
candidates = set()
for k in ("lut", "lut_path", "captions_path", "srt", "srt_path", "vtt", "style_file"):
    val = data.get(k)
    if isinstance(val, str) and val:
        candidates.add(val)
for layer in data.get("layers", []) if isinstance(data.get("layers"), list) else []:
    if isinstance(layer, dict):
        for k in ("src", "path", "lut", "lottie"):
            val = layer.get(k)
            if isinstance(val, str) and val:
                candidates.add(val)
for line in video_list.splitlines():
    parts = line.split()
    if len(parts) >= 2:
        candidates.add(parts[1])

for rel in sorted(candidates):
    if os.path.isfile(rel):
        hash_file("asset", rel)
    else:
        alt = os.path.join(cfg_dir, rel)
        if os.path.isfile(alt):
            hash_file("asset", alt)

print(h.hexdigest())
PY
)"

BASE_KEY="v1|w=${WIDTH}|h=${HEIGHT}|fps=${FPS_NUM}/${FPS_DEN}|res=${RESOLUTION}|fps_ovr=${FPS_OVERRIDE}|crf=${CRF}|preset=${PRESET}|grain=${CFG_GRAIN}|pixfmt=yuv420p|bt709=tv|scale=${SCALE}|cfg=${CFG_SHA}|eng=${ENG_SHA}|mf=${MANIFEST_SHA}|br=${BRIDGE_SHA}|sp=${SPRITES_SHA}|ex=${EXTRA_INPUT_SHA}"

VF="scale=in_range=pc:out_range=tv:out_color_matrix=bt709,format=yuv420p,setparams=range=tv:colorspace=bt709:color_primaries=bt709:color_trc=bt709"
if [[ "$CFG_GRAIN" =~ ^[0-9]+$ ]] && [[ "$CFG_GRAIN" -gt 0 ]]; then
    VF="noise=c0s=${CFG_GRAIN}:allf=t,${VF}"
fi
CARGS=(-color_range tv -colorspace bt709 -color_primaries bt709 -color_trc bt709)

EFFECTIVE_WORKERS="$WORKERS"
if [[ "$EFFECTIVE_WORKERS" -gt "$TOTAL" ]]; then
    EFFECTIVE_WORKERS="$TOTAL"
fi

USE_CACHE=0
CHUNK_STORE="${RUN_TMP}/chunks"
if [[ -n "$CACHE_DIR" && "$FULL" != "1" ]]; then
    USE_CACHE=1
    CHUNK_STORE="${CACHE_DIR}/chunks"
fi
mkdir -p "$CHUNK_STORE"

BASE_FRAMES=$(( TOTAL / EFFECTIVE_WORKERS ))
REM_FRAMES=$(( TOTAL % EFFECTIVE_WORKERS ))
CURSOR=0

SEG_PATHS=()
STATUS_DIR="${RUN_TMP}/status"
mkdir -p "$STATUS_DIR"
PIDS=()

render_chunk() {
    set -euo pipefail
    local idx="$1"
    local start="$2"
    local end="$3"
    local seg_path="$4"
    local chunk_key="$5"
    local status_file="$6"

    if [[ "$USE_CACHE" == "1" && -s "$seg_path" ]]; then
        if ffprobe -v error -select_streams v:0 -show_entries stream=nb_frames -of default=nokey=1:noprint_wrappers=1 "$seg_path" >/dev/null 2>&1; then
            echo "hit" > "$status_file"
            echo "chunk ${idx} [${start}:${end}): cache hit (${chunk_key:0:12})" >&2
            return 0
        fi
    fi

    local seg_tmp="${seg_path}.tmp.$$.${idx}.mp4"
    rm -f "$seg_tmp"

    if ! "$ENGINE_BIN" --config "$CONFIG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" "${VIDEO_ARGS[@]}" \
        --range "${start}:${end}:1" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -r "${FPS_NUM}/${FPS_DEN}" -i - \
        -vf "$VF" "${CARGS[@]}" \
        -c:v libx264 -preset "$PRESET" -crf "$CRF" -pix_fmt yuv420p \
        -video_track_timescale 90000 \
        -movflags +faststart "$seg_tmp"; then
        rm -f "$seg_tmp"
        echo "error: chunk ${idx} [${start}:${end}) render failed" >&2
        return 1
    fi

    if [[ ! -s "$seg_tmp" ]]; then
        rm -f "$seg_tmp"
        echo "error: chunk ${idx} [${start}:${end}) produced empty output" >&2
        return 1
    fi
    mv -f "$seg_tmp" "$seg_path"
    echo "miss" > "$status_file"
    echo "chunk ${idx} [${start}:${end}): rendered (${chunk_key:0:12})" >&2
}

for (( i=0; i<EFFECTIVE_WORKERS; i++ )); do
    CHUNK_LEN="$BASE_FRAMES"
    if (( i < REM_FRAMES )); then
        CHUNK_LEN=$(( CHUNK_LEN + 1 ))
    fi
    START="$CURSOR"
    END=$(( CURSOR + CHUNK_LEN ))
    CURSOR="$END"

    CHUNK_KEY="$(printf '%s|range=%d:%d:1' "$BASE_KEY" "$START" "$END" | sha256sum | awk '{print $1}')"
    if [[ "$USE_CACHE" == "1" ]]; then
        SEG_PATH="${CHUNK_STORE}/${CHUNK_KEY}.mp4"
    else
        SEG_PATH="${CHUNK_STORE}/seg_$(printf '%04d' "$i")_${CHUNK_KEY:0:12}.mp4"
    fi
    SEG_PATHS+=("$SEG_PATH")
    STATUS_FILE="${STATUS_DIR}/${i}.status"

    render_chunk "$i" "$START" "$END" "$SEG_PATH" "$CHUNK_KEY" "$STATUS_FILE" &
    PIDS+=("$!")
done

FAILED=0
for pid in "${PIDS[@]}"; do
    if ! wait "$pid"; then
        FAILED=1
    fi
done
if [[ "$FAILED" -ne 0 ]]; then
    echo "error: one or more parallel render workers failed" >&2
    exit 1
fi

HITS=0
MISSES=0
for (( i=0; i<EFFECTIVE_WORKERS; i++ )); do
    ST="$(cat "${STATUS_DIR}/${i}.status" 2>/dev/null || echo "miss")"
    if [[ "$ST" == "hit" ]]; then
        HITS=$(( HITS + 1 ))
    else
        MISSES=$(( MISSES + 1 ))
    fi
done

CONCAT_LIST="${RUN_TMP}/concat.txt"
python3 - "$CONCAT_LIST" "${SEG_PATHS[@]}" <<'PY'
import os, sys
out = sys.argv[1]
with open(out, "w", encoding="utf-8") as f:
    for p in sys.argv[2:]:
        abs_p = os.path.abspath(p).replace("'", r"'\''")
        f.write(f"file '{abs_p}'\n")
PY

if [[ "$AUDIO_ENABLED" == "1" ]]; then
    TMP_WAV="${RUN_TMP}/mix.wav"
    "$ENGINE_BIN" --config "$CONFIG" "${CLI_FLAGS[@]}" --audio "$TMP_WAV" >&2
    ffmpeg -y -loglevel error \
        -f concat -safe 0 -i "$CONCAT_LIST" \
        -i "$TMP_WAV" \
        -map 0:v:0 -map 1:a:0 \
        -c:v copy \
        -af "loudnorm=I=-14.0:TP=-1.5:LRA=11" \
        -c:a aac -b:a 192k \
        -shortest -movflags +faststart "$OUT"
else
    ffmpeg -y -loglevel error \
        -f concat -safe 0 -i "$CONCAT_LIST" \
        -c:v copy -an -movflags +faststart "$OUT"
fi

# Verify final output container and streams via ffprobe.
PROBE_JSON="$(ffprobe -v error -print_format json -show_format -show_streams "$OUT")"
python3 - "$PROBE_JSON" "$WIDTH" "$HEIGHT" "$TOTAL" "$AUDIO_ENABLED" "$OUT" <<'PY'
import json, sys

data = json.loads(sys.argv[1])
exp_w = int(sys.argv[2])
exp_h = int(sys.argv[3])
exp_frames = int(sys.argv[4])
exp_audio = sys.argv[5] == "1"
out_path = sys.argv[6]

streams = data.get("streams", [])
v_streams = [s for s in streams if s.get("codec_type") == "video"]
a_streams = [s for s in streams if s.get("codec_type") == "audio"]
if not v_streams:
    print(f"error: ffprobe found no video stream in {out_path}", file=sys.stderr)
    sys.exit(1)

vs = v_streams[0]
codec = vs.get("codec_name")
pix_fmt = vs.get("pix_fmt")
w = int(vs.get("width", 0))
h = int(vs.get("height", 0))
nb_frames_raw = vs.get("nb_frames")
nb_frames = int(nb_frames_raw) if nb_frames_raw and str(nb_frames_raw).isdigit() else None

if codec != "h264" or pix_fmt != "yuv420p" or w != exp_w or h != exp_h:
    print(
        f"error: unexpected video stream properties in {out_path}: "
        f"codec={codec} pix_fmt={pix_fmt} size={w}x{h} (expected h264 yuv420p {exp_w}x{exp_h})",
        file=sys.stderr,
    )
    sys.exit(1)
if nb_frames is not None and nb_frames != exp_frames:
    # With -shortest + audio, allow slight trimming only if audio is shorter; otherwise fail.
    if not exp_audio or nb_frames > exp_frames:
        print(
            f"error: unexpected frame count in {out_path}: got {nb_frames}, expected {exp_frames}",
            file=sys.stderr,
        )
        sys.exit(1)
if exp_audio and not a_streams:
    print(f"error: expected audio stream in {out_path} but none found", file=sys.stderr)
    sys.exit(1)
if not exp_audio and a_streams:
    print(f"error: unexpected audio stream in muted output {out_path}", file=sys.stderr)
    sys.exit(1)
if exp_audio and a_streams[0].get("codec_name") != "aac":
    print(
        f"error: expected AAC audio in {out_path}, got {a_streams[0].get('codec_name')}",
        file=sys.stderr,
    )
    sys.exit(1)

color_range = vs.get("color_range", "")
color_space = vs.get("color_space", "")
if color_range != "tv" or color_space != "bt709":
    print(
        f"error: unexpected color tagging in {out_path}: range={color_range} space={color_space} (expected tv/bt709)",
        file=sys.stderr,
    )
    sys.exit(1)
PY

echo "wrote $OUT (${WIDTH}x${HEIGHT}, ${FPS_NUM}/${FPS_DEN} fps, ${TOTAL} frames, workers=${EFFECTIVE_WORKERS}, hits=${HITS}, misses=${MISSES}, crf=${CRF}, preset=${PRESET}, audio=${AUDIO_ENABLED})"
