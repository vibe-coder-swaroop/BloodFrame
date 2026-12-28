#!/usr/bin/env bash
# End-to-end test for 100% zero-FFmpeg MP4 with 48 kHz stereo AAC-LC audio (--pure-mp4)
# and zero-ffprobe MP4 header probing (--probe-mp4).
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

# Shadow BOTH ffmpeg and ffprobe with failing shims to prove ZERO calls during --pure-mp4 & --probe-mp4.
FAKE_BIN="$TMP_DIR/fakebin"
mkdir -p "$FAKE_BIN"
for TOOL in ffmpeg ffprobe; do
    cat > "$FAKE_BIN/$TOOL" <<SH
#!/usr/bin/env bash
echo "ERROR: engine-bin must not invoke $TOOL during --pure-mp4 / --probe-mp4!" >&2
exit 99
SH
    chmod +x "$FAKE_BIN/$TOOL"
done

CFG="$TMP_DIR/av_scene.json"
cat > "$CFG" <<'JSON'
{
  "style": "blueprint",
  "width": 320,
  "height": 180,
  "fps_num": 30,
  "fps_den": 1,
  "fade_in_ms": 0,
  "fade_out_ms": 0,
  "audio_enabled": true,
  "audio_bed": true,
  "audio_bed_db": -18.0,
  "captions_burn_in": false,
  "layers": [
    { "kind": "aurora_bg", "from": 0, "duration": 30, "alpha": 200 },
    { "kind": "sliding_card", "from": 0, "duration": 30, "x": 16, "y": 40, "to_x": 160, "to_y": 54, "w": 120, "h": 74, "title": "PURE A/V", "subtitle": "H.264 + AAC" },
    { "kind": "flash", "from": 15, "duration": 6 }
  ]
}
JSON

echo "[1/7] Checking --help documents --probe-mp4 and AAC-LC..."
HELP_OUT="$(./engine-bin --help)"
grep -q -- '--probe-mp4' <<< "$HELP_OUT"
grep -qi 'aac-lc' <<< "$HELP_OUT"

echo "[2/7] Rendering 30-frame (1.0s) 320x180 MP4 WITH audio (ffmpeg & ffprobe blocked)..."
OUT_AV="$TMP_DIR/pure_av.mp4"
MSG_AV="$(PATH="$FAKE_BIN:$PATH" ./engine-bin --config "$CFG" --pure-mp4 "$OUT_AV" --pure-qp 24)"
echo "  $MSG_AV"
grep -q 'video+aac-lc' <<< "$MSG_AV"
[[ -s "$OUT_AV" ]] || { echo "error: pure_av.mp4 missing or empty" >&2; exit 1; }

echo "[3/7] Rendering --muted --pure-mp4 (video-only, ffmpeg & ffprobe blocked)..."
OUT_MUTED="$TMP_DIR/pure_muted.mp4"
MSG_MUTED="$(PATH="$FAKE_BIN:$PATH" ./engine-bin --config "$CFG" --muted --pure-mp4 "$OUT_MUTED" --pure-qp 24)"
echo "  $MSG_MUTED"
grep -q 'video-only' <<< "$MSG_MUTED"
[[ -s "$OUT_MUTED" ]] || { echo "error: pure_muted.mp4 missing or empty" >&2; exit 1; }

echo "[4/7] Verifying +faststart box layout (ftyp -> moov -> mdat)..."
python3 - "$OUT_AV" <<'PY'
import pathlib, struct, sys
data = pathlib.Path(sys.argv[1]).read_bytes()
boxes, pos = [], 0
while pos + 8 <= len(data):
    sz, tag = struct.unpack(">I4s", data[pos:pos + 8])
    assert sz >= 8, (pos, sz, tag)
    boxes.append((tag.decode("ascii"), pos, sz))
    pos += sz
assert pos == len(data), (pos, len(data))
names = [b[0] for b in boxes]
assert names[0] == "ftyp" and "moov" in names and "mdat" in names, boxes
assert names.index("moov") < names.index("mdat"), boxes
print(f"  boxes OK (+faststart): {boxes}, total={len(data)}B")
PY

