#!/usr/bin/env bash
# Optional Whisper.cpp transcription wrapper for blood-video-engine.
# Converts Whisper.cpp JSON output (-oj) into engine-compatible SRT, WebVTT,
# or caption JSON ([{"start_ms":..,"end_ms":..,"text":..}]).
#
# Never downloads binaries or models over the network and never fabricates
# transcripts when Whisper.cpp is absent.
set -euo pipefail

INPUT=""
OUT_PATH=""
FORMAT="srt"
MODEL="${WHISPER_MODEL:-}"
LANGUAGE="auto"
DRY_RUN=0
WHISPER_JSON=""
CUSTOM_BIN="${WHISPER_BIN:-}"

usage() {
    cat <<'EOF'
Usage: scripts/transcribe.sh [OPTIONS]

Optional Whisper.cpp transcription wrapper producing engine-compatible SRT,
WebVTT (.vtt), or caption JSON ([{"start_ms":..,"end_ms":..,"text":..}]).

Options:
  --input MEDIA             Input audio/video file to transcribe
  --out PATH                Output path (writes to stdout if omitted)
  --format srt|vtt|json     Output format (default: srt)
  --model PATH              Path to Whisper.cpp GGML model (or $WHISPER_MODEL)
  --language CODE           Language code or "auto" (default: auto)
  --from-whisper-json FILE  Convert an existing Whisper.cpp JSON file directly
                            (alias: --mock-json)
  --mock-json FILE          Alias for --from-whisper-json
  --dry-run                 Print the planned command without running Whisper
                            or writing --out
  -h, --help                Show this help message and exit

Environment:
  WHISPER_BIN               Explicit path to whisper-cli / whisper-cpp binary
  WHISPER_MODEL             Default GGML model path when --model is omitted

Examples:
  scripts/transcribe.sh --input assets/vo.mp3 --model models/ggml-base.bin --out out/vo.srt
  scripts/transcribe.sh --from-whisper-json sample.json --format json --out out/captions.json
  scripts/transcribe.sh --input assets/vo.wav --model models/ggml-small.bin --dry-run
EOF
}

require_value() {
    local flag="$1"
    local remaining="$2"
    if [[ "$remaining" -lt 2 ]]; then
        echo "error: missing value for $flag" >&2
        exit 1
    fi
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        --input)
            require_value "$1" "$#"
            INPUT="$2"
            shift 2
            ;;
        --input=*)
            INPUT="${1#*=}"
            shift
            ;;
        --out)
            require_value "$1" "$#"
            OUT_PATH="$2"
            shift 2
            ;;
        --out=*)
            OUT_PATH="${1#*=}"
            shift
            ;;
        --format)
            require_value "$1" "$#"
            FORMAT="$2"
            shift 2
            ;;
        --format=*)
            FORMAT="${1#*=}"
            shift
            ;;
        --model)
            require_value "$1" "$#"
            MODEL="$2"
            shift 2
            ;;
        --model=*)
            MODEL="${1#*=}"
            shift
            ;;
        --language)
            require_value "$1" "$#"
            LANGUAGE="$2"
            shift 2
            ;;
        --language=*)
            LANGUAGE="${1#*=}"
            shift
            ;;
        --from-whisper-json|--mock-json)
            require_value "$1" "$#"
            WHISPER_JSON="$2"
            shift 2
            ;;
        --from-whisper-json=*|--mock-json=*)
            WHISPER_JSON="${1#*=}"
            shift
            ;;
        --dry-run)
            DRY_RUN=1
            shift
            ;;
        *)
            echo "error: unknown option: $1" >&2
            echo "Run '$0 --help' for usage." >&2
            exit 1
            ;;
    esac
done

case "$FORMAT" in
    srt|vtt|json) ;;
    *)
        echo "error: invalid --format '$FORMAT' (expected: srt, vtt, or json)" >&2
        exit 1
        ;;
esac

if [[ -z "$WHISPER_JSON" && -z "$INPUT" ]]; then
    echo "error: specify --input MEDIA or --from-whisper-json FILE" >&2
    echo "Run '$0 --help' for usage." >&2
    exit 1
fi

find_whisper_bin() {
    if [[ -n "$CUSTOM_BIN" ]]; then
        if [[ -x "$CUSTOM_BIN" ]]; then
            printf '%s\n' "$CUSTOM_BIN"
            return 0
        fi
        return 1
    fi
    local candidate
    for candidate in whisper-cli whisper-cpp main; do
        if command -v "$candidate" >/dev/null 2>&1; then
            command -v "$candidate"
            return 0
        fi
    done
    return 1
}

