#!/usr/bin/env bash
# Determinism verifier for blood-video-engine, modeled on bloodmotion's
# tools/twice (worker-count invariance) and tools/steady (cache-vs-fresh invariance).
#
# Renders a tiny 320x180 1-second muted config via scripts/render_parallel.sh using
# lossless H.264 (--crf 0 --preset ultrafast) so chunk GOP boundaries cannot introduce
# lossy quantization drift, then asserts exact decoded rawvideo RGB24 byte count and
# SHA-256 equality across:
#   1. --workers 1 vs --workers 3 (uncached fresh renders)
#   2. --workers 2 cold cache (hits=0, misses=2) vs --workers 2 warm cache (hits=2, misses=0)
#   3. Cached renders vs uncached --workers 1 and --workers 3 references
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "$REPO_ROOT"

if [[ ! -x ./engine-bin ]]; then
    echo "error: ./engine-bin not found or not executable" >&2
    exit 1
fi
for tool in ffmpeg ffprobe python3; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "error: required tool not found in PATH: $tool" >&2
        exit 1
    fi
done

hash_stdin() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum | awk '{print $1}'
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 | awk '{print $1}'
    else
        echo "error: sha256sum or shasum is required" >&2
        exit 1
    fi
}

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/blood-determinism.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

CFG="${TMP_DIR}/det_1s.json"
WIDTH=320
HEIGHT=180
FRAMES=30
EXPECTED_BYTES=$(( WIDTH * HEIGHT * 3 * FRAMES ))

python3 - "$CFG" "$WIDTH" "$HEIGHT" "$FRAMES" <<'PY'
import json, sys

out_path, w, h, frames = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
with open("templates/quote.json", "r", encoding="utf-8") as fh:
    cfg = json.load(fh)

cfg["width"] = w
cfg["height"] = h
cfg["fps_num"] = 30
cfg["fps_den"] = 1
cfg["audio_enabled"] = False
cfg["captions_burn_in"] = False
for layer in cfg["layers"]:
    layer["from"] = 0
    layer["duration"] = frames
    if "x" in layer:
        layer["x"] = int(round(layer["x"] * 0.25))
    if "y" in layer:
        layer["y"] = int(round(layer["y"] * 0.25))
    if "max_width" in layer:
        layer["max_width"] = int(round(layer["max_width"] * 0.25))
    if "size" in layer:
        layer["size"] = max(12, int(round(layer["size"] * 0.35)))

with open(out_path, "w", encoding="utf-8") as fh:
    json.dump(cfg, fh, indent=2)
PY

decoded_rgb_info() {
    local mp4="$1"
    local raw_file="${TMP_DIR}/decoded.rgb"
    ffmpeg -nostdin -v error -y -i "$mp4" -f rawvideo -pix_fmt rgb24 "$raw_file"
    local bytes
    bytes="$(wc -c < "$raw_file" | tr -d ' ')"
    local digest
    digest="$(hash_stdin < "$raw_file")"
    rm -f "$raw_file"
    printf '%s %s\n' "$bytes" "$digest"
}

report_diff_frames() {
    local a="$1"
    local b="$2"
    local psnr_log="${TMP_DIR}/psnr.txt"
    rm -f "$psnr_log"
    ffmpeg -nostdin -v error -i "$a" -i "$b" -lavfi "[0:v][1:v]psnr=f=${psnr_log}" -f null - 2>/dev/null || true
    if [[ -s "$psnr_log" ]]; then
        awk '
            {
                split($1, f, ":");
                for (i = 1; i <= NF; i++) {
                    if ($i ~ /^psnr_avg:/) {
                        split($i, p, ":");
                        total++;
                        if (p[2] != "inf") {
                            bad++;
                            if (bad <= 20) s = s " " (f[2] - 1) ":" p[2];
                        }
                    }
                }
            }
            END { print "PSNR diff: " (bad + 0) " of " (total + 0) " frames differ" s }
        ' "$psnr_log" >&2
    fi
}

