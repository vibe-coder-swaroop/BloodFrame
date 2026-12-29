#!/usr/bin/env bash
# Frame-to-frame smoothness analyzer for blood-video-engine.
# Uses ffmpeg (scale=320:180, tblend=all_mode=difference, signalstats, metadata=print)
# to detect frozen/duplicate frame runs, sudden jumps/pops, and strobe/flicker alternations.
#
# Usage:
#   bash scripts/check_smooth.sh --video PATH [options...]
#
# Options:
#   --video PATH            Input video file to analyze (required)
#   --max-jump FLOAT        Max allowed transition diff YAVG before flagging a jump (default: 22.0)
#   --max-dup-run N         Flag runs of >= N consecutive near-identical transitions (YAVG < 0.02, default: 2)
#   --max-flicker FLOAT     Min alternation amplitude in signed luma/diff delta (default: 12.0)
#   --ignore-fade-frames N  Ignore first/last N transitions (e.g. fade-in/out, default: 0)
#   --json                  Emit machine-readable JSON report to stdout
#   --help, -h              Show this help message and exit
#
# Exit codes:
#   0  Clean (all checks passed)
#   1  Smoothness defect(s) detected (dup_runs, jumps, or flicker_events)
#   2  Invalid arguments, missing input/tool, or decode failure
set -euo pipefail

usage() {
    sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'
}

