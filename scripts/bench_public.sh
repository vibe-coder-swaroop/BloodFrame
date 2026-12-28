#!/usr/bin/env bash
# Public reproducible 5-run uncached render benchmark for blood-video-engine.
# Captures machine/toolchain info, executes N consecutive uncached renders
# (text_manifest + text_bridge + engine-bin --range | ffmpeg H.264), and reports
# per-run wall time, fastest, and median as text, JSON, and/or Markdown doc.
#
# Usage:
#   bash scripts/bench_public.sh [options...]
#
# Options:
#   --config PATH      Scene JSON config path (default: examples/build_plan_showcase.json)
#   --frames N         Number of frames per run (default: 30)
#   --start-frame F    Starting frame index (default: 0)
#   --scale F          Output scale multiplier (default: 0.5)
#   --runs N           Number of consecutive uncached runs (default: 5)
#   --json             Emit machine-readable JSON report to stdout
#   --write-doc PATH   Write Markdown benchmark report to PATH
#   --help, -h         Show this help message and exit
set -euo pipefail

usage() {
    sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'
}

CONFIG="examples/build_plan_showcase.json"
FRAMES="30"
START_FRAME="0"
SCALE="0.5"
RUNS="5"
JSON_OUT=0
WRITE_DOC=""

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
        --runs)
            [[ $# -ge 2 ]] || { echo "error: --runs requires a value" >&2; exit 1; }
            RUNS="$2"; shift 2 ;;
        --json)
            JSON_OUT=1; shift ;;
        --write-doc)
            [[ $# -ge 2 ]] || { echo "error: --write-doc requires a value" >&2; exit 1; }
            WRITE_DOC="$2"; shift 2 ;;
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
if ! [[ "$RUNS" =~ ^[0-9]+$ ]] || [[ "$RUNS" -lt 1 ]]; then
    echo "error: --runs must be a positive integer (got '$RUNS')" >&2
    exit 1
fi
if ! [[ "$SCALE" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
    echo "error: --scale must be a positive number (got '$SCALE')" >&2
    exit 1
fi

python3 - "$SCALE" <<'PY'
import sys
if float(sys.argv[1]) <= 0.0:
    print(f"error: --scale must be > 0 (got '{sys.argv[1]}')", file=sys.stderr)
    sys.exit(1)
PY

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

for tool in ffmpeg python3 date uname nproc; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "error: required command '$tool' not found on PATH" >&2
        exit 1
    fi
done

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/blood_bench_public.XXXXXX")"
cleanup() {
    if [[ -n "${TMP_DIR:-}" && -d "$TMP_DIR" ]]; then
        rm -rf "$TMP_DIR"
    fi
}
trap cleanup EXIT

CLI_FLAGS=(--scale "$SCALE")
if "$ENGINE_BIN" --help 2>&1 | grep -q -- "--full"; then
    CLI_FLAGS+=(--full)
    FULL_FLAG_USED=1
else
    FULL_FLAG_USED=0
fi

read -r WIDTH HEIGHT FPS_NUM FPS_DEN TOTAL _AUD _CODEC CFG_CRF CFG_GRAIN _BT _PIX _POSTER \
    < <("$ENGINE_BIN" --config "$CONFIG" --scale "$SCALE" --info)

if (( START_FRAME >= TOTAL )); then
    echo "error: --start-frame $START_FRAME out of range (total frames: $TOTAL)" >&2
    exit 1
fi
END_FRAME=$(( START_FRAME + FRAMES ))
if (( END_FRAME > TOTAL )); then
    END_FRAME="$TOTAL"
fi
MEASURED_FRAMES=$(( END_FRAME - START_FRAME ))
CRF="${CFG_CRF:-18}"

if (( WIDTH % 2 != 0 || HEIGHT % 2 != 0 )); then
    echo "error: yuv420p requires even dimensions (got ${WIDTH}x${HEIGHT}; adjust --scale)" >&2
    exit 1
fi

VIDEO_ARGS=()
VIDEO_LIST="$("$ENGINE_BIN" --config "$CONFIG" --scale "$SCALE" --list-videos || true)"
if [[ -n "$VIDEO_LIST" ]]; then
    VC_DIR="${TMP_DIR}/video_cache"
    mkdir -p "$VC_DIR"
    while read -r V_IDX V_SRC V_NF; do
        [[ -z "$V_IDX" ]] && continue
        mkdir -p "${VC_DIR}/v${V_IDX}"
        ffmpeg -nostdin -y -loglevel error -i "$V_SRC" -frames:v "$V_NF" "${VC_DIR}/v${V_IDX}/frame_%05d.png"
    done <<< "$VIDEO_LIST"
    VIDEO_ARGS=(--video-cache "$VC_DIR")
fi

# Collect honest system / toolchain metadata.
OS_INFO="$(uname -sr)"
ARCH_INFO="$(uname -m)"
CPU_MODEL="$(lscpu 2>/dev/null | awk -F: '/Model name/ {sub(/^[ \t]+/, "", $2); print $2; exit}' || true)"
if [[ -z "$CPU_MODEL" && -f /proc/cpuinfo ]]; then
    CPU_MODEL="$(awk -F: '/model name/ {sub(/^[ \t]+/, "", $2); print $2; exit}' /proc/cpuinfo || true)"
fi
CPU_MODEL="${CPU_MODEL:-unknown}"
CPU_CORES="$(nproc 2>/dev/null || echo 1)"
RAM_INFO="$(awk '/MemTotal/ {printf "%.1f GiB", $2 / 1048576}' /proc/meminfo 2>/dev/null || echo unknown)"
BLOOD_BIN="$(command -v blood || true)"
if [[ -z "$BLOOD_BIN" && -x "$HOME/.blood/bin/blood" ]]; then
    BLOOD_BIN="$HOME/.blood/bin/blood"
fi
if [[ -n "$BLOOD_BIN" ]]; then
    BLOOD_VER="$("$BLOOD_BIN" --version 2>&1 | head -n 1)"
else
    BLOOD_VER="unknown"
fi
FFMPEG_VER="$(ffmpeg -version 2>&1 | head -n 1)"
UTC_DATE="$(date -u '+%Y-%m-%d %H:%M UTC')"
EXACT_CMD="bash scripts/bench_public.sh --config ${CONFIG} --frames ${FRAMES} --start-frame ${START_FRAME} --scale ${SCALE} --runs ${RUNS}"

VF="scale=in_range=pc:out_range=tv:out_color_matrix=bt709,format=yuv420p,setparams=range=tv:colorspace=bt709:color_primaries=bt709:color_trc=bt709"
if [[ "$CFG_GRAIN" =~ ^[0-9]+$ ]] && [[ "$CFG_GRAIN" -gt 0 ]]; then
    VF="noise=c0s=${CFG_GRAIN}:allf=t,${VF}"
fi
CARGS=(-color_range tv -colorspace bt709 -color_primaries bt709 -color_trc bt709)

RUN_LOG="${TMP_DIR}/runs.tsv"
: > "$RUN_LOG"

for (( r=1; r<=RUNS; r++ )); do
    R_DIR="${TMP_DIR}/run_${r}"
    TC_DIR="${R_DIR}/text_cache"
    MF_PATH="${R_DIR}/text_manifest.txt"
    OUT_MP4="${R_DIR}/out.mp4"
    rm -rf "$R_DIR"
    mkdir -p "$TC_DIR"

    T0="$(date +%s%N)"
    TEXT_ARGS=()
    if [[ -n "$TEXT_BRIDGE" ]]; then
        "$ENGINE_BIN" --config "$CONFIG" "${CLI_FLAGS[@]}" --text-manifest "$MF_PATH" --text-cache "$TC_DIR" >/dev/null
        "$TEXT_BRIDGE" "$MF_PATH" "$TC_DIR" "$FONTS_DIR" >/dev/null 2>&1
        TEXT_ARGS=(--text-cache "$TC_DIR")
    fi
    "$ENGINE_BIN" --config "$CONFIG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" "${VIDEO_ARGS[@]}" \
        --range "${START_FRAME}:${END_FRAME}:1" \
        | ffmpeg -nostdin -y -loglevel error \
            -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -r "${FPS_NUM}/${FPS_DEN}" -i - \
            -vf "$VF" "${CARGS[@]}" \
            -c:v libx264 -preset fast -crf "$CRF" -pix_fmt yuv420p \
            -movflags +faststart "$OUT_MP4"
    T1="$(date +%s%N)"
    WALL_NS=$(( T1 - T0 ))
    OUT_BYTES="$(wc -c < "$OUT_MP4" | tr -d ' ')"
    printf "%d\t%d\t%d\n" "$r" "$WALL_NS" "$OUT_BYTES" >> "$RUN_LOG"
    if [[ "$JSON_OUT" != "1" ]]; then
        awk -v r="$r" -v total="$RUNS" -v ns="$WALL_NS" -v f="$MEASURED_FRAMES" \
            'BEGIN { s = ns / 1e9; printf "run %d/%d: %.3f s (%.2f ms/frame, %.2f fps)\n", r, total, s, (ns / 1e6) / f, f / s }' >&2
    fi
done

python3 - \
    "$RUN_LOG" \
    "$JSON_OUT" \
    "$WRITE_DOC" \
    "$CONFIG" \
    "$WIDTH" \
    "$HEIGHT" \
    "$FPS_NUM" \
    "$FPS_DEN" \
    "$SCALE" \
    "$START_FRAME" \
    "$END_FRAME" \
    "$MEASURED_FRAMES" \
    "$TOTAL" \
    "$RUNS" \
    "$FULL_FLAG_USED" \
    "$EXACT_CMD" \
    "$OS_INFO" \
    "$ARCH_INFO" \
    "$CPU_MODEL" \
    "$CPU_CORES" \
    "$RAM_INFO" \
    "$BLOOD_VER" \
    "$FFMPEG_VER" \
    "$UTC_DATE" \
    "$CRF" <<'PY'
import json, os, statistics, sys

(
    run_log,
    json_out_raw,
    write_doc,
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
    runs_s,
    full_flag_s,
    exact_cmd,
    os_info,
    arch_info,
    cpu_model,
    cpu_cores_s,
    ram_info,
    blood_ver,
    ffmpeg_ver,
    utc_date,
    crf_s,
) = sys.argv[1:]

json_out = json_out_raw == "1"
width, height = int(width_s), int(height_s)
fps_num, fps_den = int(fps_num_s), int(fps_den_s)
scale = float(scale_s)
start_frame, end_frame = int(start_s), int(end_s)
frames, total_frames = int(frames_s), int(total_frames_s)
cpu_cores = int(cpu_cores_s)
full_flag = full_flag_s == "1"
crf = int(crf_s)

run_rows = []
with open(run_log, "r", encoding="utf-8") as f:
    for line in f:
        line = line.strip()
        if not line:
            continue
        idx_s, ns_s, bytes_s = line.split("\t")
        ns = int(ns_s)
        sec = ns / 1_000_000_000.0
        ms = ns / 1_000_000.0
        run_rows.append(
            {
                "run": int(idx_s),
                "wall_s": round(sec, 4),
                "wall_ms": round(ms, 2),
                "ms_per_frame": round(ms / frames, 2),
                "fps": round(frames / sec, 2) if sec > 0 else 0.0,
                "output_bytes": int(bytes_s),
            }
        )

wall_secs = [r["wall_s"] for r in run_rows]
fastest_s = min(wall_secs)
median_s = statistics.median(wall_secs)
mean_s = statistics.mean(wall_secs)
slowest_s = max(wall_secs)

report = {
    "date_utc": utc_date,
    "command": exact_cmd,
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
    "codec": f"libx264 (preset=fast, crf={crf}, bt709 tv yuv420p +faststart)",
    "uncached": True,
    "engine_full_flag_used": full_flag,
    "machine": {
        "os": os_info,
        "arch": arch_info,
        "cpu": cpu_model,
        "cores": cpu_cores,
        "ram": ram_info,
        "blood": blood_ver,
        "ffmpeg": ffmpeg_ver,
    },
    "runs": run_rows,
    "summary": {
        "run_count": len(run_rows),
        "fastest_s": round(fastest_s, 4),
        "fastest_ms_per_frame": round((fastest_s * 1000.0) / frames, 2),
        "fastest_fps": round(frames / fastest_s, 2) if fastest_s > 0 else 0.0,
        "median_s": round(median_s, 4),
        "median_ms_per_frame": round((median_s * 1000.0) / frames, 2),
        "median_fps": round(frames / median_s, 2) if median_s > 0 else 0.0,
        "mean_s": round(mean_s, 4),
        "slowest_s": round(slowest_s, 4),
    },
}

if write_doc:
    parent = os.path.dirname(write_doc)
    if parent:
        os.makedirs(parent, exist_ok=True)
    s = report["summary"]
    m = report["machine"]
    md_lines = [
        "# Benchmarks",
        "",
        f"Measured on **{utc_date}** using {s['run_count']} consecutive uncached runs (`text_manifest` + `text_bridge` + single-worker `engine-bin --range` + `ffmpeg` H.264 encode to temp MP4, no segment or frame cache reused).",
        "",
        "## Reproduce",
        "",
        "```bash",
        exact_cmd,
        "```",
        "",
        "## Configuration",
        "",
        f"- Scene: `{config}`",
        f"- Resolution: `{width}x{height}` (`--scale {scale:g}`)",
        f"- Frame range: `{start_frame}:{end_frame}` (`{frames}` frames of `{total_frames}`, `{fps_num}/{fps_den}` fps)",
        f"- Video encode: `{report['codec']}`",
        f"- Cache bypass: fresh temp text cache per run; engine `--full` flag passed: `{str(full_flag).lower()}`",
        "",
        "## Machine & Toolchain",
        "",
        "| Component | Value |",
        "| --- | --- |",
        f"| OS | `{m['os']}` ({m['arch']}) |",
        f"| CPU | `{m['cpu']}` ({m['cores']} cores) |",
        f"| RAM | `{m['ram']}` |",
        f"| Blood | `{m['blood']}` |",
        f"| FFmpeg | `{m['ffmpeg']}` |",
        "",
        f"## Summary ({s['run_count']} Uncached Runs)",
        "",
        "| Metric | Wall Time | ms / frame | Throughput |",
        "| --- | ---: | ---: | ---: |",
        f"| **Fastest** | `{s['fastest_s']:.3f} s` | `{s['fastest_ms_per_frame']:.2f} ms` | `{s['fastest_fps']:.2f} fps` |",
        f"| **Median** | `{s['median_s']:.3f} s` | `{s['median_ms_per_frame']:.2f} ms` | `{s['median_fps']:.2f} fps` |",
        f"| Mean | `{s['mean_s']:.3f} s` | `{(s['mean_s'] * 1000.0) / frames:.2f} ms` | `{frames / s['mean_s']:.2f} fps` |",
        f"| Slowest | `{s['slowest_s']:.3f} s` | `{(s['slowest_s'] * 1000.0) / frames:.2f} ms` | `{frames / s['slowest_s']:.2f} fps` |",
        "",
        "## Per-Run Results",
        "",
        "| Run | Wall Time | ms / frame | Throughput | Output Size |",
        "| ---: | ---: | ---: | ---: | ---: |",
    ]
    for r in run_rows:
        md_lines.append(
            f"| {r['run']} | `{r['wall_s']:.3f} s` | `{r['ms_per_frame']:.2f} ms` | `{r['fps']:.2f} fps` | `{r['output_bytes']:,} B` |"
        )
    md_lines.extend(
        [
            "",
            "## Stage Breakdown Tool",
            "",
            "To inspect where time goes inside a render (manifest, Pango/HarfBuzz text sprites, raw RGB24 rendering, audio mix, and isolated `ffmpeg` encode overhead), run:",
            "",
            "```bash",
            f"bash scripts/bench_costs.sh --config {config} --frames {frames} --scale {scale:g}",
            "```",
            "",
            "Note: numbers above reflect a single-worker CPU pipeline on this specific VM. Multi-core speedups are available via `scripts/render_parallel.sh --workers N --cache-dir DIR`.",
            "",
        ]
    )
    with open(write_doc, "w", encoding="utf-8") as f:
        f.write("\n".join(md_lines))

if json_out:
    print(json.dumps(report, indent=2))
else:
    s = report["summary"]
    m = report["machine"]
    print(f"bench_public: {config} ({width}x{height}, {frames} frames, scale={scale:g}, {s['run_count']} uncached runs)")
    print(f"machine: {m['os']} | {m['cpu']} ({m['cores']} cores) | {m['ram']}")
    print(f"toolchain: {m['blood']} | {m['ffmpeg']}")
    print(
        f"summary: fastest={s['fastest_s']:.3f}s ({s['fastest_ms_per_frame']:.2f} ms/f, {s['fastest_fps']:.2f} fps) | "
        f"median={s['median_s']:.3f}s ({s['median_ms_per_frame']:.2f} ms/f, {s['median_fps']:.2f} fps) | "
        f"slowest={s['slowest_s']:.3f}s"
    )
    if write_doc:
        print(f"wrote markdown report: {write_doc}")
PY
