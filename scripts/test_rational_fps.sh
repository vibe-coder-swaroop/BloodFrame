#!/usr/bin/env bash
# Phase 10 Step 2 live proof: verifies exact rational timing parity across 24, 30, and 60 fps.
# Checks:
#   1. --fps 24 / 30 / 60 yield exact frame counts (48, 60, 120 for 2.0s) and fps_num/fps_den (24/1, 30/1, 60/1).
#   2. With film grain disabled ("grain": 0, shutter_samples=1 so shutter interval does not vary by fps),
#      raw RGB24 frames at exact shared timestamps t = 0.0s, 0.5s, 1.0s, 1.5s
#      (24fps: 0,12,24,36 | 30fps: 0,15,30,45 | 60fps: 0,30,60,90) must be bit-exact (MAE=0, PSNR=inf).
#   3. Also reports default-style ("grain" omitted, style="keynote") MAE/PSNR and moving-box bounds
#      so frame-index-seeded grain drift is documented honestly without masking timing regressions.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "$REPO_ROOT"

if [[ ! -x ./engine-bin ]]; then
    echo "error: ./engine-bin not found or not executable" >&2
    exit 1
fi
if ! command -v python3 >/dev/null 2>&1; then
    echo "error: required tool not found in PATH: python3" >&2
    exit 1
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/blood-rational-fps.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

# 2.0s @ 320x180, shutter_samples=1 (180-deg shutter spans 1/(2*fps), so disable blur for pure t parity).
CFG_NOGRAIN="${TMP_DIR}/moving_2s_nograin.json"
CFG_DEFAULT="${TMP_DIR}/moving_2s_default.json"

python3 - "$CFG_NOGRAIN" "$CFG_DEFAULT" <<'PY'
import json, sys

base = {
    "style": "keynote",
    "width": 320,
    "height": 180,
    "fps_num": 30,
    "fps_den": 1,
    "linear_blend": True,
    "shutter_samples": 1,
    "fade_in_ms": 0,
    "fade_out_ms": 0,
    "audio_enabled": False,
    "captions_burn_in": False,
    "layers": [
        {
            "kind": "rect",
            "from": 0,
            "duration": 60,
            "x": 20,
            "y": 60,
            "w": 56,
            "h": 56,
            "radius": 10,
            "color_hex": "#38bdf8",
            "alpha": 255,
            "tracks": [
                {"prop": "x", "input": [0, 60], "output": [20, 240], "ease": "linear"}
            ],
        },
        {
            "kind": "badge",
            "from": 0,
            "duration": 60,
            "x": 160,
            "y": 24,
            "align": "center",
            "title": "RATIONAL FPS",
        },
    ],
}

nograin = dict(base, grain=0.0)
with open(sys.argv[1], "w", encoding="utf-8") as fh:
    json.dump(nograin, fh, indent=2)
with open(sys.argv[2], "w", encoding="utf-8") as fh:
    json.dump(base, fh, indent=2)
PY

TEXT_BRIDGE=""
if [[ -x ./tools/text_bridge ]]; then
    TEXT_BRIDGE="./tools/text_bridge"
fi

python3 - "$CFG_NOGRAIN" "$CFG_DEFAULT" "$TMP_DIR" "$TEXT_BRIDGE" <<'PY'
import hashlib
import json
import math
import os
import subprocess
import sys

cfg_nograin, cfg_default, tmp_dir, text_bridge = sys.argv[1:5]
rates = [
    (24, 48, [0, 12, 24, 36]),
    (30, 60, [0, 15, 30, 45]),
    (60, 120, [0, 30, 60, 90]),
]
timestamps = ["0.0s", "0.5s", "1.0s", "1.5s"]
expected_bytes = 320 * 180 * 3


