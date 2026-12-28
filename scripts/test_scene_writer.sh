#!/usr/bin/env bash
# End-to-end test suite for tools/scene_writer.py (Phase 7 AI scene writer CLI).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

WRITER="tools/scene_writer.py"
ENGINE="./engine-bin"

if [[ ! -f "$WRITER" ]]; then
    echo "FAIL: missing $WRITER" >&2
    exit 1
fi
if [[ ! -x "$ENGINE" ]]; then
    echo "FAIL: missing executable $ENGINE" >&2
    exit 1
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/test_scene_writer.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "1) Checking --help..."
HELP_OUT="$(python3 "$WRITER" --help)"
grep -q -- "--prompt" <<<"$HELP_OUT"
grep -q -- "--out" <<<"$HELP_OUT"
grep -q -- "--style" <<<"$HELP_OUT"
grep -q -- "--aspect" <<<"$HELP_OUT"
grep -q -- "--duration-s" <<<"$HELP_OUT"
grep -q -- "--fps" <<<"$HELP_OUT"
grep -q -- "--provider" <<<"$HELP_OUT"
grep -q -- "--validate-bin" <<<"$HELP_OUT"

echo "2) Checking --provider openai fails cleanly when OPENAI_API_KEY is unset..."
set +e
OAI_ERR="$(env -u OPENAI_API_KEY python3 "$WRITER" --prompt "Test scene" --provider openai 2>&1)"
OAI_RC=$?
set -e
if [[ "$OAI_RC" -eq 0 ]]; then
    echo "FAIL: --provider openai succeeded without OPENAI_API_KEY" >&2
    exit 1
fi
if ! grep -q "OPENAI_API_KEY" <<<"$OAI_ERR"; then
    echo "FAIL: --provider openai error did not mention OPENAI_API_KEY: $OAI_ERR" >&2
    exit 1
fi

echo "3) Checking --provider auto falls back to local cleanly when OPENAI_API_KEY is unset..."
AUTO_JSON="$TMP_DIR/auto.json"
env -u OPENAI_API_KEY python3 "$WRITER" \
    --prompt "blueprint architecture for distributed cache cluster, zero downtime failover" \
    --provider auto --aspect 16:9 --duration-s 6 --fps 30 --out "$AUTO_JSON"
"$ENGINE" --config "$AUTO_JSON" --info >/dev/null

echo "4) Generating & validating 3 aspects and 3 domain prompts..."
BP_JSON="$TMP_DIR/blueprint_16x9.json"
NEON_JSON="$TMP_DIR/neon_9x16.json"
CHART_JSON="$TMP_DIR/bar_chart_1x1.json"

python3 "$WRITER" \
    --prompt "blueprint architecture for modular video engine; deterministic frames; zero FFI core; 99% reproducible" \
    --aspect 16:9 --duration-s 8 --fps 30 --provider local --out "$BP_JSON"

python3 "$WRITER" \
    --prompt "neon product launch for Pulse v2.0; instant cloud renders; 3x faster workflows" \
    --aspect 9:16 --duration-s 8 --fps 30 --provider local --out "$NEON_JSON"

python3 "$WRITER" \
    --prompt "bar chart metrics for quarterly growth: Q1 42, Q2 64, Q3 81, Q4 100" \
    --aspect 1:1 --duration-s 8 --fps 30 --provider local --out "$CHART_JSON"

echo "5) Verifying JSON structure, style matching, dimensions, transitions, captions, and engine --info..."
python3 - "$BP_JSON" "$NEON_JSON" "$CHART_JSON" "$ENGINE" <<'PY'
import json, re, subprocess, sys

cases = [
    (sys.argv[1], "blueprint", 1280, 720, False),
    (sys.argv[2], "neon", 1080, 1920, False),
    (sys.argv[3], "bar_charts", 1080, 1080, True),
]
engine = sys.argv[4]
hex_re = re.compile(r"^#[0-9a-fA-F]{6}$")