assert_rgb_match() {
    local label="$1"
    local mp4_a="$2"
    local info_a="$3"
    local mp4_b="$4"
    local info_b="$5"
    local bytes_a sha_a bytes_b sha_b
    read -r bytes_a sha_a <<< "$info_a"
    read -r bytes_b sha_b <<< "$info_b"
    if [[ "$bytes_a" -ne "$EXPECTED_BYTES" || "$bytes_b" -ne "$EXPECTED_BYTES" ]]; then
        echo "FAIL: ${label} unexpected RGB24 byte count (expected=${EXPECTED_BYTES}, a=${bytes_a}, b=${bytes_b})" >&2
        exit 1
    fi
    if [[ "$sha_a" != "$sha_b" ]]; then
        echo "FAIL: ${label} decoded RGB24 SHA-256 mismatch (a=${sha_a}, b=${sha_b})" >&2
        report_diff_frames "$mp4_a" "$mp4_b"
        exit 1
    fi
    echo "OK: ${label} (bytes=${bytes_a}, sha256=${sha_a:0:16}...)"
}

W1_MP4="${TMP_DIR}/w1.mp4"
W3_MP4="${TMP_DIR}/w3.mp4"
COLD_MP4="${TMP_DIR}/cold.mp4"
WARM_MP4="${TMP_DIR}/warm.mp4"
CACHE_DIR="${TMP_DIR}/cache"
COLD_LOG="${TMP_DIR}/cold.log"
WARM_LOG="${TMP_DIR}/warm.log"

echo "=== 1. Worker-count invariance (twice: --workers 1 vs --workers 3, crf=0) ==="
bash scripts/render_parallel.sh --config "$CFG" --out "$W1_MP4" --workers 1 --crf 0 --preset ultrafast --muted >"${TMP_DIR}/w1.log" 2>&1
bash scripts/render_parallel.sh --config "$CFG" --out "$W3_MP4" --workers 3 --crf 0 --preset ultrafast --muted >"${TMP_DIR}/w3.log" 2>&1

W1_INFO="$(decoded_rgb_info "$W1_MP4")"
W3_INFO="$(decoded_rgb_info "$W3_MP4")"
assert_rgb_match "workers=1 vs workers=3" "$W1_MP4" "$W1_INFO" "$W3_MP4" "$W3_INFO"

echo "=== 2. Cache-vs-fresh invariance (steady: cold vs warm --cache-dir, workers=2) ==="
bash scripts/render_parallel.sh --config "$CFG" --out "$COLD_MP4" --workers 2 --cache-dir "$CACHE_DIR" --crf 0 --preset ultrafast --muted >"$COLD_LOG" 2>&1
if ! grep -q "hits=0, misses=2" "$COLD_LOG"; then
    echo "FAIL: expected cold cache hits=0, misses=2; got:" >&2
    cat "$COLD_LOG" >&2
    exit 1
fi

bash scripts/render_parallel.sh --config "$CFG" --out "$WARM_MP4" --workers 2 --cache-dir "$CACHE_DIR" --crf 0 --preset ultrafast --muted >"$WARM_LOG" 2>&1
if ! grep -q "hits=2, misses=0" "$WARM_LOG"; then
    echo "FAIL: expected warm cache hits=2, misses=0; got:" >&2
    cat "$WARM_LOG" >&2
    exit 1
fi

COLD_INFO="$(decoded_rgb_info "$COLD_MP4")"
WARM_INFO="$(decoded_rgb_info "$WARM_MP4")"
assert_rgb_match "cold cache vs warm cache" "$COLD_MP4" "$COLD_INFO" "$WARM_MP4" "$WARM_INFO"
assert_rgb_match "workers=1 vs cold cache (workers=2)" "$W1_MP4" "$W1_INFO" "$COLD_MP4" "$COLD_INFO"
assert_rgb_match "workers=3 vs warm cache (workers=2)" "$W3_MP4" "$W3_INFO" "$WARM_MP4" "$WARM_INFO"

echo "PASS: all determinism checks passed (worker-count + cold/warm cache RGB24 SHA-256 identical)."
