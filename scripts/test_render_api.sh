#!/usr/bin/env bash
# End-to-end test for tools/render_api.py (HTTP job queue API & worker runner).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

if ! command -v python3 >/dev/null 2>&1; then
    echo "error: python3 not found" >&2
    exit 1
fi
if ! command -v curl >/dev/null 2>&1; then
    echo "error: curl not found" >&2
    exit 1
fi
if ! command -v ffprobe >/dev/null 2>&1; then
    echo "error: ffprobe not found" >&2
    exit 1
fi
if [[ ! -x "$REPO_ROOT/engine-bin" ]]; then
    echo "error: engine-bin missing or not executable" >&2
    exit 1
fi

TMP_DIR="$(mktemp -d)"
WORK_DIR="$TMP_DIR/jobs"
SERVER_OUT="$TMP_DIR/server.out"
SERVER_ERR="$TMP_DIR/server.err"
SERVER_PID=""

cleanup() {
    if [[ -n "$SERVER_PID" ]] && kill -0 "$SERVER_PID" 2>/dev/null; then
        kill -TERM "$SERVER_PID" 2>/dev/null || true
        for _ in $(seq 1 25); do
            if ! kill -0 "$SERVER_PID" 2>/dev/null; then
                break
            fi
            sleep 0.1
        done
        if kill -0 "$SERVER_PID" 2>/dev/null; then
            kill -KILL "$SERVER_PID" 2>/dev/null || true
        fi
        wait "$SERVER_PID" 2>/dev/null || true
    fi
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

echo "[1/7] Checking --help..."
python3 "$REPO_ROOT/tools/render_api.py" --help >/dev/null

echo "[2/7] Starting render_api.py on an ephemeral port..."
python3 "$REPO_ROOT/tools/render_api.py" \
    --host 127.0.0.1 \
    --port 0 \
    --workers 2 \
    --work-dir "$WORK_DIR" \
    --engine "$REPO_ROOT/engine-bin" \
    >"$SERVER_OUT" 2>"$SERVER_ERR" &
SERVER_PID=$!

BASE_URL=""
for _ in $(seq 1 50); do
    if ! kill -0 "$SERVER_PID" 2>/dev/null; then
        echo "error: server exited prematurely" >&2
        cat "$SERVER_ERR" >&2 || true
        exit 1
    fi
    if [[ -s "$SERVER_OUT" ]]; then
        BASE_URL="$(python3 -c '
import re, sys
txt = open(sys.argv[1]).read()
m = re.search(r"listening (http://[0-9.]+:[0-9]+)", txt)
if m: print(m.group(1))
' "$SERVER_OUT")"
        if [[ -n "$BASE_URL" ]]; then
            break
        fi
    fi
    sleep 0.1
done

if [[ -z "$BASE_URL" ]]; then
    echo "error: failed to detect server listening URL" >&2
    cat "$SERVER_OUT" >&2 || true
    cat "$SERVER_ERR" >&2 || true
    exit 1
fi
echo "  listening at $BASE_URL"

echo "[3/7] Checking GET /health and GET /styles..."
HEALTH_BODY="$TMP_DIR/health.json"
HEALTH_CODE="$(curl -sS -o "$HEALTH_BODY" -w "%{http_code}" "$BASE_URL/health")"
[[ "$HEALTH_CODE" == "200" ]] || { echo "error: /health returned $HEALTH_CODE" >&2; exit 1; }
python3 - "$HEALTH_BODY" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert d["status"] == "ok", d
assert d["workers"] == 2, d
assert d["queued"] == 0, d
assert d["engine_exists"] is True, d
print(f"  /health OK: {d}")
PY

STYLES_BODY="$TMP_DIR/styles.json"
STYLES_CODE="$(curl -sS -o "$STYLES_BODY" -w "%{http_code}" "$BASE_URL/styles")"
[[ "$STYLES_CODE" == "200" ]] || { echo "error: /styles returned $STYLES_CODE" >&2; exit 1; }
python3 - "$STYLES_BODY" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
styles = d.get("styles", [])
assert len(styles) >= 10, f"expected styles, got {len(styles)}"
for s in styles:
    assert "slug" in s and "category" in s and "name" in s, s
assert any(s["slug"] == "blueprint" for s in styles), "blueprint missing"
print(f"  /styles OK: {len(styles)} style packs")
PY

echo "[4/7] Testing validation & path traversal rejection (expect 400)..."
expect_status() {
    local label="$1"
    local expected="$2"
    shift 2
    local out="$TMP_DIR/resp.json"
    local code
    code="$(curl -sS -o "$out" -w "%{http_code}" "$@")"
    if [[ "$code" != "$expected" ]]; then
        echo "error: [$label] expected HTTP $expected, got $code ($(cat "$out"))" >&2
        exit 1
    fi
    echo "  $label -> $code"
}

expect_status "width too large" 400 -X POST -H "Content-Type: application/json" \
    -d '{"scene":{"width":99999,"height":180,"layers":[{"kind":"aurora_bg","duration":10}]}}' \
    "$BASE_URL/jobs"

expect_status "height too small" 400 -X POST -H "Content-Type: application/json" \
    -d '{"scene":{"width":320,"height":4,"layers":[{"kind":"aurora_bg","duration":10}]}}' \
    "$BASE_URL/jobs"

expect_status "zero fps_num" 400 -X POST -H "Content-Type: application/json" \
    -d '{"scene":{"width":320,"height":180,"fps_num":0,"layers":[{"kind":"aurora_bg","duration":10}]}}' \
    "$BASE_URL/jobs"

expect_status "empty layers" 400 -X POST -H "Content-Type: application/json" \
    -d '{"scene":{"width":320,"height":180,"layers":[]}}' \
    "$BASE_URL/jobs"

expect_status "layer src traversal" 400 -X POST -H "Content-Type: application/json" \
    -d '{"scene":{"width":320,"height":180,"layers":[{"kind":"image","src":"../../etc/passwd","duration":10}]}}' \
    "$BASE_URL/jobs"

expect_status "style traversal" 400 -X POST -H "Content-Type: application/json" \
    -d '{"scene":{"style":"../blueprint","width":320,"height":180,"layers":[{"kind":"aurora_bg","duration":10}]}}' \
    "$BASE_URL/jobs"

expect_status "srt_path absolute" 400 -X POST -H "Content-Type: application/json" \
    -d '{"scene":{"srt_path":"/etc/passwd","width":320,"height":180,"layers":[{"kind":"aurora_bg","duration":10}]}}' \
    "$BASE_URL/jobs"

expect_status "invalid scale" 400 -X POST -H "Content-Type: application/json" \
    -d '{"scale":0.01,"scene":{"width":320,"height":180,"layers":[{"kind":"aurora_bg","duration":10}]}}' \
    "$BASE_URL/jobs"

expect_status "malformed json" 400 -X POST -H "Content-Type: application/json" \
    -d '{not-json' \
    "$BASE_URL/jobs"

python3 - "$TMP_DIR/big.json" <<'PY'
import sys
with open(sys.argv[1], "w") as f:
    f.write('{"scene":{"width":320,"height":180,"layers":[{"kind":"aurora_bg","duration":10,"title":"')
    f.write("x" * (2 * 1024 * 1024 + 128))
    f.write('"}]}}')
PY
expect_status "oversized body" 400 -X POST -H "Content-Type: application/json" \
    --data-binary "@$TMP_DIR/big.json" \
    "$BASE_URL/jobs"

expect_status "output path traversal" 400 --path-as-is "$BASE_URL/jobs/..%2f..%2fetc/passwd/output"
expect_status "invalid job id" 400 "$BASE_URL/jobs/not-a-uuid"

echo "[5/7] Submitting valid 320x180 0.5s muted job (expect 202)..."
JOB_PAYLOAD="$TMP_DIR/job_payload.json"
cat > "$JOB_PAYLOAD" <<'JSON'
{
  "scale": 1.0,
  "muted": true,
  "scene": {
    "style": "blueprint",
    "width": 320,
    "height": 180,
    "fps_num": 30,
    "fps_den": 1,
    "audio_enabled": false,
    "captions_burn_in": false,
    "layers": [
      { "kind": "aurora_bg", "from": 0, "duration": 15, "alpha": 160 },
      { "kind": "badge", "from": 0, "duration": 15, "x": 160, "y": 54, "align": "center", "title": "API TEST" },
      { "kind": "rich_text", "from": 0, "duration": 15, "x": 160, "y": 108, "align": "center", "max_width": 280, "title": "Phase 6", "size": 24, "weight": 700, "anim": "fade" }
    ]
  }
}
JSON

SUBMIT_BODY="$TMP_DIR/submit.json"
SUBMIT_CODE="$(curl -sS -o "$SUBMIT_BODY" -w "%{http_code}" -X POST -H "Content-Type: application/json" --data-binary "@$JOB_PAYLOAD" "$BASE_URL/jobs")"
[[ "$SUBMIT_CODE" == "202" ]] || { echo "error: POST /jobs returned $SUBMIT_CODE ($(cat "$SUBMIT_BODY"))" >&2; exit 1; }
JOB_ID="$(python3 - "$SUBMIT_BODY" <<'PY'
import json, re, sys
d = json.load(open(sys.argv[1]))
assert d["status"] == "queued", d
assert re.fullmatch(r"[0-9a-f]{32}", d["id"]), d
print(d["id"])
PY
)"
echo "  enqueued job $JOB_ID (202)"