for path, expected_style, exp_w, exp_h, exp_chart in cases:
    with open(path, "r", encoding="utf-8") as fh:
        cfg = json.load(fh)
    assert cfg["style"] == expected_style, f"{path}: expected style {expected_style}, got {cfg['style']}"
    assert cfg["width"] == exp_w and cfg["height"] == exp_h, f"{path}: bad dims {cfg['width']}x{cfg['height']}"
    for k in ("bg_top_hex", "bg_bottom_hex", "accent_hex", "secondary_hex", "text_hex"):
        assert hex_re.match(cfg[k]), f"{path}: invalid hex for {k}: {cfg[k]}"
    kinds = [l["kind"] for l in cfg["layers"]]
    assert "dip_to_color" in kinds, f"{path}: missing dip_to_color transition"
    assert "badge" in kinds and "rich_text" in kinds, f"{path}: missing title/outro layers"
    assert cfg.get("captions") and len(cfg["captions"]) >= 3, f"{path}: missing captions"
    if exp_chart:
        chart_layers = [l for l in cfg["layers"] if l["kind"] == "bar_chart"]
        assert chart_layers, f"{path}: missing bar_chart layer"
        bars = chart_layers[0]["bars"]
        assert len(bars) == 4 and [b["value"] for b in bars] == [42, 64, 81, 100], f"{path}: unexpected bars {bars}"
    proc = subprocess.run([engine, "--config", path, "--info"], capture_output=True, text=True, check=True)
    fields = proc.stdout.strip().split()
    assert int(fields[0]) == exp_w and int(fields[1]) == exp_h, f"{path}: --info dims mismatch: {fields}"
    assert int(fields[4]) == 240, f"{path}: expected 240 frames, got {fields[4]}"
    print(f"  OK {expected_style} ({exp_w}x{exp_h}, {len(cfg['layers'])} layers) -> --info: {proc.stdout.strip()}")
PY

echo "6) Checking stdout output mode and explicit --style override..."
STDOUT_JSON="$TMP_DIR/stdout_override.json"
python3 "$WRITER" \
    --prompt "compact release announcement with clear pacing" \
    --style chalkboard --aspect 16:9 --duration-s 4 --fps 24 > "$STDOUT_JSON"
python3 - "$STDOUT_JSON" <<'PY'
import json, sys
cfg = json.load(open(sys.argv[1], encoding="utf-8"))
assert cfg["style"] == "chalkboard", cfg["style"]
assert cfg["width"] == 1280 and cfg["height"] == 720
assert cfg["fps_num"] == 24
PY
"$ENGINE" --config "$STDOUT_JSON" --info >/dev/null

echo "7) Checking unknown --style fails cleanly..."
if python3 "$WRITER" --prompt "hello world" --style nonexistent_style_xyz >/dev/null 2>&1; then
    echo "FAIL: unknown style should have exited non-zero" >&2
    exit 1
fi

echo "8) Rendering 1 still frame from generated blueprint scene (frame 120, Act 2)..."
TC_DIR="$TMP_DIR/text_cache"
MF_FILE="$TMP_DIR/text_manifest.txt"
RAW_FRAME="$TMP_DIR/frame_120.rgb"
mkdir -p "$TC_DIR"
TEXT_ARGS=()
if [[ -x "./tools/text_bridge" ]]; then
    "$ENGINE" --config "$BP_JSON" --text-manifest "$MF_FILE" --text-cache "$TC_DIR"
    ./tools/text_bridge "$MF_FILE" "$TC_DIR" fonts >/dev/null 2>&1
    TEXT_ARGS=(--text-cache "$TC_DIR")
fi
"$ENGINE" --config "$BP_JSON" "${TEXT_ARGS[@]}" --frame 120 > "$RAW_FRAME"
python3 - "$RAW_FRAME" "$BP_JSON" "$TMP_DIR/frame_120.png" <<'PY'
import json, os, shutil, subprocess, sys
raw_path, cfg_path, png_path = sys.argv[1], sys.argv[2], sys.argv[3]
cfg = json.load(open(cfg_path, encoding="utf-8"))
w, h = cfg["width"], cfg["height"]
expected = w * h * 3
actual = os.path.getsize(raw_path)
assert actual == expected, f"raw frame size {actual} != expected {expected}"
data = open(raw_path, "rb").read()
sample = set(data[::997])
assert len(sample) > 8, f"rendered frame looks blank/uniform (unique samples: {len(sample)})"
if shutil.which("ffmpeg"):
    subprocess.run([
        "ffmpeg", "-y", "-loglevel", "error",
        "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{w}x{h}",
        "-i", raw_path, "-frames:v", "1", png_path,
    ], check=True)
    assert os.path.getsize(png_path) > 1000, "encoded PNG is unexpectedly small"
    print(f"  OK rendered still frame {w}x{h} ({actual} raw bytes, {os.path.getsize(png_path)} PNG bytes)")
else:
    print(f"  OK rendered still frame {w}x{h} ({actual} raw bytes; ffmpeg not found for PNG encode)")
PY

echo "PASS: test_scene_writer.sh completed successfully"