echo "[5/7] Verifying streams with real ffprobe + strict ffmpeg decode..."
PROBE_AV="$TMP_DIR/probe_av.json"
ffprobe -v error -print_format json -show_format -show_streams "$OUT_AV" > "$PROBE_AV"
python3 - "$PROBE_AV" <<'PY'
import json, sys
p = json.load(open(sys.argv[1]))
vs = [s for s in p["streams"] if s.get("codec_type") == "video"]
aus = [s for s in p["streams"] if s.get("codec_type") == "audio"]
assert len(vs) == 1 and len(aus) == 1, p["streams"]
v, a = vs[0], aus[0]
assert v["codec_name"] == "h264" and v["profile"] == "Constrained Baseline", v
assert v["width"] == 320 and v["height"] == 180 and v["pix_fmt"] == "yuv420p", v
assert v["color_range"] == "tv" and v["color_space"] == "bt709", v
assert str(v.get("nb_frames")) == "30", v
assert a["codec_name"] == "aac", a
assert str(a["sample_rate"]) == "48000", a
assert a["channels"] == 2, a
dur = float(a.get("duration") or p["format"]["duration"])
assert 0.85 <= dur <= 1.25, dur
print(f"  ffprobe A/V OK: video={v['codec_name']} {v['width']}x{v['height']} nb={v['nb_frames']}, audio={a['codec_name']} {a['sample_rate']}Hz ch={a['channels']} dur={dur:.3f}s")
PY

ffmpeg -v error -err_detect explode -i "$OUT_AV" -f null -
echo "  strict decode (-err_detect explode) on BOTH video + audio OK"

PROBE_MUTED="$TMP_DIR/probe_muted.json"
ffprobe -v error -print_format json -show_streams "$OUT_MUTED" > "$PROBE_MUTED"
python3 - "$PROBE_MUTED" <<'PY'
import json, sys
p = json.load(open(sys.argv[1]))
vs = [s for s in p["streams"] if s.get("codec_type") == "video"]
aus = [s for s in p["streams"] if s.get("codec_type") == "audio"]
assert len(vs) == 1 and len(aus) == 0, p["streams"]
print("  --muted OK: 1 video stream, 0 audio streams")
PY

echo "[6/7] Verifying decoded audio is non-silent and non-clipping..."
RAW_PCM="$TMP_DIR/audio.f32"
ffmpeg -v error -i "$OUT_AV" -vn -f f32le -acodec pcm_f32le -ac 2 -ar 48000 "$RAW_PCM"
python3 - "$RAW_PCM" <<'PY'
import math, pathlib, struct, sys
raw = pathlib.Path(sys.argv[1]).read_bytes()
assert len(raw) >= 48000 * 2 * 4 * 0.8, len(raw)
vals = struct.unpack(f"<{len(raw) // 4}f", raw)
peak = max(abs(x) for x in vals)
rms = math.sqrt(sum(x * x for x in vals) / len(vals))
assert rms > 0.005, f"audio looks silent: rms={rms:.6f}, peak={peak:.6f}"
assert peak < 0.999, f"audio clipped: peak={peak:.6f}"
print(f"  audio OK: samples={len(vals) // 2}, rms={rms:.4f}, peak={peak:.4f}")
PY

echo "[7/7] Verifying --probe-mp4 matches real ffprobe (ffprobe & ffmpeg blocked)..."
PURE_PROBE="$TMP_DIR/pure_probe.json"
PATH="$FAKE_BIN:$PATH" ./engine-bin --probe-mp4 "$OUT_AV" > "$PURE_PROBE"
python3 - "$PURE_PROBE" "$PROBE_AV" <<'PY'
import json, sys
pp = json.load(open(sys.argv[1]))
fp = json.load(open(sys.argv[2]))
fv = [s for s in fp["streams"] if s.get("codec_type") == "video"][0]
assert pp["ok"] is True, pp
assert pp["codec_name"] == fv["codec_name"] == "h264", (pp, fv)
assert pp["width"] == fv["width"] == 320, (pp, fv)
assert pp["height"] == fv["height"] == 180, (pp, fv)
assert pp["pix_fmt"] == fv["pix_fmt"] == "yuv420p", (pp, fv)
d_pure = float(pp["duration"])
d_ff = float(fv["duration"])
assert abs(d_pure - d_ff) < 0.05, (d_pure, d_ff)
print(f"  --probe-mp4 OK: {pp['codec_name']} {pp['width']}x{pp['height']} {pp['pix_fmt']} dur={d_pure:.3f}s (ffprobe={d_ff:.3f}s)")
PY

if PATH="$FAKE_BIN:$PATH" ./engine-bin --probe-mp4 "$TMP_DIR/missing.mp4" >/dev/null 2>&1; then
    echo "error: expected --probe-mp4 missing.mp4 to fail" >&2
    exit 1
fi
printf 'not an mp4 file\n' > "$TMP_DIR/corrupt.mp4"
if PATH="$FAKE_BIN:$PATH" ./engine-bin --probe-mp4 "$TMP_DIR/corrupt.mp4" >/dev/null 2>&1; then
    echo "error: expected --probe-mp4 corrupt.mp4 to fail" >&2
    exit 1
fi
echo "  --probe-mp4 missing & corrupt rejections OK"

echo "PASS: all pure-Blood MP4 + AAC-LC + mp4_probe tests passed!"
