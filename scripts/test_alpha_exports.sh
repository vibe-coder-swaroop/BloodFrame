#!/usr/bin/env bash
# End-to-end test for Wave 6B true transparent RGBA exports:
#   1. Pure-Blood PNG sequence (--transparent --export-seq --seq-fmt png) -> color_type=6
#   2. Transparent WebM VP9 (render.sh --codec vp9 --transparent) -> yuva420p
#   3. Transparent MOV ProRes 4444 (render.sh --codec prores --transparent) -> yuva444p10le
# Checks corner pixel alpha == 0 and foreground center pixel alpha == 255 in every output.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

if [[ -d "$HOME/.blood/bin" ]]; then
    export PATH="$HOME/.blood/bin:$PATH"
fi

if [[ ! -x "$REPO_ROOT/engine-bin" ]]; then
    echo "error: engine-bin missing or not executable" >&2
    exit 1
fi
for TOOL in python3 ffmpeg ffprobe; do
    if ! command -v "$TOOL" >/dev/null 2>&1; then
        echo "error: $TOOL not found" >&2
        exit 1
    fi
done

TMP_DIR="$(mktemp -d)"
cleanup() {
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

CFG="$TMP_DIR/alpha_scene.json"
cat > "$CFG" <<'JSON'
{
  "style": "neon",
  "transparent": true,
  "width": 320,
  "height": 180,
  "fps_num": 30,
  "fps_den": 1,
  "fade_in_ms": 0,
  "fade_out_ms": 0,
  "audio_enabled": false,
  "captions_burn_in": false,
  "layers": [
    { "kind": "rect", "from": 0, "duration": 6, "x": 110, "y": 40, "w": 100, "h": 100, "color_hex": "#38bdf8", "anim": "none" }
  ]
}
JSON

check_rgba_pixels() {
    local label="$1"
    local rgba_path="$2"
    python3 - "$label" "$rgba_path" <<'PY'
import pathlib, sys
label, path = sys.argv[1], pathlib.Path(sys.argv[2])
raw = path.read_bytes()
w, h = 320, 180
frame_bytes = w * h * 4
assert len(raw) >= frame_bytes and len(raw) % frame_bytes == 0, (label, len(raw))
nframes = len(raw) // frame_bytes
def px(fi, x, y):
    o = fi * frame_bytes + (y * w + x) * 4
    return (raw[o], raw[o + 1], raw[o + 2], raw[o + 3])
for fi in (0, nframes - 1):
    corner = px(fi, 4, 4)
    center = px(fi, w // 2, h // 2)
    assert corner[3] == 0, f"{label} frame {fi}: expected corner alpha=0, got {corner}"
    assert center[3] == 255, f"{label} frame {fi}: expected center alpha=255, got {center}"
print(f"  {label}: {nframes} frame(s), corner={px(0, 4, 4)} center={px(0, w // 2, h // 2)} OK")
PY
}

echo "[1/3] Testing pure-Blood RGBA PNG sequence (--transparent --export-seq --seq-fmt png)..."
PNG_DIR="$TMP_DIR/png_seq"
./engine-bin --config "$CFG" --transparent --export-seq "$PNG_DIR" --seq-fmt png --range 0:6:1 >/dev/null
python3 - "$PNG_DIR" <<'PY'
import pathlib, struct, sys
d = pathlib.Path(sys.argv[1])
files = sorted(d.glob("frame_*.png"))
assert len(files) == 6, len(files)
for f in files:
    b = f.read_bytes()
    assert b[:8] == b"\x89PNG\r\n\x1a\n", f
    w, h, bit_depth, color_type = struct.unpack(">IIBB", b[16:26])
    assert (w, h) == (320, 180), (f, w, h)
    assert bit_depth == 8 and color_type == 6, f"{f}: expected 8-bit RGBA (color_type=6), got bit_depth={bit_depth} color_type={color_type}"
print(f"  pure-Blood PNG IHDR OK: 6/6 files 320x180 8-bit RGBA (color_type=6)")
PY
PNG_RGBA="$TMP_DIR/png.rgba"
ffmpeg -v error -i "$PNG_DIR/frame_000001.png" -f rawvideo -pix_fmt rgba "$PNG_RGBA"
check_rgba_pixels "pure-Blood PNG" "$PNG_RGBA"

echo "[2/3] Testing render.sh transparent WebM VP9 (yuva420p)..."
OUT_WEBM="$TMP_DIR/alpha.webm"
BLOOD_VIDEO_SKIP_BUILD=1 bash render.sh "$OUT_WEBM" "$CFG" --codec vp9 --transparent >/dev/null
PROBE_WEBM="$TMP_DIR/webm.json"
# ffprobe reports WebM alpha via tags.alpha_mode=1; ffmpeg -c:v libvpx-vp9 decodes the yuva420p plane.
ffprobe -v error -print_format json -show_streams "$OUT_WEBM" > "$PROBE_WEBM"
python3 - "$PROBE_WEBM" <<'PY'
import json, sys
p = json.load(open(sys.argv[1]))
vs = [s for s in p["streams"] if s.get("codec_type") == "video"]
assert len(vs) == 1, p
v = vs[0]
assert v["codec_name"] == "vp9", v
assert v.get("tags", {}).get("alpha_mode") == "1", v
print(f"  ffprobe WebM OK: codec={v['codec_name']} alpha_mode=1 {v['width']}x{v['height']}")
PY
WEBM_INFO="$(ffmpeg -v info -c:v libvpx-vp9 -i "$OUT_WEBM" -frames:v 1 -f null - 2>&1)"
grep -q 'yuva420p' <<< "$WEBM_INFO" || { echo "error: expected yuva420p from libvpx-vp9 decoder:" >&2; echo "$WEBM_INFO" >&2; exit 1; }
echo "  libvpx-vp9 decoder stream confirmed: yuva420p"
WEBM_RGBA="$TMP_DIR/webm.rgba"
ffmpeg -v error -c:v libvpx-vp9 -i "$OUT_WEBM" -f rawvideo -pix_fmt rgba "$WEBM_RGBA"
check_rgba_pixels "WebM VP9 yuva420p" "$WEBM_RGBA"

echo "[3/3] Testing render.sh transparent MOV ProRes 4444 (yuva444p10le)..."
OUT_MOV="$TMP_DIR/alpha.mov"
BLOOD_VIDEO_SKIP_BUILD=1 bash render.sh "$OUT_MOV" "$CFG" --codec prores --transparent >/dev/null
PROBE_MOV="$TMP_DIR/mov.json"
ffprobe -v error -print_format json -show_streams "$OUT_MOV" > "$PROBE_MOV"
python3 - "$PROBE_MOV" <<'PY'
import json, sys
p = json.load(open(sys.argv[1]))
vs = [s for s in p["streams"] if s.get("codec_type") == "video"]
assert len(vs) == 1, p
v = vs[0]
assert v["codec_name"] == "prores", v
assert "4444" in str(v.get("profile", "")), v
assert v["pix_fmt"] in ("yuva444p10le", "yuva444p12le"), v
print(f"  ffprobe MOV OK: codec={v['codec_name']} profile={v.get('profile')} tag={v.get('codec_tag_string')} pix_fmt={v['pix_fmt']} {v['width']}x{v['height']}")
PY
MOV_RGBA="$TMP_DIR/mov.rgba"
ffmpeg -v error -i "$OUT_MOV" -f rawvideo -pix_fmt rgba "$MOV_RGBA"
check_rgba_pixels "MOV ProRes 4444" "$MOV_RGBA"

echo "PASS: all transparent alpha export tests passed!"
