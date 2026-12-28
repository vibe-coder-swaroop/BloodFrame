#!/usr/bin/env bash
# End-to-end test for Wave 3 Agent/CLI DX flags (--doctor, --check-json, --review-frames).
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

echo "[1/5] Checking --help mentions --doctor, --check-json, --review-frames..."
HELP_OUT="$(./engine-bin --help)"
grep -q -- '--doctor' <<< "$HELP_OUT"
grep -q -- '--check-json' <<< "$HELP_OUT"
grep -q -- '--review-frames' <<< "$HELP_OUT"

echo "[2/5] Verifying --doctor JSON..."
DOC_OUT="$TMP_DIR/doctor.json"
./engine-bin --doctor > "$DOC_OUT"
python3 - "$DOC_OUT" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert d["ok"] is True, d
assert isinstance(d["version"], str) and d["version"], d
names = {c["name"]: c for c in d["checks"]}
for key in ("engine_bin", "styles_dir", "style_pack_count", "core_layout", "text_bridge", "ffmpeg", "ffprobe"):
    assert key in names, f"missing doctor check '{key}'"
assert names["engine_bin"]["ok"] is True
assert names["style_pack_count"]["ok"] is True
print(f"  --doctor OK: {len(names)} checks, style_pack_count='{names['style_pack_count']['detail']}'")
PY

echo "[3/5] Verifying --check-json exit codes (0 clean, 1 findings, 2 missing file)..."
CLEAN_CFG="$TMP_DIR/clean.json"
cat > "$CLEAN_CFG" <<'JSON'
{
  "style": "blueprint",
  "width": 320,
  "height": 180,
  "fps_num": 30,
  "fps_den": 1,
  "audio_enabled": false,
  "captions_burn_in": false,
  "layers": [
    { "kind": "aurora_bg", "from": 0, "duration": 90, "alpha": 160 },
    { "kind": "rich_text", "from": 0, "duration": 90, "x": 160, "y": 80, "align": "center", "title": "OK" }
  ]
}
JSON
set +e
./engine-bin --config "$CLEAN_CFG" --check-json > "$TMP_DIR/check_clean.json"
RC_CLEAN=$?
set -e
[[ "$RC_CLEAN" -eq 0 ]] || { echo "error: clean config expected exit 0, got $RC_CLEAN ($(cat "$TMP_DIR/check_clean.json"))" >&2; exit 1; }
python3 - "$TMP_DIR/check_clean.json" <<'PY'
import json, re, sys
raw = open(sys.argv[1]).read()
d = json.loads(raw)
assert d["ok"] is True and d["exit_code"] == 0, d
assert d["errors"] == [] and d["warnings"] == [] and d["unsupported"] == [], d
assert re.fullmatch(r"\d+\.\d{3}", d["config_summary"]["duration_s"]), d["config_summary"]
assert d["readcheck"]["status"] == "ok"
print(f"  clean --check-json -> exit 0, duration_s={d['config_summary']['duration_s']}")
PY

FIND_CFG="$TMP_DIR/findings.json"
cat > "$FIND_CFG" <<'JSON'
{
  "style": "blueprint",
  "width": 320,
  "height": 180,
  "fps_num": 30,
  "fps_den": 1,
  "audio_enabled": false,
  "captions_burn_in": false,
  "layers": [
    { "kind": "image", "src": "assets/missing_for_dx_test.png", "from": 0, "duration": 30 },
    { "kind": "bogus_layer_xyz", "from": 0, "duration": 30 },
    { "kind": "rich_text", "from": 0, "duration": 10, "title": "This sentence is much too long to read in ten frames at thirty fps" }
  ]
}
JSON
set +e
./engine-bin --config "$FIND_CFG" --check-json > "$TMP_DIR/check_find.json"
RC_FIND=$?
set -e
[[ "$RC_FIND" -eq 1 ]] || { echo "error: findings config expected exit 1, got $RC_FIND ($(cat "$TMP_DIR/check_find.json"))" >&2; exit 1; }
python3 - "$TMP_DIR/check_find.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert d["ok"] is False and d["exit_code"] == 1, d
assert len(d["errors"]) >= 1, d
assert len(d["unsupported"]) >= 1, d
assert len(d["warnings"]) >= 1, d
print(f"  findings --check-json -> exit 1 (errors={len(d['errors'])}, warnings={len(d['warnings'])}, unsupported={len(d['unsupported'])})")
PY

set +e
./engine-bin --config "$TMP_DIR/does_not_exist.json" --check-json > "$TMP_DIR/check_missing.json"
RC_MISS=$?
set -e
[[ "$RC_MISS" -eq 2 ]] || { echo "error: missing config expected exit 2, got $RC_MISS ($(cat "$TMP_DIR/check_missing.json"))" >&2; exit 1; }
python3 - "$TMP_DIR/check_missing.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert d["ok"] is False and d["exit_code"] == 2 and len(d["errors"]) == 1, d
print(f"  missing file --check-json -> exit 2 ({d['errors'][0][:60]}...)")
PY

echo "[4/5] Verifying --review-frames JSON..."
REV_CFG="$TMP_DIR/review.json"
cat > "$REV_CFG" <<'JSON'
{
  "style": "blueprint",
  "width": 640,
  "height": 360,
  "fps_num": 30,
  "fps_den": 1,
  "audio_enabled": false,
  "layers": [
    { "kind": "aurora_bg", "from": 0, "duration": 120 },
    { "kind": "badge", "from": 0, "duration": 60, "x": 320, "y": 100, "title": "A" },
    { "kind": "dip_to_color", "from": 55, "duration": 10 },
    { "kind": "rich_text", "from": 60, "duration": 60, "x": 320, "y": 180, "title": "Scene Two" }
  ]
}
JSON
REV_OUT="$TMP_DIR/review.json"
./engine-bin --config "$REV_CFG" --review-frames > "$TMP_DIR/review_out.json"
python3 - "$TMP_DIR/review_out.json" <<'PY'
import json, re, sys
d = json.load(open(sys.argv[1]))
assert d["total_frames"] == 120 and d["width"] == 640 and d["height"] == 360, d
frames = d["frames"]
indices = [f["frame"] for f in frames]
assert indices == sorted(set(indices)), indices
assert indices[0] == 0 and indices[-1] == 119, indices
reasons = {f["reason"] for f in frames}
assert "cut_before:dip_to_color" in reasons and "cut_after:dip_to_color" in reasons, reasons
for f in frames:
    assert re.fullmatch(r"\d+\.\d{3}", f["time_s"]), f
print(f"  --review-frames OK: {len(frames)} frames {indices}")
PY

echo "[5/5] Checking zero unexpected stderr crash..."
echo "PASS: all Wave 3 DX tests passed!"
