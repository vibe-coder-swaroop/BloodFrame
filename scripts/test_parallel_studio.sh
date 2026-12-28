#!/usr/bin/env bash
# End-to-end tests for scripts/render_parallel.sh and tools/studio_player.py.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "$REPO_ROOT"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/blood_phase5_test.XXXXXX")"
cleanup() {
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

echo "=== 1. Syntax & --help checks ==="
bash -n scripts/render_parallel.sh
bash -n scripts/test_parallel_studio.sh
PYTHONPYCACHEPREFIX="${TMP_DIR}/pycache" python3 -m py_compile tools/studio_player.py
bash scripts/render_parallel.sh --help | grep -q -- "--cache-dir"
python3 tools/studio_player.py --help | grep -q -- "--video"

echo "=== 2. Argument validation checks ==="
if bash scripts/render_parallel.sh --config "$TMP_DIR/missing.json" --out "$TMP_DIR/x.mp4" >/dev/null 2>&1; then
    echo "FAIL: expected failure for missing config" >&2; exit 1
fi
if bash scripts/render_parallel.sh --config templates/quote.json --out "$TMP_DIR/x.mp4" --workers 0 >/dev/null 2>&1; then
    echo "FAIL: expected failure for --workers 0" >&2; exit 1
fi

echo "=== 3. Prepare 1-second 320x180 test configs ==="
python3 - "$TMP_DIR" <<'PY'
import json, os, sys
tmp = sys.argv[1]
with open("templates/quote.json", "r", encoding="utf-8") as f:
    cfg = json.load(f)

cfg["width"] = 320
cfg["height"] = 180
cfg["fps_num"] = 30
cfg["fps_den"] = 1
cfg["audio_enabled"] = False
cfg["captions"] = [
    {"start_ms": 0, "end_ms": 500, "text": "Phase 5 Parallel"},
    {"start_ms": 501, "end_ms": 1000, "text": "Studio Player", "text_alt": "स्टूडियो प्लेयर"},
]
for layer in cfg["layers"]:
    layer["from"] = 0
    layer["duration"] = 30
    if "x" in layer:
        layer["x"] = int(round(layer["x"] * 0.25))
    if "y" in layer:
        layer["y"] = int(round(layer["y"] * 0.25))
    if "max_width" in layer:
        layer["max_width"] = int(round(layer["max_width"] * 0.25))
    if "size" in layer:
        layer["size"] = max(12, int(round(layer["size"] * 0.35)))

with open(os.path.join(tmp, "quote_1s.json"), "w", encoding="utf-8") as f:
    json.dump(cfg, f, indent=2)

# Second config with audio enabled to verify loudnorm AAC muxing.
cfg_audio = dict(cfg)
cfg_audio["audio_enabled"] = True
cfg_audio["audio_bed"] = True
cfg_audio["audio_bed_db"] = -20.0
cfg_audio["audio_target_lufs"] = -14.0
with open(os.path.join(tmp, "quote_1s_audio.json"), "w", encoding="utf-8") as f:
    json.dump(cfg_audio, f, indent=2)
PY

CACHE_DIR="${TMP_DIR}/cache"
OUT1="${TMP_DIR}/out1.mp4"
OUT2="${TMP_DIR}/out2.mp4"
OUT_AUD="${TMP_DIR}/out_audio.mp4"
OUT_MUTE="${TMP_DIR}/out_muted.mp4"

echo "=== 4. Parallel render Run 1 (cold cache, 2 workers) ==="
RUN1_LOG="${TMP_DIR}/run1.log"
bash scripts/render_parallel.sh \
    --config "${TMP_DIR}/quote_1s.json" \
    --out "$OUT1" \
    --workers 2 \
    --cache-dir "$CACHE_DIR" \
    --crf 20 \
    --preset veryfast >"$RUN1_LOG" 2>&1
cat "$RUN1_LOG"
grep -q "hits=0, misses=2" "$RUN1_LOG"

echo "=== 5. Parallel render Run 2 (warm cache, expect 2/2 hits) ==="
RUN2_LOG="${TMP_DIR}/run2.log"
bash scripts/render_parallel.sh \
    --config "${TMP_DIR}/quote_1s.json" \
    --out "$OUT2" \
    --workers 2 \
    --cache-dir "$CACHE_DIR" \
    --crf 20 \
    --preset veryfast >"$RUN2_LOG" 2>&1
cat "$RUN2_LOG"
grep -q "hits=2, misses=0" "$RUN2_LOG"

echo "=== 6. Audio muxing (loudnorm AAC) + --muted check ==="
bash scripts/render_parallel.sh \
    --config "${TMP_DIR}/quote_1s_audio.json" \
    --out "$OUT_AUD" \
    --workers 2 \
    --cache-dir "$CACHE_DIR" \
    --crf 20 \
    --preset veryfast
bash scripts/render_parallel.sh \
    --config "${TMP_DIR}/quote_1s_audio.json" \
    --out "$OUT_MUTE" \
    --workers 2 \
    --cache-dir "$CACHE_DIR" \
    --crf 20 \
    --preset veryfast \
    --muted

python3 - "$OUT1" "$OUT2" "$OUT_AUD" "$OUT_MUTE" <<'PY'
import json, subprocess, sys

def probe(path):
    raw = subprocess.check_output(
        ["ffprobe", "-v", "error", "-print_format", "json", "-show_streams", "-show_format", path],
        text=True,
    )
    return json.loads(raw)

for path, expect_audio in [
    (sys.argv[1], False),
    (sys.argv[2], False),
    (sys.argv[3], True),
    (sys.argv[4], False),
]:
    info = probe(path)
    vs = [s for s in info["streams"] if s["codec_type"] == "video"]
    as_ = [s for s in info["streams"] if s["codec_type"] == "audio"]
    assert len(vs) == 1, f"{path}: missing video stream"
    v = vs[0]
    assert v["codec_name"] == "h264", f"{path}: codec={v['codec_name']}"
    assert v["pix_fmt"] == "yuv420p", f"{path}: pix_fmt={v['pix_fmt']}"
    assert v["color_range"] == "tv", f"{path}: color_range={v.get('color_range')}"
    assert v["color_space"] == "bt709", f"{path}: color_space={v.get('color_space')}"
    assert int(v["width"]) == 320 and int(v["height"]) == 180, f"{path}: bad size"
    assert int(v["nb_frames"]) == 30, f"{path}: nb_frames={v['nb_frames']}"
    if expect_audio:
        assert len(as_) == 1 and as_[0]["codec_name"] == "aac", f"{path}: expected AAC audio"
    else:
        assert len(as_) == 0, f"{path}: expected no audio stream"
print("ffprobe checks passed for all 4 rendered MP4s")
PY

echo "=== 7. Studio Player generation (MP4 mode + engine-bin --range mode) ==="
HTML_VIDEO="${TMP_DIR}/studio_video.html"
HTML_FRAMES="${TMP_DIR}/studio_frames.html"

python3 tools/studio_player.py \
    --config "${TMP_DIR}/quote_1s.json" \
    --video "$OUT1" \
    --out "$HTML_VIDEO" \
    --title "Phase 5 MP4 Test"

python3 tools/studio_player.py \
    --config "${TMP_DIR}/quote_1s.json" \
    --out "$HTML_FRAMES" \
    --max-frames 6 \
    --title "Phase 5 Frames Test"

python3 - "$HTML_VIDEO" "$HTML_FRAMES" <<'PY'
import glob, json, re, sys
from html.parser import HTMLParser

expected_styles = len(glob.glob("styles/*/style.json"))

class TagValidator(HTMLParser):
    VOID = {"meta", "link", "input", "br", "hr", "img", "source"}
    def __init__(self):
        super().__init__()
        self.stack = []
        self.errors = []
        self.in_data_script = False
        self.data_chunks = []

    def handle_starttag(self, tag, attrs):
        t = tag.lower()
        attr_map = dict(attrs)
        if t == "script" and attr_map.get("id") == "studio-data":
            self.in_data_script = True
        if t not in self.VOID:
            self.stack.append(t)

    def handle_endtag(self, tag):
        t = tag.lower()
        if t == "script" and self.in_data_script:
            self.in_data_script = False
        if t in self.VOID:
            return
        if not self.stack or self.stack[-1] != t:
            self.errors.append(f"mismatched </{t}>, stack={self.stack[-4:]}")
        else:
            self.stack.pop()

    def handle_data(self, data):
        if self.in_data_script:
            self.data_chunks.append(data)

for path, expect_mode in [(sys.argv[1], "video"), (sys.argv[2], "frames")]:
    text = open(path, "r", encoding="utf-8").read()
    assert text.startswith("<!doctype html>"), f"{path}: missing doctype"
    for marker in [
        "prefers-color-scheme",
        'id="scrubber"',
        'id="playBtn"',
        'id="speedSel"',
        'value="0.25"',
        'value="2"',
        'data-tab="layers"',
        'data-tab="captions"',
        'data-tab="styles"',
    ]:
        assert marker in text, f"{path}: missing marker {marker}"
    parser = TagValidator()
    parser.feed(text)
    parser.close()
    assert not parser.errors, f"{path}: HTML errors: {parser.errors}"
    assert not parser.stack, f"{path}: unclosed tags: {parser.stack}"
    payload = json.loads("".join(parser.data_chunks))
    assert payload["mode"] == expect_mode, f"{path}: mode={payload['mode']} != {expect_mode}"
    assert len(payload["styles"]) == expected_styles, (
        f"{path}: expected {expected_styles} styles, got {len(payload['styles'])}"
    )
    assert len(payload["captions"]) == 2, f"{path}: expected 2 captions"
    assert len(payload["layers"]) == 3, f"{path}: expected 3 layers"
    if expect_mode == "video":
        assert payload["video_src"].startswith("data:video/mp4;base64,"), f"{path}: MP4 not embedded"
    else:
        assert len(payload["frames"]) >= 1, f"{path}: no preview frames embedded"
        assert payload["frames"][0]["src"].startswith("data:image/jpeg;base64,"), f"{path}: frame not JPEG data URI"
    print(f"OK: {path} (mode={expect_mode}, styles={len(payload['styles'])}, bytes={len(text)})")
PY

echo "=== ALL PHASE 5 TESTS PASSED ==="