VIDEO=""
MAX_JUMP="22.0"
MAX_DUP_RUN="2"
MAX_FLICKER="12.0"
IGNORE_FADE="0"
JSON_OUT=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --video)
            [[ $# -ge 2 ]] || { echo "error: --video requires a value" >&2; exit 2; }
            VIDEO="$2"; shift 2 ;;
        --max-jump)
            [[ $# -ge 2 ]] || { echo "error: --max-jump requires a value" >&2; exit 2; }
            MAX_JUMP="$2"; shift 2 ;;
        --max-dup-run)
            [[ $# -ge 2 ]] || { echo "error: --max-dup-run requires a value" >&2; exit 2; }
            MAX_DUP_RUN="$2"; shift 2 ;;
        --max-flicker)
            [[ $# -ge 2 ]] || { echo "error: --max-flicker requires a value" >&2; exit 2; }
            MAX_FLICKER="$2"; shift 2 ;;
        --ignore-fade-frames)
            [[ $# -ge 2 ]] || { echo "error: --ignore-fade-frames requires a value" >&2; exit 2; }
            IGNORE_FADE="$2"; shift 2 ;;
        --json)
            JSON_OUT=1; shift ;;
        --help|-h)
            usage; exit 0 ;;
        *)
            echo "error: unknown argument '$1'" >&2
            usage >&2
            exit 2 ;;
    esac
done

if [[ -z "$VIDEO" ]]; then
    echo "error: --video PATH is required" >&2
    exit 2
fi
if [[ ! -f "$VIDEO" ]]; then
    echo "error: video file not found: '$VIDEO'" >&2
    exit 2
fi
if ! [[ "$MAX_DUP_RUN" =~ ^[0-9]+$ ]] || [[ "$MAX_DUP_RUN" -lt 1 ]]; then
    echo "error: --max-dup-run must be a positive integer (got '$MAX_DUP_RUN')" >&2
    exit 2
fi
if ! [[ "$IGNORE_FADE" =~ ^[0-9]+$ ]]; then
    echo "error: --ignore-fade-frames must be a non-negative integer (got '$IGNORE_FADE')" >&2
    exit 2
fi

for tool in ffmpeg python3; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "error: required command '$tool' not found on PATH" >&2
        exit 2
    fi
done

python3 - "$MAX_JUMP" "$MAX_FLICKER" <<'PY'
import math, sys
for name, raw in [("--max-jump", sys.argv[1]), ("--max-flicker", sys.argv[2])]:
    try:
        val = float(raw)
    except ValueError:
        print(f"error: {name} must be a non-negative number (got '{raw}')", file=sys.stderr)
        sys.exit(2)
    if not math.isfinite(val) or val < 0.0:
        print(f"error: {name} must be finite and >= 0 (got '{raw}')", file=sys.stderr)
        sys.exit(2)
PY

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/blood_smooth.XXXXXX")"
cleanup() {
    if [[ -n "${TMP_DIR:-}" && -d "$TMP_DIR" ]]; then
        rm -rf "$TMP_DIR"
    fi
}
trap cleanup EXIT

RAW_META="${TMP_DIR}/raw.meta"
DIFF_META="${TMP_DIR}/diff.meta"
FF_ERR="${TMP_DIR}/ffmpeg.err"

esc_filter_path() {
    python3 - "$1" <<'PY'
import sys
p = sys.argv[1]
p = p.replace("\\", "\\\\").replace(":", "\\:").replace("'", "\\'")
print(p)
PY
}

RAW_META_ESC="$(esc_filter_path "$RAW_META")"
DIFF_META_ESC="$(esc_filter_path "$DIFF_META")"

# Run both raw luma signalstats (for signed strobe/flicker deltas) and tblend difference
# signalstats (for duplicate runs and jump/pop magnitudes) in a single decode pass.
if ! ffmpeg -nostdin -hide_banner -loglevel error -i "$VIDEO" \
    -filter_complex "[0:v]scale=320:180,format=yuv420p,split=2[r][d];[r]signalstats,metadata=print:key=lavfi.signalstats.YAVG:file=${RAW_META_ESC}[ro];[d]tblend=all_mode=difference,signalstats,metadata=print:key=lavfi.signalstats.YAVG:file=${DIFF_META_ESC}[do]" \
    -map "[ro]" -f null - \
    -map "[do]" -f null - 2>"$FF_ERR"; then
    cat "$FF_ERR" >&2
    echo "error: ffmpeg smoothness analysis failed for '$VIDEO'" >&2
    exit 2
fi

python3 - \
    "$VIDEO" \
    "$RAW_META" \
    "$DIFF_META" \
    "$MAX_JUMP" \
    "$MAX_DUP_RUN" \
    "$MAX_FLICKER" \
    "$IGNORE_FADE" \
    "$JSON_OUT" <<'PY'
import json, re, statistics, sys

(
    video,
    raw_path,
    diff_path,
    max_jump_s,
    max_dup_run_s,
    max_flicker_s,
    ignore_fade_s,
    json_out_s,
) = sys.argv[1:]

max_jump = float(max_jump_s)
max_dup_run = int(max_dup_run_s)
max_flicker = float(max_flicker_s)
ignore_fade = int(ignore_fade_s)
json_out = json_out_s == "1"

DUP_YAVG_EPS = 0.02
MIN_FLICKER_FLIPS = 3
YAVG_RE = re.compile(r"lavfi\.signalstats\.YAVG=([0-9]+(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?)")

def parse_yavg(path):
    vals = []
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        for line in f:
            m = YAVG_RE.search(line)
            if m:
                vals.append(float(m.group(1)))
    return vals

raw_vals = parse_yavg(raw_path)
diff_vals = parse_yavg(diff_path)

if len(diff_vals) < 1:
    print(f"error: need at least 2 frames to analyze smoothness in '{video}' (got {len(raw_vals)})", file=sys.stderr)
    sys.exit(2)

frames = len(raw_vals) if len(raw_vals) >= len(diff_vals) + 1 else len(diff_vals) + 1
n_trans = len(diff_vals)

start_t = ignore_fade
end_t = max(start_t, n_trans - ignore_fade)

# 1. Duplicate / frozen runs: >= max_dup_run consecutive transitions with diff YAVG < 0.02.
dup_runs = []
i = start_t
while i < end_t:
    if diff_vals[i] < DUP_YAVG_EPS:
        j = i
        min_v = diff_vals[i]
        while j < end_t and diff_vals[j] < DUP_YAVG_EPS:
            if diff_vals[j] < min_v:
                min_v = diff_vals[j]
            j += 1
        run_len = j - i
        if run_len >= max_dup_run:
            dup_runs.append(
                {
                    "start_frame": i,
                    "end_frame": j,
                    "transitions": run_len,
                    "min_yavg": round(min_v, 4),
                }
            )
        i = j
    else:
        i += 1

# 2. Sudden jumps / pops: transition diff YAVG > max_jump.
jumps = []
for idx in range(start_t, end_t):
    if diff_vals[idx] > max_jump:
        jumps.append({"frame": idx + 1, "yavg": round(diff_vals[idx], 4)})

# 3. Strobe / flicker alternations: 3+ consecutive sign flips exceeding max_flicker.
def find_flicker(deltas, base_frame_offset, source_name):
    events = []
    flips = 0
    run_start = -1
    max_delta = 0.0
    prev_sign = 0
    for k, d in enumerate(deltas):
        if abs(d) <= max_flicker:
            if flips >= MIN_FLICKER_FLIPS:
                events.append(
                    {
                        "start_frame": base_frame_offset + run_start,
                        "end_frame": base_frame_offset + k,
                        "flips": flips,
                        "max_delta": round(max_delta, 4),
                        "source": source_name,
                    }
                )
            flips = 0
            run_start = -1
            max_delta = 0.0
            prev_sign = 0
            continue

        sign = 1 if d > 0 else -1
        if prev_sign == 0:
            run_start = k
            max_delta = abs(d)
            flips = 0
        elif sign != prev_sign:
            flips += 1
            if abs(d) > max_delta:
                max_delta = abs(d)
        else:
            if flips >= MIN_FLICKER_FLIPS:
                events.append(
                    {
                        "start_frame": base_frame_offset + run_start,
                        "end_frame": base_frame_offset + k,
                        "flips": flips,
                        "max_delta": round(max_delta, 4),
                        "source": source_name,
                    }
                )
            run_start = k
            max_delta = abs(d)
            flips = 0
        prev_sign = sign

    if flips >= MIN_FLICKER_FLIPS:
        events.append(
            {
                "start_frame": base_frame_offset + run_start,
                "end_frame": base_frame_offset + len(deltas),
                "flips": flips,
                "max_delta": round(max_delta, 4),
                "source": source_name,
            }
        )
    return events

flicker_events = []
if len(raw_vals) >= end_t + 1 and end_t - start_t >= MIN_FLICKER_FLIPS + 1:
    luma_deltas = [raw_vals[idx + 1] - raw_vals[idx] for idx in range(start_t, end_t)]
    flicker_events.extend(find_flicker(luma_deltas, start_t, "luma"))

if end_t - start_t >= MIN_FLICKER_FLIPS + 2:
    diff_deltas = [diff_vals[idx] - diff_vals[idx - 1] for idx in range(start_t + 1, end_t)]
    diff_events = find_flicker(diff_deltas, start_t + 1, "diff")
    # Avoid double-reporting the exact same frame window already flagged by luma flicker.
    for ev in diff_events:
        overlaps = any(
            not (ev["end_frame"] < le["start_frame"] or ev["start_frame"] > le["end_frame"])
            for le in flicker_events
        )
        if not overlaps:
            flicker_events.append(ev)

min_yavg = min(diff_vals)
med_yavg = statistics.median(diff_vals)
max_yavg = max(diff_vals)
passed = (len(dup_runs) == 0 and len(jumps) == 0 and len(flicker_events) == 0)

report = {
    "video": video,
    "frames": frames,
    "transitions": n_trans,
    "analyzed_range": [start_t, end_t],
    "min_yavg": round(min_yavg, 4),
    "med_yavg": round(med_yavg, 4),
    "max_yavg": round(max_yavg, 4),
    "thresholds": {
        "max_jump": max_jump,
        "max_dup_run": max_dup_run,
        "dup_yavg_eps": DUP_YAVG_EPS,
        "max_flicker": max_flicker,
        "ignore_fade_frames": ignore_fade,
    },
    "dup_runs": dup_runs,
    "jumps": jumps,
    "flicker_events": flicker_events,
    "pass": passed,
}

if json_out:
    print(json.dumps(report, indent=2))
else:
    print(f"check_smooth: {video}")
    print(f"{'Metric':<18} Value")
    print("-" * 46)
    print(f"{'frames':<18} {frames}")
    print(f"{'transitions':<18} {n_trans} (checked {start_t}..{end_t})")
    print(f"{'YAVG min/med/max':<18} {min_yavg:.4f} / {med_yavg:.4f} / {max_yavg:.4f}")
    print(f"{'dup_runs':<18} {len(dup_runs)}")
    print(f"{'jumps':<18} {len(jumps)}")
    print(f"{'flicker_events':<18} {len(flicker_events)}")
    print(f"{'pass':<18} {str(passed).lower()}")
    if dup_runs:
        for r in dup_runs[:10]:
            print(f"  [dup] frames {r['start_frame']}..{r['end_frame']} ({r['transitions']} frozen transitions, min_yavg={r['min_yavg']})")
    if jumps:
        for j in jumps[:10]:
            print(f"  [jump] frame {j['frame']} (yavg={j['yavg']} > {max_jump})")
    if flicker_events:
        for ev in flicker_events[:10]:
            print(f"  [flicker:{ev['source']}] frames {ev['start_frame']}..{ev['end_frame']} ({ev['flips']} flips, max_delta={ev['max_delta']})")

sys.exit(0 if passed else 1)
PY