print_install_help() {
    cat >&2 <<'EOF'
error: Whisper.cpp CLI binary (whisper-cli, whisper-cpp, or main) was not found.

This wrapper does not download binaries or models automatically and will not
fabricate transcripts. To enable live transcription:

  1. Build whisper.cpp locally:
       git clone https://github.com/ggml-org/whisper.cpp
       cd whisper.cpp
       cmake -B build && cmake --build build -j --config Release
     (or install via your package manager, e.g.: brew install whisper-cpp)

  2. Put build/bin/whisper-cli on your PATH (or set WHISPER_BIN=/path/to/whisper-cli).

  3. Supply a GGML model file with --model /path/to/ggml-base.bin (or $WHISPER_MODEL).

Alternatives without installing Whisper.cpp:
  - Convert an existing Whisper.cpp JSON file: --from-whisper-json FILE
  - Preview the planned command only:          --dry-run
EOF
}

convert_whisper_json() {
    local src_json="$1"
    local fmt="$2"
    local out_path="$3"

    if ! command -v python3 >/dev/null 2>&1; then
        echo "error: python3 is required to convert Whisper.cpp JSON output" >&2
        exit 1
    fi

    python3 - "$src_json" "$fmt" "$out_path" <<'PY'
import json
import math
import os
import re
import sys

src_path, fmt, out_path = sys.argv[1], sys.argv[2], sys.argv[3]

TS_RE = re.compile(r"^\s*(?:(\d+):)?(\d{1,2}):(\d{2})(?:[,.](\d+))?\s*$")


def parse_timestamp_ms(value: object, seg_idx: int, edge: str) -> int:
    if not isinstance(value, str):
        raise ValueError(f"segment {seg_idx} timestamps.{edge} must be a string")
    match = TS_RE.match(value)
    if not match:
        raise ValueError(f"segment {seg_idx} has invalid timestamps.{edge}: {value!r}")
    hours = int(match.group(1)) if match.group(1) is not None else 0
    minutes = int(match.group(2))
    seconds = int(match.group(3))
    frac = match.group(4) or ""
    if minutes >= 60 or seconds >= 60:
        raise ValueError(f"segment {seg_idx} has out-of-range timestamps.{edge}: {value!r}")
    ms = int((frac + "000")[:3])
    if len(frac) > 3 and frac[3] >= "5":
        ms += 1
    return ((hours * 60 + minutes) * 60 + seconds) * 1000 + ms


def parse_offset_ms(value: object, seg_idx: int, edge: str) -> int:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ValueError(f"segment {seg_idx} offsets.{edge} must be a number")
    num = float(value)
    if not math.isfinite(num):
        raise ValueError(f"segment {seg_idx} offsets.{edge} must be finite")
    return int(round(num))


def format_time(ms: int, sep: str) -> str:
    if ms < 0:
        ms = 0
    rem_ms = ms % 1000
    total_s = ms // 1000
    s = total_s % 60
    total_m = total_s // 60
    m = total_m % 60
    h = total_m // 60
    return f"{h:02d}:{m:02d}:{s:02d}{sep}{rem_ms:03d}"


def clean_text(raw: str, out_fmt: str) -> str:
    sanitized = "".join(
        ch if (ord(ch) >= 32 or ch in "\t\n\r") and ord(ch) != 127 else " "
        for ch in raw
    )
    text = " ".join(sanitized.split())
    if out_fmt in ("srt", "vtt") and "-->" in text:
        text = text.replace("-->", "->")
    return text


try:
    with open(src_path, "r", encoding="utf-8") as fh:
        data = json.load(fh)
except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
    print(f"error: failed to read Whisper JSON '{src_path}': {exc}", file=sys.stderr)
    sys.exit(1)

if not isinstance(data, dict) or not isinstance(data.get("transcription"), list):
    print(
        "error: invalid Whisper.cpp JSON (expected top-level object with 'transcription' array)",
        file=sys.stderr,
    )
    sys.exit(1)

cues = []
try:
    for idx, seg in enumerate(data["transcription"]):
        if not isinstance(seg, dict):
            raise ValueError(f"segment {idx} must be an object")
        raw_text = seg.get("text", "")
        if not isinstance(raw_text, str):
            raise ValueError(f"segment {idx} text must be a string")

        offsets = seg.get("offsets")
        timestamps = seg.get("timestamps")
        if isinstance(offsets, dict) and "from" in offsets and "to" in offsets:
            start_ms = parse_offset_ms(offsets["from"], idx, "from")
            end_ms = parse_offset_ms(offsets["to"], idx, "to")
        elif isinstance(timestamps, dict) and "from" in timestamps and "to" in timestamps:
            start_ms = parse_timestamp_ms(timestamps["from"], idx, "from")
            end_ms = parse_timestamp_ms(timestamps["to"], idx, "to")
        else:
            raise ValueError(f"segment {idx} missing 'offsets' or 'timestamps'")

        if start_ms < 0:
            start_ms = 0
        if end_ms < 0:
            end_ms = 0

        text = clean_text(raw_text, fmt)
        if not text or end_ms <= start_ms:
            continue

        cues.append({"start_ms": start_ms, "end_ms": end_ms, "text": text})
except ValueError as exc:
    print(f"error: invalid Whisper.cpp JSON '{src_path}': {exc}", file=sys.stderr)
    sys.exit(1)

if fmt == "srt":
    parts = [
        f"{i}\n{format_time(c['start_ms'], ',')} --> {format_time(c['end_ms'], ',')}\n{c['text']}\n\n"
        for i, c in enumerate(cues, 1)
    ]
    rendered = "".join(parts)
elif fmt == "vtt":
    parts = ["WEBVTT\n\n"]
    for c in cues:
        parts.append(
            f"{format_time(c['start_ms'], '.')} --> {format_time(c['end_ms'], '.')}\n{c['text']}\n\n"
        )
    rendered = "".join(parts)
elif fmt == "json":
    rendered = json.dumps(cues, ensure_ascii=False, indent=2) + "\n"
else:
    print(f"error: unsupported format '{fmt}'", file=sys.stderr)
    sys.exit(1)

if out_path:
    parent = os.path.dirname(out_path)
    if parent:
        os.makedirs(parent, exist_ok=True)
    with open(out_path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(rendered)
else:
    sys.stdout.write(rendered)
PY
}

if [[ "$DRY_RUN" -eq 1 ]]; then
    out_desc="${OUT_PATH:-<stdout>}"
    if [[ -n "$WHISPER_JSON" ]]; then
        printf '[dry-run] mode: convert-whisper-json\n'
        printf '[dry-run] from_whisper_json: %s\n' "$WHISPER_JSON"
        printf '[dry-run] format: %s\n' "$FORMAT"
        printf '[dry-run] out: %s\n' "$out_desc"
        exit 0
    fi

    if whisper_bin="$(find_whisper_bin)"; then
        bin_note=""
    else
        whisper_bin="${CUSTOM_BIN:-whisper-cli}"
        bin_note=" (not found in PATH)"
    fi
    model_desc="${MODEL:-<model.bin>}"
    tmp_wav="<tmp>/audio.wav"
    tmp_prefix="<tmp>/whisper"

    printf '[dry-run] mode: transcribe\n'
    printf '[dry-run] whisper_bin: %s%s\n' "$whisper_bin" "$bin_note"
    printf '[dry-run] input: %s\n' "$INPUT"
    printf '[dry-run] model: %s\n' "$model_desc"
    printf '[dry-run] language: %s\n' "$LANGUAGE"
    printf '[dry-run] format: %s\n' "$FORMAT"
    printf '[dry-run] out: %s\n' "$out_desc"
    if command -v ffmpeg >/dev/null 2>&1; then
        printf '[dry-run] preprocess: ffmpeg -y -i %q -ar 16000 -ac 1 -c:a pcm_s16le %q\n' "$INPUT" "$tmp_wav"
        whisper_input="$tmp_wav"
    else
        printf '[dry-run] preprocess: (ffmpeg not found; input will be passed directly to Whisper)\n'
        whisper_input="$INPUT"
    fi
    printf '[dry-run] cmd: %q -m %q -f %q -l %q -oj -of %q\n' \
        "$whisper_bin" "$model_desc" "$whisper_input" "$LANGUAGE" "$tmp_prefix"
    printf '[dry-run] postprocess: convert %q.json -> %s (%s)\n' \
        "$tmp_prefix" "$out_desc" "$FORMAT"
    exit 0
fi

if [[ -n "$WHISPER_JSON" ]]; then
    if [[ ! -f "$WHISPER_JSON" ]]; then
        echo "error: Whisper JSON file not found: $WHISPER_JSON" >&2
        exit 1
    fi
    convert_whisper_json "$WHISPER_JSON" "$FORMAT" "$OUT_PATH"
    exit 0
fi

if ! WHISPER_BIN_PATH="$(find_whisper_bin)"; then
    print_install_help
    exit 1
fi

if [[ ! -f "$INPUT" ]]; then
    echo "error: input media file not found: $INPUT" >&2
    exit 1
fi

if [[ -z "$MODEL" ]]; then
    echo "error: --model PATH (or \$WHISPER_MODEL) is required for live transcription" >&2
    exit 1
fi

if [[ ! -f "$MODEL" ]]; then
    echo "error: Whisper GGML model file not found: $MODEL" >&2
    exit 1
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/blood-transcribe.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

WAV_INPUT="$INPUT"
if command -v ffmpeg >/dev/null 2>&1; then
    WAV_INPUT="$TMP_DIR/audio.wav"
    ffmpeg -nostdin -y -loglevel error -i "$INPUT" -ar 16000 -ac 1 -c:a pcm_s16le "$WAV_INPUT"
fi

TMP_PREFIX="$TMP_DIR/whisper"
"$WHISPER_BIN_PATH" -m "$MODEL" -f "$WAV_INPUT" -l "$LANGUAGE" -oj -of "$TMP_PREFIX"

RAW_JSON="$TMP_PREFIX.json"
if [[ ! -f "$RAW_JSON" ]]; then
    echo "error: Whisper binary did not produce expected JSON output: $RAW_JSON" >&2
    exit 1
fi

convert_whisper_json "$RAW_JSON" "$FORMAT" "$OUT_PATH"