# Verify GET /jobs lists the enqueued job
LIST_BODY="$TMP_DIR/list.json"
LIST_CODE="$(curl -sS -o "$LIST_BODY" -w "%{http_code}" "$BASE_URL/jobs")"
[[ "$LIST_CODE" == "200" ]] || { echo "error: GET /jobs returned $LIST_CODE" >&2; exit 1; }
python3 - "$LIST_BODY" "$JOB_ID" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
ids = [j["id"] for j in d["jobs"]]
assert sys.argv[2] in ids, f"{sys.argv[2]} missing from {ids}"
print(f"  GET /jobs OK: {len(ids)} job(s)")
PY

echo "[6/7] Polling GET /jobs/$JOB_ID until done..."
JOB_BODY="$TMP_DIR/job.json"
STATUS=""
for _ in $(seq 1 120); do
    CODE="$(curl -sS -o "$JOB_BODY" -w "%{http_code}" "$BASE_URL/jobs/$JOB_ID")"
    [[ "$CODE" == "200" ]] || { echo "error: GET /jobs/$JOB_ID returned $CODE" >&2; exit 1; }
    STATUS="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["status"])' "$JOB_BODY")"
    if [[ "$STATUS" == "done" ]]; then
        break
    fi
    if [[ "$STATUS" == "failed" ]]; then
        echo "error: job failed: $(cat "$JOB_BODY")" >&2
        cat "$SERVER_ERR" >&2 || true
        exit 1
    fi
    sleep 0.5
