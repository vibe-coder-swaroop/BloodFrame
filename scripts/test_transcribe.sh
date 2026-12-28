#!/usr/bin/env bash
# Test suite for scripts/transcribe.sh (Whisper.cpp wrapper & JSON converter).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TRANSCRIBE="$SCRIPT_DIR/transcribe.sh"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/test-transcribe.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
fail() {
    echo "FAIL: $*" >&2
    exit 1
}

ok() {
    PASS=$((PASS + 1))
    echo "OK: $*"
}

assert_eq() {
    local actual="$1"
    local expected="$2"
    local label="$3"
    if [[ "$actual" != "$expected" ]]; then
        fail "$label (expected: [$expected], got: [$actual])"
    fi
}

assert_contains() {
    local haystack="$1"
    local needle="$2"
    local label="$3"
    if [[ "$haystack" != *"$needle"* ]]; then
        fail "$label (missing [$needle] in output: $haystack)"
    fi
}

# 0. Syntax & executable check
bash -n "$TRANSCRIBE"
[[ -x "$TRANSCRIBE" ]] || fail "scripts/transcribe.sh must be executable"
ok "syntax and executable bit"

# 1. --help
help_out="$("$TRANSCRIBE" --help)"
assert_contains "$help_out" "--input MEDIA" "--help documents --input"
assert_contains "$help_out" "--format srt|vtt|json" "--help documents --format"
assert_contains "$help_out" "--from-whisper-json FILE" "--help documents --from-whisper-json"
assert_contains "$help_out" "--mock-json FILE" "--help documents --mock-json"
assert_contains "$help_out" "--dry-run" "--help documents --dry-run"
assert_contains "$help_out" "--language CODE" "--help documents --language"
assert_contains "$help_out" "--model PATH" "--help documents --model"
assert_contains "$help_out" "--out PATH" "--help documents --out"
ok "--help output"

# 2. Missing-binary graceful error (never downloads, never fakes output)
EMPTY_BIN="$TMP_DIR/empty_bin"
mkdir -p "$EMPTY_BIN"
# Keep minimal system dirs so bash/env work, while ensuring no whisper binary is visible
missing_out="$TMP_DIR/should_not_exist.srt"
set +e
err_out="$(PATH="$EMPTY_BIN:/usr/bin:/bin" WHISPER_BIN="" "$TRANSCRIBE" \
    --input "$TMP_DIR/fake.wav" \
    --model "$TMP_DIR/fake.bin" \
    --out "$missing_out" 2>&1)"
rc=$?
set -e
[[ "$rc" -ne 0 ]] || fail "expected non-zero exit when whisper binary is missing"
[[ ! -e "$missing_out" ]] || fail "output file must not be created when whisper binary is missing"
assert_contains "$err_out" "whisper-cli" "missing-binary error mentions whisper-cli"
assert_contains "$err_out" "whisper.cpp" "missing-binary error gives install guidance"
assert_contains "$err_out" "--from-whisper-json" "missing-binary error mentions offline option"
ok "missing-binary graceful error"

# Also verify explicit missing WHISPER_BIN fails gracefully
set +e
err_custom="$(WHISPER_BIN="$TMP_DIR/no-such-whisper" "$TRANSCRIBE" \
    --input "$TMP_DIR/fake.wav" 2>&1)"
rc_custom=$?
set -e
[[ "$rc_custom" -ne 0 ]] || fail "expected non-zero exit for invalid WHISPER_BIN"
assert_contains "$err_custom" "whisper-cli" "invalid WHISPER_BIN error mentions whisper-cli"
ok "invalid WHISPER_BIN graceful error"

# 3. --dry-run (live mode and JSON conversion mode)
dry_out_file="$TMP_DIR/dry/subtitles.vtt"
dry_out="$(PATH="$EMPTY_BIN:/usr/bin:/bin" WHISPER_BIN="" "$TRANSCRIBE" \
    --input "$TMP_DIR/sample clip.mp4" \
    --model "$TMP_DIR/ggml-base.bin" \
    --language hi \
    --format vtt \
    --out "$dry_out_file" \
    --dry-run)"
[[ ! -e "$dry_out_file" ]] || fail "--dry-run must not create --out file"
assert_contains "$dry_out" "[dry-run] mode: transcribe" "--dry-run prints mode"
assert_contains "$dry_out" "-l hi" "--dry-run includes language flag"
assert_contains "$dry_out" "-oj -of" "--dry-run includes whisper JSON flags"
assert_contains "$dry_out" "not found in PATH" "--dry-run reports missing binary without failing"
ok "--dry-run (transcribe mode)"

