#!/usr/bin/env bash
# Synthetic end-to-end tests for scripts/check_smooth.sh.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "$REPO_ROOT"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/blood_smooth_test.XXXXXX")"
cleanup() {
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

echo "=== 1. Syntax & --help checks ==="
bash -n scripts/check_smooth.sh
bash -n scripts/test_check_smooth.sh
test -x scripts/check_smooth.sh
bash scripts/check_smooth.sh --help | grep -q -- "--max-flicker"

echo "=== 2. Invalid argument checks (expect exit 2) ==="
expect_rc() {
    local expected="$1"
    local label="$2"
    shift 2
    local rc=0
    "$@" >/dev/null 2>&1 || rc=$?
    if [[ "$rc" -ne "$expected" ]]; then
        echo "FAIL: ${label}: expected exit ${expected}, got ${rc}" >&2
        exit 1
    fi
    echo "OK: ${label} -> exit ${rc}"
}

expect_rc 2 "missing --video" bash scripts/check_smooth.sh
expect_rc 2 "nonexistent file" bash scripts/check_smooth.sh --video "$TMP_DIR/nope.mp4"
expect_rc 2 "invalid --max-dup-run" bash scripts/check_smooth.sh --video "$TMP_DIR/nope.mp4" --max-dup-run 0

echo "=== 3. Generate synthetic 60fps clips ==="
SMOOTH_MP4="${TMP_DIR}/smooth.mp4"
DUP_MP4="${TMP_DIR}/dup.mp4"
JUMP_MP4="${TMP_DIR}/jump.mp4"
FLICKER_MP4="${TMP_DIR}/flicker.mp4"
FADE_JUMP_MP4="${TMP_DIR}/fade_jump.mp4"

python3 - "$SMOOTH_MP4" "$DUP_MP4" "$JUMP_MP4" "$FLICKER_MP4" "$FADE_JUMP_MP4" <<'PY'
import subprocess, sys

def encode_frames(out_path, width, height, fps, frame_gen):
    cmd = [
        "ffmpeg", "-nostdin", "-y", "-loglevel", "error",
        "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{width}x{height}", "-r", str(fps), "-i", "-",
        "-c:v", "libx264", "-preset", "ultrafast", "-crf", "16", "-pix_fmt", "yuv420p",
        out_path,
    ]
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE)
    assert proc.stdin is not None
    for frame in frame_gen:
        proc.stdin.write(frame)
    proc.stdin.close()
    rc = proc.wait()
    if rc != 0:
        raise RuntimeError(f"ffmpeg failed for {out_path} with rc={rc}")

W, H, FPS = 320, 180, 60

def draw_box_frame(bg, fg, bx, by, bw, bh):
    buf = bytearray(bg) * (W * H)
    row = bytes(fg) * bw
    for y in range(max(0, by), min(H, by + bh)):
        off = (y * W + bx) * 3
        buf[off : off + bw * 3] = row
    return bytes(buf)

# 1. Smooth clip: bright cyan box moving 3px/frame across 60 frames @ 60fps.
encode_frames(
    sys.argv[1], W, H, FPS,
    (draw_box_frame((16, 24, 40), (56, 189, 248), 20 + f * 3, 62, 56, 56) for f in range(60)),
)

# 2. Frozen/duplicate clip: box moves, freezes identically for 12 frames, then resumes.
def dup_gen():
    for f in range(60):
        pos = 20 + min(f, 20) * 3 if f < 32 else 20 + (f - 12) * 3
        yield draw_box_frame((16, 24, 40), (56, 189, 248), pos, 62, 56, 56)
encode_frames(sys.argv[2], W, H, FPS, dup_gen())

# 3. Sudden jump/pop clip: smooth moving box on dark bg (0..29), abrupt bright bg flash (30..59).
def jump_gen():
    for f in range(60):
        bg = (16, 24, 40) if f < 30 else (245, 247, 250)
        fg = (56, 189, 248) if f < 30 else (15, 23, 42)
        yield draw_box_frame(bg, fg, 20 + f * 3, 62, 56, 56)
encode_frames(sys.argv[3], W, H, FPS, jump_gen())

# 4. Strobe/flicker clip: alternating black and white frames.
def flicker_gen():
    for f in range(30):
        col = (8, 8, 8) if (f % 2 == 0) else (248, 248, 248)
        yield bytes(col) * (W * H)