done
[[ "$STATUS" == "done" ]] || { echo "error: job timed out in status '$STATUS'" >&2; cat "$SERVER_ERR" >&2 || true; exit 1; }

python3 - "$JOB_BODY" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert d["error"] is None, d
assert isinstance(d["elapsed_ms"], int) and d["elapsed_ms"] >= 0, d
probe = d["ffprobe"]
vstreams = [s for s in probe["streams"] if s.get("codec_type") == "video"]
assert vstreams, probe
assert vstreams[0]["codec_name"] == "h264", vstreams[0]
assert vstreams[0]["width"] == 320 and vstreams[0]["height"] == 180, vstreams[0]
print(f"  job done in {d['elapsed_ms']}ms ({vstreams[0]['width']}x{vstreams[0]['height']} {vstreams[0]['codec_name']})")
PY

echo "[7/7] Downloading /jobs/$JOB_ID/output, checking ffprobe, and testing DELETE..."
OUT_MP4="$TMP_DIR/out.mp4"
OUT_HDR="$TMP_DIR/out.hdr"
OUT_CODE="$(curl -sS -D "$OUT_HDR" -o "$OUT_MP4" -w "%{http_code}" "$BASE_URL/jobs/$JOB_ID/output")"
[[ "$OUT_CODE" == "200" ]] || { echo "error: output returned $OUT_CODE" >&2; exit 1; }
grep -qi '^content-type: *video/mp4' "$OUT_HDR" || { echo "error: missing video/mp4 Content-Type" >&2; cat "$OUT_HDR" >&2; exit 1; }

