#!/usr/bin/env bash
# End-to-end test for --pick X,Y,FRAME and --quality draft|standard|high presets.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

if [[ ! -x "$REPO_ROOT/engine-bin" ]]; then
    echo "error: engine-bin missing or not executable" >&2
    exit 1
fi
if ! command -v python3 >/dev/null 2>&1; then
    echo "error: python3 not found" >&2
    exit 1
fi

TMP_DIR="$(mktemp -d)"
cleanup() {
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

CFG="$TMP_DIR/pick_scene.json"
cat > "$CFG" <<'JSON'
{
  "style": "neon",
  "width": 320,
  "height": 180,
  "fps_num": 30,
  "fps_den": 1,
  "fade_in_ms": 0,
  "fade_out_ms": 0,
  "audio_enabled": false,
  "captions_burn_in": false,
  "layers": [
    { "kind": "rect", "from": 0, "duration": 20, "x": 40, "y": 40, "w": 140, "h": 100, "color_hex": "#ef4444", "title": "Bottom Red", "anim": "none" },
    { "kind": "rect", "from": 0, "duration": 20, "x": 110, "y": 60, "w": 140, "h": 80, "color_hex": "#3b82f6", "title": "Top Blue", "anim": "none" }
  ]
}
JSON

echo "[1/4] Checking --help mentions --pick and --quality..."
HELP_OUT="$(./engine-bin --help)"
grep -q -- '--pick' <<< "$HELP_OUT"
grep -q -- '--quality' <<< "$HELP_OUT"

echo "[2/4] Verifying --pick on background, bottom red rect (0), and overlapping top blue rect (1)..."
./engine-bin --config "$CFG" --pick 10,10,5 > "$TMP_DIR/bg.json"
./engine-bin --config "$CFG" --pick 60,80,5 > "$TMP_DIR/l0.json"
./engine-bin --config "$CFG" --pick 140,100,5 > "$TMP_DIR/l1.json"

python3 - "$TMP_DIR/bg.json" "$TMP_DIR/l0.json" "$TMP_DIR/l1.json" <<'PY'
import json, re, sys
bg = json.load(open(sys.argv[1]))
l0 = json.load(open(sys.argv[2]))
l1 = json.load(open(sys.argv[3]))

assert bg["layer_index"] == -1 and bg["kind"] == "background", bg
assert l0["layer_index"] == 0 and l0["kind"] == "rect" and l0["title"] == "Bottom Red", l0
assert l1["layer_index"] == 1 and l1["kind"] == "rect" and l1["title"] == "Top Blue", l1

for name, r in (("bg", bg), ("l0", l0), ("l1", l1)):
    assert re.fullmatch(r"#[0-9a-f]{6}", r["rgb_hex"]), (name, r)

# Bottom red should have high R; top blue should have high B.
def rgb(hx): return int(hx[1:3], 16), int(hx[3:5], 16), int(hx[5:7], 16)
r0, g0, b0 = rgb(l0["rgb_hex"])
r1, g1, b1 = rgb(l1["rgb_hex"])
assert r0 > b0 and r0 > 180, (l0["rgb_hex"], (r0, g0, b0))
assert b1 > r1 and b1 > 180, (l1["rgb_hex"], (r1, g1, b1))
print(f"  bg: {bg['layer_index']} {bg['kind']} {bg['rgb_hex']}")
print(f"  l0: {l0['layer_index']} {l0['kind']} '{l0['title']}' {l0['rgb_hex']}")
print(f"  l1: {l1['layer_index']} {l1['kind']} '{l1['title']}' {l1['rgb_hex']}")
PY

echo "[3/4] Checking invalid --pick format, out-of-bounds coords, and out-of-range frame fail cleanly..."
for BAD in "10,10" "999,10,0" "10,999,0" "10,10,99" "a,b,c"; do
    if ./engine-bin --config "$CFG" --pick "$BAD" >/dev/null 2>&1; then
        echo "error: expected --pick '$BAD' to fail" >&2
        exit 1
    fi
done
echo "  invalid / out-of-bounds --pick rejections OK"

echo "[4/4] Checking --quality draft|standard|high presets and invalid rejection..."
INFO_D="$(./engine-bin --config "$CFG" --quality draft --info)"
INFO_S="$(./engine-bin --config "$CFG" --quality standard --info)"
INFO_H="$(./engine-bin --config "$CFG" --quality high --info)"
CRF_D="$(awk '{print $8}' <<< "$INFO_D")"
CRF_S="$(awk '{print $8}' <<< "$INFO_S")"
CRF_H="$(awk '{print $8}' <<< "$INFO_H")"
[[ "$CRF_D" == "26" && "$CRF_S" == "19" && "$CRF_H" == "15" ]] || {
    echo "error: unexpected CRFs draft=$CRF_D standard=$CRF_S high=$CRF_H (expected 26/19/15)" >&2
    exit 1
}
if ./engine-bin --config "$CFG" --quality ultra --info >/dev/null 2>&1; then
    echo "error: expected --quality ultra to fail" >&2
    exit 1
fi
echo "  --quality draft(crf=26) / standard(crf=19) / high(crf=15) + invalid rejection OK"

echo "PASS: all --pick and --quality tests passed!"
