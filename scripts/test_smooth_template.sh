#!/usr/bin/env bash
# Validates templates/smooth_showcase.json across field checks, layout checks,
# engine --check-json, a 60 fps render, and scripts/check_smooth.sh (if present).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "$REPO_ROOT"

TEMPLATE="templates/smooth_showcase.json"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/blood-smooth-template.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "=== 1. Check unknown JSON fields ==="
python3 tools/check_fields.py "$TEMPLATE"

echo "=== 2. Check layout & timing ==="
if [[ -x ./tools/text_bridge ]]; then
    python3 tools/verify_layout.py --text "$TEMPLATE"
else
    python3 tools/verify_layout.py "$TEMPLATE"
fi

echo "=== 3. Check engine --check-json (expect exit 0) ==="
CHECK_JSON="${TMP_DIR}/check.json"
./engine-bin --config "$TEMPLATE" --check-json > "$CHECK_JSON"
python3 - "$CHECK_JSON" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1], encoding="utf-8"))
assert doc["ok"] is True and doc["exit_code"] == 0, doc
s = doc["config_summary"]
assert s["width"] == 1280 and s["height"] == 720, s
assert s["fps_num"] == 60 and s["fps_den"] == 1, s
assert s["total_frames"] == 360, s
print(f"OK: --check-json clean ({s['width']}x{s['height']} @ {s['fps_num']}/{s['fps_den']} fps, {s['total_frames']} frames)")
PY

echo "=== 4. Render 60 fps clip (@ scale 0.25) ==="
OUT_MP4="${TMP_DIR}/smooth_60fps.mp4"
bash scripts/render_parallel.sh \
    --config "$TEMPLATE" \
    --out "$OUT_MP4" \
    --scale 0.25 \
    --workers 2 \
    --crf 20 \
    --preset veryfast \
    --muted

PROBE="$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height,r_frame_rate,nb_frames -of csv=p=0 "$OUT_MP4")"
echo "ffprobe: $PROBE"
[[ "$PROBE" == "320,180,60/1,360" ]] || { echo "FAIL: unexpected ffprobe output: $PROBE" >&2; exit 1; }

if [[ -x scripts/check_smooth.sh ]]; then
    echo "=== 5. Run scripts/check_smooth.sh ==="
    bash scripts/check_smooth.sh --video "$OUT_MP4"
else
    echo "SKIP: scripts/check_smooth.sh not present yet"
fi

echo "PASS: templates/smooth_showcase.json verified."
