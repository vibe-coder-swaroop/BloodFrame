#!/usr/bin/env bash
# End-to-end test for pure-Blood zero-FFmpeg --pure-mp4 draft H.264 MP4 export.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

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

# Shadow BOTH ffmpeg and ffprobe with failing shims to prove ZERO FFmpeg calls during --pure-mp4.
FAKE_BIN="$TMP_DIR/fakebin"
mkdir -p "$FAKE_BIN"
for TOOL in ffmpeg ffprobe; do
    cat > "$FAKE_BIN/$TOOL" <<SH
#!/usr/bin/env bash
echo "ERROR: engine-bin must not invoke $TOOL during --pure-mp4!" >&2
exit 99
SH
    chmod +x "$FAKE_BIN/$TOOL"
done

CFG="$TMP_DIR/scene.json"
cat > "$CFG" <<'JSON'
{
  "style": "blueprint",
  "width": 320,
  "height": 180,
  "fps_num": 30,
  "fps_den": 1,
  "fade_in_ms": 0,
  "fade_out_ms": 0,
  "audio_enabled": false,
  "captions_burn_in": false,
  "layers": [
    { "kind": "aurora_bg", "from": 0, "duration": 20, "alpha": 200 },
    { "kind": "sliding_card", "from": 0, "duration": 20, "x": 20, "y": 30, "to_x": 160, "to_y": 50, "w": 110, "h": 72, "title": "PURE MP4", "subtitle": "H.264" },
    { "kind": "badge", "from": 0, "duration": 20, "x": 160, "y": 24, "align": "center", "title": "ZERO FFMPEG" }
  ]
}
JSON

ODD_CFG="$TMP_DIR/odd.json"
cat > "$ODD_CFG" <<'JSON'
{
  "style": "blueprint",
  "width": 321,
  "height": 180,
  "fps_num": 30,
  "fps_den": 1,
  "audio_enabled": false,
  "layers": [
    { "kind": "aurora_bg", "from": 0, "duration": 10 }
  ]
}
JSON

echo "[1/6] Checking --help documents --pure-mp4 and --pure-qp..."
HELP_OUT="$(./engine-bin --help)"
grep -q -- '--pure-mp4' <<< "$HELP_OUT"
grep -q -- '--pure-qp' <<< "$HELP_OUT"
grep -qi 'draft H.264' <<< "$HELP_OUT"

echo "[2/6] Checking odd dimensions, invalid --pure-qp, and empty path fail cleanly..."
if PATH="$FAKE_BIN:$PATH" ./engine-bin --config "$ODD_CFG" --range 0:2:1 --pure-mp4 "$TMP_DIR/odd.mp4" >/dev/null 2>&1; then
    echo "error: expected odd width 321x180 to fail" >&2
    exit 1
fi
if PATH="$FAKE_BIN:$PATH" ./engine-bin --config "$CFG" --range 0:2:1 --pure-qp 99 --pure-mp4 "$TMP_DIR/badqp.mp4" >/dev/null 2>&1; then
    echo "error: expected --pure-qp 99 to fail" >&2
    exit 1
fi
if PATH="$FAKE_BIN:$PATH" ./engine-bin --config "$CFG" --range 0:2:1 --pure-mp4 "" >/dev/null 2>&1; then
    echo "error: expected empty --pure-mp4 path to fail" >&2
    exit 1
fi

echo "[3/6] Encoding 15-frame 320x180 MP4 with ffmpeg & ffprobe blocked..."
OUT_MP4="$TMP_DIR/sub/pure_out.mp4"
MSG="$(PATH="$FAKE_BIN:$PATH" ./engine-bin --config "$CFG" --range 0:15:1 --pure-mp4 "$OUT_MP4" --pure-qp 24)"
echo "  $MSG"
[[ -s "$OUT_MP4" ]] || { echo "error: output MP4 missing or empty" >&2; exit 1; }

echo "[4/6] Verifying MP4 box layout (ftyp -> moov -> mdat, +faststart)..."
python3 - "$OUT_MP4" <<'PY'
import pathlib, struct, sys

data = pathlib.Path(sys.argv[1]).read_bytes()
boxes = []
pos = 0
while pos + 8 <= len(data):
    sz, tag = struct.unpack(">I4s", data[pos:pos + 8])
    assert sz >= 8, (pos, sz, tag)
    boxes.append((tag.decode("ascii"), pos, sz))
    pos += sz
assert pos == len(data), f"trailing bytes: parsed={pos} total={len(data)}"
names = [b[0] for b in boxes]
assert "ftyp" in names and "moov" in names and "mdat" in names, boxes
assert names[0] == "ftyp", boxes
assert names.index("moov") < names.index("mdat"), f"moov must precede mdat for +faststart: {boxes}"
print(f"  boxes OK (+faststart): {boxes}, total={len(data)}B")
PY

echo "[5/6] Verifying stream metadata with real ffprobe + strict ffmpeg decode..."
PROBE_JSON="$TMP_DIR/probe.json"
ffprobe -v error -print_format json -show_format -show_streams "$OUT_MP4" > "$PROBE_JSON"
python3 - "$PROBE_JSON" <<'PY'
import json, sys
p = json.load(open(sys.argv[1]))
vstreams = [s for s in p["streams"] if s.get("codec_type") == "video"]
assert len(vstreams) == 1, p
v = vstreams[0]
assert v["codec_name"] == "h264", v
assert v["profile"] == "Constrained Baseline", v
assert v["pix_fmt"] == "yuv420p", v
assert v["color_range"] == "tv", v
assert v["color_space"] == "bt709", v
assert v["width"] == 320 and v["height"] == 180, v
assert str(v.get("nb_frames")) == "15", v
print(f"  ffprobe OK: {v['codec_name']} ({v['profile']}) {v['width']}x{v['height']} {v['pix_fmt']} {v['color_range']}/{v['color_space']} nb_frames={v['nb_frames']}")
PY

ffmpeg -v error -err_detect explode -i "$OUT_MP4" -f null -
echo "  strict decode (-err_detect explode) OK"

echo "[6/6] Verifying non-blank frames and motion across decoded pixels..."
RAW_DEC="$TMP_DIR/dec.rgb"
ffmpeg -v error -i "$OUT_MP4" -f rawvideo -pix_fmt rgb24 "$RAW_DEC"
python3 - "$RAW_DEC" <<'PY'
import pathlib, sys
raw = pathlib.Path(sys.argv[1]).read_bytes()
frame_sz = 320 * 180 * 3
assert len(raw) == 15 * frame_sz, (len(raw), 15 * frame_sz)
f0 = raw[:frame_sz]
f14 = raw[14 * frame_sz:]
mean_luma = sum(f0[::3]) / (320 * 180)
assert mean_luma > 5.0 and mean_luma < 250.0, mean_luma
diffs = sum(1 for a, b in zip(f0, f14) if abs(a - b) > 8)
assert diffs > 500, f"expected motion between frame 0 and frame 14, got {diffs} changed bytes"
print(f"  pixels OK: mean_r={mean_luma:.1f}, changed_bytes(f0->f14)={diffs}")
PY

echo "PASS: all pure-Blood MP4 tests passed!"
