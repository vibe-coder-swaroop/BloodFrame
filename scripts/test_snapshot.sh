#!/usr/bin/env bash
# End-to-end test suite for scripts/snapshot.sh.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "$REPO_ROOT"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/blood-snapshot-test.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "=== 1. Syntax, executable bit & --help ==="
bash -n scripts/snapshot.sh
bash -n scripts/test_snapshot.sh
[[ -x scripts/snapshot.sh ]] || { echo "FAIL: scripts/snapshot.sh must be executable" >&2; exit 1; }
HELP_OUT="$(bash scripts/snapshot.sh --help)"
for flag in "--config PATH" "--out PATH" "--scale F" "--cols N" "--json"; do
    [[ "$HELP_OUT" == *"$flag"* ]] || { echo "FAIL: --help missing $flag" >&2; exit 1; }
done

echo "=== 2. Argument validation ==="
if bash scripts/snapshot.sh --config "$TMP_DIR/missing.json" --out "$TMP_DIR/x.png" >/dev/null 2>&1; then
    echo "FAIL: missing config must exit non-zero" >&2
    exit 1
fi
if bash scripts/snapshot.sh --config templates/quote.json --cols 0 --out "$TMP_DIR/x.png" >/dev/null 2>&1; then
    echo "FAIL: --cols 0 must exit non-zero" >&2
    exit 1
fi
if bash scripts/snapshot.sh --config templates/quote.json --scale 0 --out "$TMP_DIR/x.png" >/dev/null 2>&1; then
    echo "FAIL: --scale 0 must exit non-zero" >&2
    exit 1
fi

echo "=== 3. Snapshot JSON mode (examples/build_plan_showcase.json @ scale 0.25) ==="
SHEET_JSON="${TMP_DIR}/showcase_sheet.png"
META_JSON="${TMP_DIR}/meta.json"
bash scripts/snapshot.sh \
    --config examples/build_plan_showcase.json \
    --out "$SHEET_JSON" \
    --scale 0.25 \
    --cols 3 \
    --json > "$META_JSON"

python3 - "$SHEET_JSON" "$META_JSON" <<'PY'
import json, struct, sys

png_path, meta_path = sys.argv[1], sys.argv[2]
with open(png_path, "rb") as fh:
    hdr = fh.read(24)
assert len(hdr) >= 24 and hdr[:8] == b"\x89PNG\r\n\x1a\n" and hdr[12:16] == b"IHDR", "invalid PNG signature/IHDR"
w, h = struct.unpack(">II", hdr[16:24])
assert w > 0 and h > 0, f"invalid PNG dims: {w}x{h}"

meta = json.load(open(meta_path, "r", encoding="utf-8"))
assert meta["ok"] is True, meta
assert meta["out"] == png_path, meta
assert meta["sheet_width"] == w and meta["sheet_height"] == h, (w, h, meta)
assert meta["tile_width"] > 0 and meta["tile_height"] > 0, meta
assert meta["cols"] >= 1 and meta["rows"] >= 1, meta
assert meta["total_frames"] > 0, meta
assert isinstance(meta["frames"], list) and len(meta["frames"]) == meta["count"] > 0, meta
for entry in meta["frames"]:
    assert isinstance(entry["frame"], int) and entry["frame"] >= 0, entry
    assert isinstance(entry["time_s"], str) and entry["time_s"], entry
    assert isinstance(entry["reason"], str) and entry["reason"], entry

print(
    f"OK: showcase sheet PNG {w}x{h}, {meta['count']} tiles "
    f"({meta['cols']}x{meta['rows']}, tile={meta['tile_width']}x{meta['tile_height']}, "
    f"labeled={meta['labeled']})"
)
PY

echo "=== 4. Snapshot text mode (templates/quote.json @ scale 0.25, cols 2) ==="
SHEET_QUOTE="${TMP_DIR}/quote_sheet.png"
QUOTE_OUT="$(bash scripts/snapshot.sh \
    --config templates/quote.json \
    --out "$SHEET_QUOTE" \
    --scale 0.25 \
    --cols 2)"
echo "$QUOTE_OUT"
[[ -s "$SHEET_QUOTE" ]] || { echo "FAIL: empty quote snapshot PNG" >&2; exit 1; }
[[ "$QUOTE_OUT" == *"wrote $SHEET_QUOTE"* ]] || { echo "FAIL: unexpected text output: $QUOTE_OUT" >&2; exit 1; }

echo "PASS: all snapshot.sh checks passed."