FIXTURE_JSON="$TMP_DIR/whisper_fixture.json"
cat > "$FIXTURE_JSON" <<'JSON'
{
  "systeminfo": "mock",
  "model": { "type": "base" },
  "params": { "language": "en" },
  "result": { "language": "en" },
  "transcription": [
    {
      "timestamps": { "from": "00:00:00,000", "to": "00:00:02,345" },
      "offsets": { "from": 0, "to": 2345 },
      "text": "  Hello\tworld!\n  Welcome   home.  "
    },
    {
      "timestamps": { "from": "00:00:02,345", "to": "00:00:03,000" },
      "offsets": { "from": 2345, "to": 3000 },
      "text": "   \n\t  "
    },
    {
      "timestamps": { "from": "00:00:03,500", "to": "00:00:03,500" },
      "offsets": { "from": 3500, "to": 3500 },
      "text": "Zero duration skipped"
    },
    {
      "timestamps": { "from": "00:00:04,050", "to": "00:00:06,200" },
      "text": "नमस्ते दुनिया — step A --> B"
    },
    {
      "timestamps": { "from": "01:02:03,456", "to": "01:02:07,009" },
      "offsets": { "from": 3723456, "to": 3727009 },
      "text": " Final \"quoted\" \\ line "
    }
  ]
}
JSON

dry_json_file="$TMP_DIR/dry_conv.srt"
dry_conv="$("$TRANSCRIBE" --from-whisper-json "$FIXTURE_JSON" --out "$dry_json_file" --dry-run)"
[[ ! -e "$dry_json_file" ]] || fail "--dry-run must not write output in JSON conversion mode"
assert_contains "$dry_conv" "[dry-run] mode: convert-whisper-json" "--dry-run JSON mode"
ok "--dry-run (JSON conversion mode)"

# 4a. Convert fixture -> SRT
OUT_SRT="$TMP_DIR/nested/out.srt"
"$TRANSCRIBE" --from-whisper-json "$FIXTURE_JSON" --format srt --out "$OUT_SRT"
expected_srt=$'1\n00:00:00,000 --> 00:00:02,345\nHello world! Welcome home.\n\n2\n00:00:04,050 --> 00:00:06,200\nनमस्ते दुनिया — step A -> B\n\n3\n01:02:03,456 --> 01:02:07,009\nFinal "quoted" \\ line\n\n'
python3 -c 'import sys; a=open(sys.argv[1], encoding="utf-8").read(); e=sys.argv[2]; assert a == e, f"SRT mismatch:\nexpected={e!r}\nactual={a!r}"' "$OUT_SRT" "$expected_srt"
ok "Whisper JSON -> SRT conversion"

# 4b. Convert fixture -> VTT
OUT_VTT="$TMP_DIR/out.vtt"
"$TRANSCRIBE" --from-whisper-json "$FIXTURE_JSON" --format vtt --out "$OUT_VTT"
expected_vtt=$'WEBVTT\n\n00:00:00.000 --> 00:00:02.345\nHello world! Welcome home.\n\n00:00:04.050 --> 00:00:06.200\nनमस्ते दुनिया — step A -> B\n\n01:02:03.456 --> 01:02:07.009\nFinal "quoted" \\ line\n\n'
python3 -c 'import sys; a=open(sys.argv[1], encoding="utf-8").read(); e=sys.argv[2]; assert a == e, f"VTT mismatch:\nexpected={e!r}\nactual={a!r}"' "$OUT_VTT" "$expected_vtt"
ok "Whisper JSON -> VTT conversion"

# 4c. Convert fixture -> Engine caption JSON (via --mock-json alias)
OUT_JSON="$TMP_DIR/captions.json"
"$TRANSCRIBE" --mock-json "$FIXTURE_JSON" --format json --out "$OUT_JSON"
python3 - "$OUT_JSON" <<'PY'
import json, sys

with open(sys.argv[1], "r", encoding="utf-8") as fh:
    caps = json.load(fh)