PROBE_JSON="$TMP_DIR/probe.json"
ffprobe -v error -print_format json -show_format -show_streams "$OUT_MP4" > "$PROBE_JSON"
python3 - "$PROBE_JSON" <<'PY'
import json, sys
p = json.load(open(sys.argv[1]))
v = [s for s in p["streams"] if s.get("codec_type") == "video"]
assert v, p
s = v[0]
assert s["codec_name"] == "h264", s
assert s["width"] == 320 and s["height"] == 180, s
dur = float(p["format"]["duration"])
assert dur > 0.3 and dur < 1.0, dur
print(f"  ffprobe verified MP4: {s['codec_name']} {s['width']}x{s['height']} dur={dur:.3f}s nb_frames={s.get('nb_frames')}")
PY

DEL_BODY="$TMP_DIR/del.json"
DEL_CODE="$(curl -sS -o "$DEL_BODY" -w "%{http_code}" -X DELETE "$BASE_URL/jobs/$JOB_ID")"
[[ "$DEL_CODE" == "200" ]] || { echo "error: DELETE returned $DEL_CODE ($(cat "$DEL_BODY"))" >&2; exit 1; }
python3 - "$DEL_BODY" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert d.get("deleted") is True, d
print(f"  DELETE OK: {d}")
PY

expect_status "deleted job returns 404" 404 "$BASE_URL/jobs/$JOB_ID"
expect_status "missing job DELETE returns 404" 404 -X DELETE "$BASE_URL/jobs/00000000000000000000000000000000"
[[ ! -e "$WORK_DIR/$JOB_ID" ]] || { echo "error: job dir was not deleted" >&2; exit 1; }

echo "[8/8] Verifying non-done (failed) job /output returns 409..."
FAIL_PAYLOAD="$TMP_DIR/fail_payload.json"
cat > "$FAIL_PAYLOAD" <<'JSON'
{
  "muted": true,
  "scene": {
    "width": 320,
    "height": 180,
    "fps_num": 30,
    "fps_den": 1,
    "audio_enabled": false,
    "layers": [
      { "kind": "image", "src": "assets/does_not_exist_for_409_test.png", "from": 0, "duration": 10 }
    ]
  }
}
JSON
FAIL_SUBMIT="$TMP_DIR/fail_submit.json"
FAIL_CODE="$(curl -sS -o "$FAIL_SUBMIT" -w "%{http_code}" -X POST -H "Content-Type: application/json" --data-binary "@$FAIL_PAYLOAD" "$BASE_URL/jobs")"
[[ "$FAIL_CODE" == "202" ]] || { echo "error: failed-job POST returned $FAIL_CODE ($(cat "$FAIL_SUBMIT"))" >&2; exit 1; }
FAIL_ID="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["id"])' "$FAIL_SUBMIT")"

FAIL_JOB="$TMP_DIR/fail_job.json"
FAIL_STATUS=""
for _ in $(seq 1 60); do
    CODE="$(curl -sS -o "$FAIL_JOB" -w "%{http_code}" "$BASE_URL/jobs/$FAIL_ID")"
    [[ "$CODE" == "200" ]] || { echo "error: GET /jobs/$FAIL_ID returned $CODE" >&2; exit 1; }
    FAIL_STATUS="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["status"])' "$FAIL_JOB")"
    if [[ "$FAIL_STATUS" == "failed" ]]; then
        break
    fi
    if [[ "$FAIL_STATUS" == "done" ]]; then
        echo "error: expected job to fail, got done" >&2
        exit 1
    fi
    sleep 0.2
done
[[ "$FAIL_STATUS" == "failed" ]] || { echo "error: expected failed status, got '$FAIL_STATUS'" >&2; exit 1; }
expect_status "failed job output returns 409" 409 "$BASE_URL/jobs/$FAIL_ID/output"
python3 - "$TMP_DIR/resp.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert "failed" in d.get("error", "") and "not ready" in d.get("error", ""), d
print(f"  409 body OK: {d}")
PY
expect_status "delete failed job returns 200" 200 -X DELETE "$BASE_URL/jobs/$FAIL_ID"
[[ ! -e "$WORK_DIR/$FAIL_ID" ]] || { echo "error: failed job dir was not deleted" >&2; exit 1; }

echo "PASS: all render_api tests passed!"
