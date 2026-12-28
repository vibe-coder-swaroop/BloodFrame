#!/usr/bin/env bash
# End-to-end test for pure-Blood zero-FFmpeg image sequence encoders (--export-seq / --seq-fmt).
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

# Shadow ffmpeg with a failing shim while running engine-bin to prove zero FFmpeg calls.
FAKE_BIN="$TMP_DIR/fakebin"
mkdir -p "$FAKE_BIN"
cat > "$FAKE_BIN/ffmpeg" <<'SH'
#!/usr/bin/env bash
echo "ERROR: engine-bin must not invoke ffmpeg during --export-seq!" >&2
exit 99
SH
chmod +x "$FAKE_BIN/ffmpeg"

CFG="$TMP_DIR/scene.json"
cat > "$CFG" <<'JSON'
{
  "style": "blueprint",
  "width": 160,
  "height": 90,
  "fps_num": 30,
  "fps_den": 1,
  "audio_enabled": false,
  "captions_burn_in": false,
  "layers": [
    { "kind": "aurora_bg", "from": 0, "duration": 10, "alpha": 180 },
    { "kind": "rect", "from": 0, "duration": 10, "x": 20, "y": 15, "w": 60, "h": 40, "color_hex": "#facc15" },
    { "kind": "rect", "from": 0, "duration": 10, "x": 70, "y": 35, "w": 55, "h": 35, "color_hex": "#f43f5e", "anim": "slide_up" }
  ]
}
JSON

echo "[1/5] Checking --help mentions --export-seq and --seq-fmt..."
HELP_OUT="$(./engine-bin --help)"
grep -q -- '--export-seq' <<< "$HELP_OUT"
grep -q -- '--seq-fmt' <<< "$HELP_OUT"

echo "[2/5] Checking invalid --seq-fmt and empty --export-seq fail cleanly..."
if ./engine-bin --config "$CFG" --export-seq "$TMP_DIR/bad" --seq-fmt avi --range 0:1:1 >/dev/null 2>&1; then
    echo "error: expected --seq-fmt avi to fail" >&2
    exit 1
fi
if ./engine-bin --config "$CFG" --export-seq "" --range 0:1:1 >/dev/null 2>&1; then
    echo "error: expected empty --export-seq to fail" >&2
    exit 1
fi

echo "[3/5] Exporting 3-frame sequences (png, bmp, ppm, qoi) with ffmpeg blocked..."
for FMT in png bmp ppm qoi; do
    OUT_DIR="$TMP_DIR/seq_${FMT}"
    MSG="$(PATH="$FAKE_BIN:$PATH" ./engine-bin --config "$CFG" --export-seq "$OUT_DIR" --seq-fmt "$FMT" --range 0:3:1)"
    echo "  $FMT: $MSG"
    [[ -f "$OUT_DIR/frame_000001.$FMT" ]] || { echo "error: missing frame_000001.$FMT" >&2; exit 1; }
    [[ -f "$OUT_DIR/frame_000002.$FMT" ]] || { echo "error: missing frame_000002.$FMT" >&2; exit 1; }
    [[ -f "$OUT_DIR/frame_000003.$FMT" ]] || { echo "error: missing frame_000003.$FMT" >&2; exit 1; }
    COUNT="$(find "$OUT_DIR" -maxdepth 1 -type f -name "frame_*.$FMT" | wc -l | tr -d ' ')"
    [[ "$COUNT" == "3" ]] || { echo "error: expected 3 $FMT frames, got $COUNT" >&2; exit 1; }
done

echo "[4/5] Validating magic bytes, dimensions (160x90), and optional ffprobe read-only..."
python3 - "$TMP_DIR" <<'PY'
import pathlib, struct, sys

root = pathlib.Path(sys.argv[1])
exp_w, exp_h = 160, 90

for fmt in ("png", "bmp", "ppm", "qoi"):
    seq_dir = root / f"seq_{fmt}"
    for idx in (1, 2, 3):
        p = seq_dir / f"frame_{idx:06d}.{fmt}"
        data = p.read_bytes()
        assert len(data) > 0, f"{p} is empty"
        if fmt == "png":
            assert data[:8] == b"\x89PNG\r\n\x1a\n", (p, data[:8])
            assert data[12:16] == b"IHDR", (p, data[12:16])
            w, h = struct.unpack(">II", data[16:24])
        elif fmt == "bmp":
            assert data[:2] == b"BM", (p, data[:2])
            w, h_raw = struct.unpack("<Ii", data[18:26])
            h = abs(h_raw)
        elif fmt == "ppm":
            assert data[:2] == b"P6", (p, data[:2])
            header_tokens = []
            pos = 0
            while len(header_tokens) < 4:
                while pos < len(data) and data[pos:pos + 1].isspace():
                    pos += 1
                if data[pos:pos + 1] == b"#":
                    while pos < len(data) and data[pos:pos + 1] != b"\n":
                        pos += 1
                    continue
                start = pos
                while pos < len(data) and not data[pos:pos + 1].isspace():
                    pos += 1
                header_tokens.append(data[start:pos].decode("ascii"))
            w, h, maxval = int(header_tokens[1]), int(header_tokens[2]), int(header_tokens[3])
            assert maxval == 255, maxval
        elif fmt == "qoi":
            assert data[:4] == b"qoif", (p, data[:4])
            w, h = struct.unpack(">II", data[4:12])
        assert (w, h) == (exp_w, exp_h), f"{p}: got {w}x{h}, expected {exp_w}x{exp_h}"
    print(f"  verified {fmt}: 3/3 frames magic+dims={exp_w}x{exp_h} (frame_000001={len((seq_dir / f'frame_000001.{fmt}').read_bytes())}B)")
PY

if command -v ffprobe >/dev/null 2>&1; then
    for FMT in png bmp ppm qoi; do
        PROBE="$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 "$TMP_DIR/seq_${FMT}/frame_000001.$FMT")"
        [[ "$PROBE" == "160,90" ]] || { echo "error: ffprobe $FMT returned '$PROBE'" >&2; exit 1; }
    done
    echo "  ffprobe read-only check OK for png, bmp, ppm, qoi (160,90)"
fi

echo "[5/5] Checking single-frame --frame 2 --export-seq..."
SINGLE_DIR="$TMP_DIR/single"
PATH="$FAKE_BIN:$PATH" ./engine-bin --config "$CFG" --frame 2 --export-seq "$SINGLE_DIR" --seq-fmt png >/dev/null
[[ -f "$SINGLE_DIR/frame_000001.png" ]] || { echo "error: missing single exported frame" >&2; exit 1; }
SINGLE_COUNT="$(find "$SINGLE_DIR" -maxdepth 1 -type f | wc -l | tr -d ' ')"
[[ "$SINGLE_COUNT" == "1" ]] || { echo "error: expected 1 frame, got $SINGLE_COUNT" >&2; exit 1; }

echo "PASS: all pure-Blood encoder tests passed!"
