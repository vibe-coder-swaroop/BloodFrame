#!/usr/bin/env bash
# End-to-end test for Wave 6A Phase 9 additions to scripts/render_parallel.sh:
#   - --full bypasses warm segment cache (hits=0, byte-identical decoded RGB24 SHA-256)
#   - --batch-json + --out-pattern '{name}.mp4' renders multiple rows cleanly
#   - path traversal ('../evil', 'a/b') and duplicate outputs are rejected cleanly
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

for TOOL in ffmpeg ffprobe sha256sum python3; do
    if ! command -v "$TOOL" >/dev/null 2>&1; then
        echo "error: required tool '$TOOL' not found" >&2
        exit 1
    fi
done

TMP_DIR="$(mktemp -d)"
cleanup() {
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

CFG="$TMP_DIR/scene.json"
cat > "$CFG" <<'JSON'
{
  "style": "blueprint",
  "width": 320,
  "height": 180,
  "fps_num": 30,
  "fps_den": 1,
  "audio_enabled": false,
  "captions_burn_in": false,
  "props": [
    { "key": "title", "value": "DEFAULT" }
  ],
  "layers": [
    { "kind": "aurora_bg", "from": 0, "duration": 15, "alpha": 160 },
    { "kind": "badge", "from": 0, "duration": 15, "x": 160, "y": 54, "align": "center", "title": "{{title}}" },
    { "kind": "rich_text", "from": 0, "duration": 15, "x": 160, "y": 110, "align": "center", "max_width": 280, "title": "Phase 9 Test", "size": 22 }
  ]
}
JSON

echo "[1/5] Checking --help lists Phase 9 flags..."
HELP_OUT="$(bash scripts/render_parallel.sh --help)"
for FLAG in --full --resolution --fps --frame-cache --batch-json --out-pattern; do
    grep -q -- "$FLAG" <<< "$HELP_OUT" || { echo "error: missing $FLAG in --help" >&2; exit 1; }
done

echo "[2/5] Testing --full bypasses warm cache with identical RGB24 output..."
CACHE_DIR="$TMP_DIR/cache"
COLD_OUT="$TMP_DIR/cold.mp4"
WARM_OUT="$TMP_DIR/warm.mp4"
FULL_OUT="$TMP_DIR/full.mp4"

COLD_LOG="$(bash scripts/render_parallel.sh --config "$CFG" --out "$COLD_OUT" --workers 2 --cache-dir "$CACHE_DIR" --muted)"
echo "  cold: $COLD_LOG"
grep -q 'hits=0, misses=2' <<< "$COLD_LOG"

WARM_LOG="$(bash scripts/render_parallel.sh --config "$CFG" --out "$WARM_OUT" --workers 2 --cache-dir "$CACHE_DIR" --muted)"
echo "  warm: $WARM_LOG"
grep -q 'hits=2, misses=0' <<< "$WARM_LOG"

FULL_LOG="$(bash scripts/render_parallel.sh --config "$CFG" --out "$FULL_OUT" --workers 2 --cache-dir "$CACHE_DIR" --full --muted)"
echo "  full: $FULL_LOG"
grep -q 'hits=0, misses=2' <<< "$FULL_LOG"

SHA_WARM="$(ffmpeg -v error -i "$WARM_OUT" -f rawvideo -pix_fmt rgb24 - | sha256sum | awk '{print $1}')"
SHA_FULL="$(ffmpeg -v error -i "$FULL_OUT" -f rawvideo -pix_fmt rgb24 - | sha256sum | awk '{print $1}')"
[[ "$SHA_WARM" == "$SHA_FULL" ]] || { echo "error: RGB24 mismatch warm=$SHA_WARM full=$SHA_FULL" >&2; exit 1; }
echo "  RGB24 SHA-256 match: $SHA_FULL"

echo "[3/5] Testing --batch-json + --out-pattern on 2 rows (320x180, 0.5s, muted)..."
ROWS="$TMP_DIR/rows.json"
cat > "$ROWS" <<'JSON'
[
  { "name": "alpha", "title": "ALPHA ROW" },
  { "name": "beta",  "title": "BETA ROW" }
]
JSON
BATCH_OUT_DIR="$TMP_DIR/batch_out"
BATCH_LOG="$(bash scripts/render_parallel.sh --config "$CFG" --batch-json "$ROWS" --out-pattern "$BATCH_OUT_DIR/{name}.mp4" --workers 2 --muted)"
echo "  $BATCH_LOG"
grep -q 'rendered 2 video(s)' <<< "$BATCH_LOG"
[[ -s "$BATCH_OUT_DIR/alpha.mp4" && -s "$BATCH_OUT_DIR/beta.mp4" ]] || { echo "error: missing batch outputs" >&2; exit 1; }

SHA_A="$(ffmpeg -v error -i "$BATCH_OUT_DIR/alpha.mp4" -f rawvideo -pix_fmt rgb24 - | sha256sum | awk '{print $1}')"
SHA_B="$(ffmpeg -v error -i "$BATCH_OUT_DIR/beta.mp4" -f rawvideo -pix_fmt rgb24 - | sha256sum | awk '{print $1}')"
[[ "$SHA_A" != "$SHA_B" ]] || { echo "error: expected distinct renders for alpha vs beta rows" >&2; exit 1; }
echo "  alpha != beta confirmed (alpha=${SHA_A:0:12}, beta=${SHA_B:0:12})"

echo "[4/5] Testing path traversal and duplicate rejections in --batch-json..."
EVIL_ROWS="$TMP_DIR/evil.json"
cat > "$EVIL_ROWS" <<'JSON'
[
  { "name": "../evil", "title": "NOPE" }
]
JSON
if bash scripts/render_parallel.sh --config "$CFG" --batch-json "$EVIL_ROWS" --out-pattern "$BATCH_OUT_DIR/{name}.mp4" --muted >/dev/null 2>&1; then
    echo "error: expected ../evil path traversal to be rejected" >&2
    exit 1
fi
[[ ! -e "$TMP_DIR/evil.mp4" ]] || { echo "error: traversal wrote evil.mp4!" >&2; exit 1; }

SLASH_ROWS="$TMP_DIR/slash.json"
cat > "$SLASH_ROWS" <<'JSON'
[
  { "name": "sub/evil", "title": "NOPE" }
]
JSON
if bash scripts/render_parallel.sh --config "$CFG" --batch-json "$SLASH_ROWS" --out-pattern "$BATCH_OUT_DIR/{name}.mp4" --muted >/dev/null 2>&1; then
    echo "error: expected sub/evil to be rejected" >&2
    exit 1
fi

DUP_ROWS="$TMP_DIR/dup.json"
cat > "$DUP_ROWS" <<'JSON'
[
  { "name": "same", "title": "ONE" },
  { "name": "same", "title": "TWO" }
]
JSON
if bash scripts/render_parallel.sh --config "$CFG" --batch-json "$DUP_ROWS" --out-pattern "$BATCH_OUT_DIR/{name}.mp4" --muted >/dev/null 2>&1; then
    echo "error: expected duplicate output path to be rejected" >&2
    exit 1
fi
echo "  traversal (../evil, sub/evil) and duplicate rejections OK"

echo "[5/5] Testing invalid --resolution / --fps validation..."
if bash scripts/render_parallel.sh --config "$CFG" --out "$TMP_DIR/bad.mp4" --resolution bogus --muted >/dev/null 2>&1; then
    echo "error: expected invalid --resolution to fail" >&2
    exit 1
fi
if bash scripts/render_parallel.sh --config "$CFG" --out "$TMP_DIR/bad.mp4" --fps 0 --muted >/dev/null 2>&1; then
    echo "error: expected invalid --fps 0 to fail" >&2
    exit 1
fi
echo "  invalid --resolution / --fps rejections OK"

echo "PASS: all Phase 9 render_parallel tests passed!"
