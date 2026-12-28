#!/usr/bin/env bash
# Stage-by-stage wall-clock cost breakdown benchmark for blood-video-engine.
# Measures text manifest generation, Pango/HarfBuzz text_bridge rendering, raw
# RGB24 frame rendering, audio mixing, and isolated ffmpeg encode overhead.
#
# Usage:
#   bash scripts/bench_costs.sh [options...]
#
# Options:
#   --config PATH      Scene JSON config path (default: examples/harbor_morning.json)
#   --frames N         Number of frames to benchmark (default: 30)
#   --start-frame F    First frame index to render (default: 0)
#   --scale F          Optional output scale multiplier forwarded to engine-bin
#   --json             Emit machine-readable JSON report to stdout
#   --help, -h         Show this help message and exit
set -euo pipefail

usage() {
    sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
}

CONFIG="examples/harbor_morning.json"
FRAMES="30"
START_FRAME="0"
SCALE=""
JSON_OUT=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --config)
            [[ $# -ge 2 ]] || { echo "error: --config requires a value" >&2; exit 1; }
            CONFIG="$2"; shift 2 ;;
        --frames)
            [[ $# -ge 2 ]] || { echo "error: --frames requires a value" >&2; exit 1; }
            FRAMES="$2"; shift 2 ;;
        --start-frame)
            [[ $# -ge 2 ]] || { echo "error: --start-frame requires a value" >&2; exit 1; }
            START_FRAME="$2"; shift 2 ;;
        --scale)
            [[ $# -ge 2 ]] || { echo "error: --scale requires a value" >&2; exit 1; }
            SCALE="$2"; shift 2 ;;
        --json)
            JSON_OUT=1; shift ;;
        --help|-h)
            usage; exit 0 ;;
        *)
            echo "error: unknown argument '$1'" >&2
            usage >&2
            exit 1 ;;
    esac
done

if [[ ! -f "$CONFIG" ]]; then
    echo "error: config file not found: '$CONFIG'" >&2
    exit 1
fi
if ! [[ "$FRAMES" =~ ^[0-9]+$ ]] || [[ "$FRAMES" -lt 1 ]]; then
    echo "error: --frames must be a positive integer (got '$FRAMES')" >&2
    exit 1
fi
if ! [[ "$START_FRAME" =~ ^[0-9]+$ ]]; then
    echo "error: --start-frame must be a non-negative integer (got '$START_FRAME')" >&2
    exit 1
fi
if [[ -n "$SCALE" ]] && ! [[ "$SCALE" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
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

for tool in ffmpeg python3 date; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "error: required command '$tool' not found on PATH" >&2
        exit 1
    fi
done

# Validate positive float scale using python3 (rejects 0 or 0.0).
if [[ -n "$SCALE" ]]; then
    python3 - "$SCALE" <<'PY'
import sys
val = float(sys.argv[1])
if val <= 0.0:
    print(f"error: --scale must be > 0 (got '{sys.argv[1]}')", file=sys.stderr)
    sys.exit(1)
PY
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/blood_bench_costs.XXXXXX")"
cleanup() {
    if [[ -n "${TMP_DIR:-}" && -d "$TMP_DIR" ]]; then
        rm -rf "$TMP_DIR"
    fi
}
trap cleanup EXIT

CLI_FLAGS=()
if [[ -n "$SCALE" ]]; then
    CLI_FLAGS+=(--scale "$SCALE")
fi

read -r WIDTH HEIGHT FPS_NUM FPS_DEN TOTAL AUDIO_ENABLED _CFG_CODEC CFG_CRF CFG_GRAIN _CFG_BT709 _CFG_PIXFMT _CFG_POSTER \
    < <("$ENGINE_BIN" --config "$CONFIG" "${CLI_FLAGS[@]}" --info)

if ! [[ "$TOTAL" =~ ^[0-9]+$ ]] || [[ "$TOTAL" -lt 1 ]]; then
    echo "error: invalid frame count '$TOTAL' from engine-bin --info" >&2
    exit 1
fi
if (( START_FRAME >= TOTAL )); then
    echo "error: --start-frame $START_FRAME is out of range (total frames: $TOTAL)" >&2
    exit 1
fi

END_FRAME=$(( START_FRAME + FRAMES ))
if (( END_FRAME > TOTAL )); then
    END_FRAME="$TOTAL"
fi
MEASURED_FRAMES=$(( END_FRAME - START_FRAME ))
CRF="${CFG_CRF:-18}"

if (( WIDTH % 2 != 0 || HEIGHT % 2 != 0 )); then
    echo "error: yuv420p requires even dimensions (got ${WIDTH}x${HEIGHT}; adjust config or --scale)" >&2
    exit 1
fi

# Pre-decode video clip layers if present (outside timed stages).
VIDEO_ARGS=()
VIDEO_LIST="$("$ENGINE_BIN" --config "$CONFIG" "${CLI_FLAGS[@]}" --list-videos || true)"
if [[ -n "$VIDEO_LIST" ]]; then
    VIDEO_CACHE_DIR="${TMP_DIR}/video_cache"
    mkdir -p "$VIDEO_CACHE_DIR"
    while read -r V_IDX V_SRC V_NF; do
        [[ -z "$V_IDX" ]] && continue
        mkdir -p "${VIDEO_CACHE_DIR}/v${V_IDX}"
        ffmpeg -nostdin -y -loglevel error -i "$V_SRC" -frames:v "$V_NF" "${VIDEO_CACHE_DIR}/v${V_IDX}/frame_%05d.png"
    done <<< "$VIDEO_LIST"
    VIDEO_ARGS=(--video-cache "$VIDEO_CACHE_DIR")
fi

now_ns() {
    date +%s%N
}

TEXT_DIR="${TMP_DIR}/text_cache"
TEXT_MANIFEST="${TMP_DIR}/text_manifest.txt"
TEXT_ARGS=()
rm -rf "$TEXT_DIR"
mkdir -p "$TEXT_DIR"

# 1. text_manifest_ms
T0="$(now_ns)"
"$ENGINE_BIN" --config "$CONFIG" "${CLI_FLAGS[@]}" --text-manifest "$TEXT_MANIFEST" --text-cache "$TEXT_DIR" >/dev/null
T1="$(now_ns)"
TEXT_MANIFEST_NS=$(( T1 - T0 ))

# 2. text_bridge_ms
TEXT_BRIDGE_SKIPPED=0
TEXT_BRIDGE_NS=0
if [[ -n "$TEXT_BRIDGE" ]]; then
    TB_ERR="${TMP_DIR}/text_bridge.err"
    T0="$(now_ns)"
    if ! "$TEXT_BRIDGE" "$TEXT_MANIFEST" "$TEXT_DIR" "$FONTS_DIR" >/dev/null 2>"$TB_ERR"; then
        cat "$TB_ERR" >&2
        exit 1
    fi
    T1="$(now_ns)"
    TEXT_BRIDGE_NS=$(( T1 - T0 ))
    TEXT_ARGS=(--text-cache "$TEXT_DIR")
else
    TEXT_BRIDGE_SKIPPED=1
fi

# 3. render_raw_ms
T0="$(now_ns)"
"$ENGINE_BIN" --config "$CONFIG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" "${VIDEO_ARGS[@]}" \
    --range "${START_FRAME}:${END_FRAME}:1" >/dev/null
T1="$(now_ns)"
RENDER_RAW_NS=$(( T1 - T0 ))

# 4. audio_mix_ms
AUDIO_SKIPPED=0
AUDIO_MIX_NS=0
if [[ "$AUDIO_ENABLED" == "1" ]]; then
    TMP_WAV="${TMP_DIR}/mix.wav"
    AUD_ERR="${TMP_DIR}/audio.err"
    T0="$(now_ns)"
    if ! "$ENGINE_BIN" --config "$CONFIG" "${CLI_FLAGS[@]}" --audio "$TMP_WAV" >/dev/null 2>"$AUD_ERR"; then
        cat "$AUD_ERR" >&2
        exit 1
    fi
    T1="$(now_ns)"
    AUDIO_MIX_NS=$(( T1 - T0 ))
else
    AUDIO_SKIPPED=1
fi

# 5. ffmpeg_encode_ms (pipeline wall time minus render_raw_ms, clamped >= 0)
VF="scale=in_range=pc:out_range=tv:out_color_matrix=bt709,format=yuv420p,setparams=range=tv:colorspace=bt709:color_primaries=bt709:color_trc=bt709"
if [[ "$CFG_GRAIN" =~ ^[0-9]+$ ]] && [[ "$CFG_GRAIN" -gt 0 ]]; then
    VF="noise=c0s=${CFG_GRAIN}:allf=t,${VF}"
fi
CARGS=(-color_range tv -colorspace bt709 -color_primaries bt709 -color_trc bt709)
TMP_MP4="${TMP_DIR}/bench.mp4"

T0="$(now_ns)"
"$ENGINE_BIN" --config "$CONFIG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" "${VIDEO_ARGS[@]}" \
    --range "${START_FRAME}:${END_FRAME}:1" | ffmpeg -nostdin -y -loglevel error \
    -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -r "${FPS_NUM}/${FPS_DEN}" -i - \
    -vf "$VF" "${CARGS[@]}" \
    -c:v libx264 -preset fast -crf "$CRF" -pix_fmt yuv420p \
    -movflags +faststart "$TMP_MP4"
T1="$(now_ns)"
PIPE_NS=$(( T1 - T0 ))

python3 - \
    "$JSON_OUT" \
    "$CONFIG" \
    "$WIDTH" \
    "$HEIGHT" \
    "$FPS_NUM" \
    "$FPS_DEN" \
    "${SCALE:-1.0}" \
    "$START_FRAME" \
    "$END_FRAME" \
    "$MEASURED_FRAMES" \
    "$TOTAL" \
    "$AUDIO_ENABLED" \
    "$TEXT_MANIFEST_NS" \
    "$TEXT_BRIDGE_NS" \
    "$TEXT_BRIDGE_SKIPPED" \
    "$RENDER_RAW_NS" \
    "$AUDIO_MIX_NS" \
    "$AUDIO_SKIPPED" \
    "$PIPE_NS" <<'PY'
import json, sys

(
    json_out_raw,
    config,
    width_s,
    height_s,
    fps_num_s,
    fps_den_s,
    scale_s,
    start_s,
    end_s,
    frames_s,
    total_frames_s,
    audio_enabled_s,
    tm_ns_s,
    tb_ns_s,
    tb_skip_s,
    rr_ns_s,
    am_ns_s,
    am_skip_s,
    pipe_ns_s,
) = sys.argv[1:]

json_out = json_out_raw == "1"
width, height = int(width_s), int(height_s)
fps_num, fps_den = int(fps_num_s), int(fps_den_s)
scale = float(scale_s)
start_frame, end_frame = int(start_s), int(end_s)
frames, total_frames = int(frames_s), int(total_frames_s)
audio_enabled = audio_enabled_s == "1"

tm_ms = int(tm_ns_s) / 1_000_000.0
tb_ms = int(tb_ns_s) / 1_000_000.0
tb_skipped = tb_skip_s == "1"
rr_ms = int(rr_ns_s) / 1_000_000.0
am_ms = int(am_ns_s) / 1_000_000.0
am_skipped = am_skip_s == "1"
pipe_ms = int(pipe_ns_s) / 1_000_000.0
enc_ms = max(0.0, pipe_ms - rr_ms)

total_ms = tm_ms + tb_ms + rr_ms + am_ms + enc_ms

def stage_entry(name, ms, skipped=False):
    pct = (ms / total_ms * 100.0) if total_ms > 0.0 else 0.0
    return {
        "name": name,
        "ms": round(ms, 2),
        "ms_per_frame": round(ms / frames, 2),
        "pct": round(pct, 1),
        "skipped": skipped,
    }

stages = [
    stage_entry("text_manifest_ms", tm_ms, False),
    stage_entry("text_bridge_ms", tb_ms, tb_skipped),
    stage_entry("render_raw_ms", rr_ms, False),
    stage_entry("audio_mix_ms", am_ms, am_skipped),
    stage_entry("ffmpeg_encode_ms", enc_ms, False),
]

report = {
    "config": config,
    "resolution": f"{width}x{height}",
    "width": width,
    "height": height,
    "fps_num": fps_num,
    "fps_den": fps_den,
    "scale": scale,
    "start_frame": start_frame,
    "end_frame": end_frame,
    "frames": frames,
    "total_frames": total_frames,
    "audio_enabled": audio_enabled,
    "text_manifest_ms": round(tm_ms, 2),
    "text_bridge_ms": round(tb_ms, 2),
    "render_raw_ms": round(rr_ms, 2),
    "audio_mix_ms": round(am_ms, 2),
    "ffmpeg_encode_ms": round(enc_ms, 2),
    "pipeline_encode_raw_ms": round(pipe_ms, 2),
    "total_ms": round(total_ms, 2),
    "total_ms_per_frame": round(total_ms / frames, 2),
    "stages": stages,
}

if json_out:
    print(json.dumps(report, indent=2))
else:
    print(
        f"bench_costs: {config} ({width}x{height}, {fps_num}/{fps_den} fps, "
        f"scale={scale:g}, frames {start_frame}:{end_frame} [{frames}/{total_frames}])"
    )
    print(f"{'Stage':<18} {'Total (ms)':>11} {'ms/frame':>10} {'Share':>8}  Status")
    print("-" * 58)
    for s in stages:
        status = "skipped" if s["skipped"] else "ok"
        print(f"{s['name']:<18} {s['ms']:>11.2f} {s['ms_per_frame']:>10.2f} {s['pct']:>7.1f}%  {status}")
    print("-" * 58)
    print(f"{'total_ms':<18} {report['total_ms']:>11.2f} {report['total_ms_per_frame']:>10.2f} {100.0 if total_ms > 0 else 0.0:>7.1f}%")
    print(f"(encode pipeline wall={pipe_ms:.2f} ms; ffmpeg_encode_ms=max(0, pipeline-render_raw_ms))")
PY