expected = [
    {"start_ms": 0, "end_ms": 2345, "text": "Hello world! Welcome home."},
    {"start_ms": 4050, "end_ms": 6200, "text": "नमस्ते दुनिया — step A --> B"},
    {"start_ms": 3723456, "end_ms": 3727009, "text": 'Final "quoted" \\ line'},
]
assert isinstance(caps, list), f"expected list, got {type(caps)}"
assert caps == expected, f"JSON mismatch:\nexpected: {expected}\nactual:   {caps}"
for item in caps:
    assert set(item.keys()) == {"start_ms", "end_ms", "text"}
    assert type(item["start_ms"]) is int and type(item["end_ms"]) is int
    assert isinstance(item["text"], str)
PY
ok "Whisper JSON -> engine caption JSON (--mock-json)"

# 4d. Stdout output when --out is omitted + --input allowed alongside --mock-json
STDOUT_SRT="$TMP_DIR/stdout.srt"
"$TRANSCRIBE" --input "$TMP_DIR/unused.wav" --mock-json "$FIXTURE_JSON" > "$STDOUT_SRT"
python3 -c 'import sys; a=open(sys.argv[1], encoding="utf-8").read(); e=sys.argv[2]; assert a == e, f"stdout SRT mismatch:\nexpected={e!r}\nactual={a!r}"' "$STDOUT_SRT" "$expected_srt"
ok "stdout default SRT output"

# 5. Error handling cases
set +e
"$TRANSCRIBE" --from-whisper-json "$FIXTURE_JSON" --format ass >/dev/null 2>&1
rc_fmt=$?
"$TRANSCRIBE" --from-whisper-json "$TMP_DIR/missing.json" >/dev/null 2>&1
rc_missing=$?
echo "{not json" > "$TMP_DIR/bad.json"
"$TRANSCRIBE" --from-whisper-json "$TMP_DIR/bad.json" >/dev/null 2>&1
rc_bad=$?
echo '{"foo": []}' > "$TMP_DIR/no_tx.json"
"$TRANSCRIBE" --from-whisper-json "$TMP_DIR/no_tx.json" >/dev/null 2>&1
rc_notx=$?
"$TRANSCRIBE" --format >/dev/null 2>&1
rc_noval=$?
set -e
[[ "$rc_fmt" -ne 0 ]] || fail "invalid --format must fail"
[[ "$rc_missing" -ne 0 ]] || fail "missing --from-whisper-json must fail"
[[ "$rc_bad" -ne 0 ]] || fail "malformed JSON must fail"
[[ "$rc_notx" -ne 0 ]] || fail "JSON without transcription array must fail"
[[ "$rc_noval" -ne 0 ]] || fail "missing flag value must fail"
ok "validation and malformed input error handling"

# 6. End-to-end live wrapper invocation using a temporary stub whisper-cli
if command -v ffmpeg >/dev/null 2>&1; then
    STUB_WAV="$TMP_DIR/silence.wav"
    ffmpeg -nostdin -y -loglevel error -f lavfi -i anullsrc=r=44100:cl=stereo -t 0.2 "$STUB_WAV"
    touch "$TMP_DIR/dummy_model.bin"
    STUB_BIN="$TMP_DIR/stub-whisper-cli"
    cat > "$STUB_BIN" <<SH
#!/usr/bin/env bash
set -euo pipefail
out_prefix=""
wav_in=""
while [[ \$# -gt 0 ]]; do
    case "\$1" in
        -of) out_prefix="\$2"; shift 2 ;;
        -f) wav_in="\$2"; shift 2 ;;
        *) shift ;;
    esac
done
[[ -f "\$wav_in" ]] || { echo "stub: missing wav input \$wav_in" >&2; exit 1; }
cp "$FIXTURE_JSON" "\${out_prefix}.json"
SH
    chmod +x "$STUB_BIN"
    STUB_OUT="$TMP_DIR/live_stub.vtt"
    WHISPER_BIN="$STUB_BIN" "$TRANSCRIBE" \
        --input "$STUB_WAV" \
        --model "$TMP_DIR/dummy_model.bin" \
        --language en \
        --format vtt \
        --out "$STUB_OUT"
    python3 -c 'import sys; a=open(sys.argv[1], encoding="utf-8").read(); e=sys.argv[2]; assert a == e, f"stub VTT mismatch:\nexpected={e!r}\nactual={a!r}"' "$STUB_OUT" "$expected_vtt"
    ok "live wrapper pipeline via stub WHISPER_BIN"
fi

echo "ALL $PASS transcribe.sh checks passed."