encode_frames(sys.argv[4], W, H, FPS, flicker_gen())

# 5. Edge jump at frame 1 (ignored when --ignore-fade-frames 2 is set).
def fade_jump_gen():
    for f in range(40):
        bg = (245, 247, 250) if f == 0 else (16, 24, 40)
        yield draw_box_frame(bg, (56, 189, 248), 20 + f * 3, 62, 56, 56)
encode_frames(sys.argv[5], W, H, FPS, fade_jump_gen())
PY

echo "=== 4. Verify smooth clip passes (exit 0) ==="
SMOOTH_JSON="${TMP_DIR}/smooth.json"
bash scripts/check_smooth.sh --video "$SMOOTH_MP4" --json > "$SMOOTH_JSON"
cat "$SMOOTH_JSON"
python3 - "$SMOOTH_JSON" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert d["pass"] is True, f"expected pass=True: {d}"
assert d["frames"] == 60 and d["transitions"] == 59
assert len(d["dup_runs"]) == 0 and len(d["jumps"]) == 0 and len(d["flicker_events"]) == 0
print("OK: smooth clip JSON verified")
PY
bash scripts/check_smooth.sh --video "$SMOOTH_MP4"

echo "=== 5. Verify duplicate/frozen clip fails (exit 1, dup_runs) ==="
DUP_JSON="${TMP_DIR}/dup.json"
DUP_RC=0
bash scripts/check_smooth.sh --video "$DUP_MP4" --json > "$DUP_JSON" || DUP_RC=$?
[[ "$DUP_RC" -eq 1 ]] || { echo "FAIL: dup clip expected exit 1, got $DUP_RC" >&2; exit 1; }
python3 - "$DUP_JSON" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert d["pass"] is False
assert len(d["dup_runs"]) >= 1, f"expected dup_runs: {d}"
assert len(d["jumps"]) == 0, f"unexpected jumps: {d['jumps']}"
assert len(d["flicker_events"]) == 0, f"unexpected flicker: {d['flicker_events']}"
print(f"OK: dup clip flagged {d['dup_runs']}")
PY

echo "=== 6. Verify abrupt jump clip fails (exit 1, jumps) ==="
JUMP_JSON="${TMP_DIR}/jump.json"
JUMP_RC=0
bash scripts/check_smooth.sh --video "$JUMP_MP4" --json > "$JUMP_JSON" || JUMP_RC=$?
[[ "$JUMP_RC" -eq 1 ]] || { echo "FAIL: jump clip expected exit 1, got $JUMP_RC" >&2; exit 1; }
python3 - "$JUMP_JSON" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert d["pass"] is False
assert any(j["frame"] == 30 for j in d["jumps"]), f"expected jump at frame 30: {d['jumps']}"
assert len(d["dup_runs"]) == 0, f"unexpected dup_runs: {d['dup_runs']}"
assert len(d["flicker_events"]) == 0, f"unexpected flicker: {d['flicker_events']}"
print(f"OK: jump clip flagged {d['jumps']}")
PY

echo "=== 7. Verify strobe/flicker clip fails (exit 1, flicker_events) ==="
FLK_JSON="${TMP_DIR}/flicker.json"
FLK_RC=0
# Raise --max-jump to prove flicker_events independently fails strobe clips.
bash scripts/check_smooth.sh --video "$FLICKER_MP4" --max-jump 255 --json > "$FLK_JSON" || FLK_RC=$?
[[ "$FLK_RC" -eq 1 ]] || { echo "FAIL: flicker clip expected exit 1, got $FLK_RC" >&2; exit 1; }
python3 - "$FLK_JSON" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert d["pass"] is False
assert len(d["flicker_events"]) >= 1, f"expected flicker_events: {d}"
assert d["flicker_events"][0]["flips"] >= 3
print(f"OK: flicker clip flagged {d['flicker_events']}")
PY

echo "=== 8. Verify --ignore-fade-frames suppresses edge jump ==="
expect_rc 1 "edge jump without ignore" bash scripts/check_smooth.sh --video "$FADE_JUMP_MP4"
expect_rc 0 "edge jump with ignore=2" bash scripts/check_smooth.sh --video "$FADE_JUMP_MP4" --ignore-fade-frames 2

echo "=== ALL CHECK_SMOOTH TESTS PASSED ==="