def prepare_text_cache(cfg_path: str, fps: int, tag: str) -> list[str]:
    if not text_bridge:
        return []
    tc = os.path.join(tmp_dir, f"tc_{tag}_{fps}")
    mf = os.path.join(tmp_dir, f"mf_{tag}_{fps}.txt")
    os.makedirs(tc, exist_ok=True)
    subprocess.run(
        ["./engine-bin", "--config", cfg_path, "--fps", str(fps), "--text-manifest", mf, "--text-cache", tc],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    if os.path.isfile(mf) and os.path.getsize(mf) > 0:
        subprocess.run([text_bridge, mf, tc, "fonts"], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return ["--text-cache", tc]


def render_raw(cfg_path: str, fps: int, frame_idx: int, text_args: list[str]) -> bytes:
    proc = subprocess.run(
        ["./engine-bin", "--config", cfg_path, "--fps", str(fps), *text_args, "--frame", str(frame_idx)],
        capture_output=True,
        check=True,
    )
    if len(proc.stdout) != expected_bytes:
        raise AssertionError(f"fps={fps} frame={frame_idx}: got {len(proc.stdout)} bytes, expected {expected_bytes}")
    return proc.stdout


def compare_rgb(a: bytes, b: bytes) -> tuple[int, float, int, str]:
    n = len(a)
    diff_bytes = 0
    sq_err = 0
    abs_err = 0
    max_abs = 0
    for x, y in zip(a, b):
        d = x - y
        if d:
            ad = -d if d < 0 else d
            diff_bytes += 1
            abs_err += ad
            sq_err += ad * ad
            if ad > max_abs:
                max_abs = ad
    mae = abs_err / float(n)
    if sq_err == 0:
        psnr = "inf"
    else:
        mse = sq_err / float(n)
        psnr = f"{10.0 * math.log10((255.0 * 255.0) / mse):.2f}"
    return diff_bytes, mae, max_abs, psnr


def find_rect_x_bounds(raw: bytes) -> tuple[int, int] | None:
    # Row y=88 cuts directly across the moving #38bdf8 rect (y=60..115).
    row_off = 88 * 320 * 3
    xs = [
        x
        for x in range(320)
        if raw[row_off + x * 3] < 90 and raw[row_off + x * 3 + 2] > 200
    ]
    return (xs[0], xs[-1]) if xs else None


print("=== 1. Check exact rational fps & frame counts via --check-json ===")
text_args_ng = {}
text_args_df = {}
for fps, exp_total, _ in rates:
    res = subprocess.run(
        ["./engine-bin", "--config", cfg_nograin, "--fps", str(fps), "--check-json"],
        capture_output=True,
        text=True,
    )
    if res.returncode not in (0, 1):
        print(f"FAIL: --fps {fps} --check-json exited {res.returncode}: {res.stderr}", file=sys.stderr)
        sys.exit(1)
    summary = json.loads(res.stdout)["config_summary"]
    assert summary["fps_num"] == fps and summary["fps_den"] == 1, summary
    assert summary["total_frames"] == exp_total, (fps, exp_total, summary)
    assert summary["duration_s"] == "2.000", (fps, summary)
    print(f"OK: fps={summary['fps_num']}/{summary['fps_den']} total_frames={summary['total_frames']} duration_s={summary['duration_s']}")
    text_args_ng[fps] = prepare_text_cache(cfg_nograin, fps, "ng")
    text_args_df[fps] = prepare_text_cache(cfg_default, fps, "df")

header = f"{'Timestamp':<10} {'Frames (24/30/60)':<18} {'Pair':<10} {'DiffB':>8} {'MAE':>10} {'MaxAbs':>7} {'PSNR(dB)':>10}  SHA256(a==b)"

print("\n=== 2. Exact pixel parity (grain=0, shutter_samples=1, rect+badge) ===")
print(header)
print("-" * len(header))
ng_frames = {fps: [render_raw(cfg_nograin, fps, idx, text_args_ng[fps]) for idx in idxs] for fps, _, idxs in rates}
failures = []
for ti, label in enumerate(timestamps):
    f24, f30, f60 = rates[0][2][ti], rates[1][2][ti], rates[2][2][ti]
    fm = {fps: ng_frames[fps][ti] for fps, _, _ in rates}
    bounds = {fps: find_rect_x_bounds(fm[fps]) for fps, _, _ in rates}
    assert bounds[24] == bounds[30] == bounds[60], (label, bounds)
    for a_fps, b_fps in ((24, 30), (24, 60), (30, 60)):
        ba, bb = fm[a_fps], fm[b_fps]
        diff_b, mae, max_abs, psnr = compare_rgb(ba, bb)
        sa = hashlib.sha256(ba).hexdigest()[:12]
        eq = "YES" if ba == bb else "NO"
        print(
            f"{label:<10} {f'{f24}/{f30}/{f60}':<18} {f'{a_fps} vs {b_fps}':<10} "
            f"{diff_b:>8} {mae:>10.6f} {max_abs:>7} {psnr:>10}  {eq} ({sa})"
        )
        if diff_b != 0:
            failures.append((label, f"{a_fps} vs {b_fps}", diff_b, mae, max_abs, psnr))

if failures:
    print(f"\nFAIL: grain=0 rational timing parity broke: {failures}", file=sys.stderr)
    sys.exit(1)

print("\n=== 3. Diagnostic: default keynote style (frame-index-seeded grain enabled) ===")
print(header)
print("-" * len(header))
df_frames = {fps: [render_raw(cfg_default, fps, idx, text_args_df[fps]) for idx in idxs] for fps, _, idxs in rates}
for ti, label in enumerate(timestamps):
    f24, f30, f60 = rates[0][2][ti], rates[1][2][ti], rates[2][2][ti]
    fm = {fps: df_frames[fps][ti] for fps, _, _ in rates}
    bounds = {fps: find_rect_x_bounds(fm[fps]) for fps, _, _ in rates}
    assert bounds[24] == bounds[30] == bounds[60], (label, bounds)
    for a_fps, b_fps in ((24, 30), (24, 60), (30, 60)):
        ba, bb = fm[a_fps], fm[b_fps]
        diff_b, mae, max_abs, psnr = compare_rgb(ba, bb)
        sa = hashlib.sha256(ba).hexdigest()[:12]
        eq = "YES" if ba == bb else "NO"
        print(
            f"{label:<10} {f'{f24}/{f30}/{f60}':<18} {f'{a_fps} vs {b_fps}':<10} "
            f"{diff_b:>8} {mae:>10.6f} {max_abs:>7} {psnr:>10}  {eq} ({sa})"
        )
    print(f"           rect x-bounds at {label}: 24fps={bounds[24]} 30fps={bounds[30]} 60fps={bounds[60]}")

print("\nPASS: 24/30/60 fps rational timing parity verified (grain=0 bit-exact; default grain drift documented above).")
PY
