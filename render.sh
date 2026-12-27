#!/usr/bin/env bash
# Renders a JSON config or code-level composition to video/audio/stills/sheets.
# Usage:
#   bash render.sh [OUT] [CONFIG] [options...]
# Options:
#   --code-comp ID       Render a Blood code-level composition registered in custom_defs.blood
#   --style SLUG         Override style preset or styles/<slug>/style.json pack
#   --composition ID     Select a named JSON composition preset inside CONFIG
#   --props FILE         Flat JSON or PropEntry[] file for {{key}} template substitution
#   --env-file FILE      KEY=VALUE .env file merged into {{key}} template props
#   --codec NAME         h264 | hevc | vp9 | prores | gif | png_seq | wav | mp3 | aac
#   --crf N              Encoder quality factor (lower = higher quality, default 19)
#   --scale F            Output scale multiplier (0.5 draft, 1.0 default, 2.0 HiDPI)
#   --frames SPEC        Frame range (e.g. 30-90) or comma list (e.g. 0,30,60 -> PNGs)
#   --every-nth N        Render every Nth frame
#   --no-overwrite       Fail if OUT already exists
#   --muted              Omit audio track
#   --grain N            Encode-time ffmpeg film grain strength (0..20)
#   --bt709              Tag BT.709 color range/matrix/primaries
#   --still FRAME        Render a single PNG/JPG still frame to OUT
#   --poster             Also export poster image (<OUT>.poster.jpg)
#   --sheet [COLS]       Render a tiled contact sheet PNG/JPG to OUT (default 4 cols)
#   --strip A:B:STEP     Render a horizontal action strip across frames A..B every STEP frames
set -euo pipefail

OUT="out.mp4"
CFG="video.json"
POS_IDX=0
CLI_FLAGS=()
CODEC_OVR=""
CRF_OVR=""
GRAIN_OVR=""
BT709_OVR=""
MUTED_OVR=""
STILL_FRAME=""
FRAMES_SPEC=""
NO_OVERWRITE=0
WANT_POSTER=0
SHEET_COLS=""
STRIP_SPEC=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --code-comp|--style|--composition|--props|--content|--env-file|--scale|--every-nth)
            CLI_FLAGS+=("$1" "$2"); shift 2 ;;
        --codec) CODEC_OVR="$2"; shift 2 ;;
        --crf) CRF_OVR="$2"; shift 2 ;;
        --grain) GRAIN_OVR="$2"; shift 2 ;;
        --frames) FRAMES_SPEC="$2"; shift 2 ;;
        --no-overwrite) NO_OVERWRITE=1; shift ;;
        --bt709) BT709_OVR=1; shift ;;
        --muted) MUTED_OVR=1; CLI_FLAGS+=("--muted"); shift ;;
        --still) STILL_FRAME="$2"; shift 2 ;;
        --poster) WANT_POSTER=1; shift ;;
        --sheet)
            if [[ $# -ge 2 && "$2" =~ ^[0-9]+$ ]]; then
                SHEET_COLS="$2"; shift 2
            else
                SHEET_COLS="4"; shift
            fi ;;
        --strip) STRIP_SPEC="$2"; shift 2 ;;
        --help|-h)
            sed -n '2,24p' "$0"; exit 0 ;;
        *)
            if [[ $POS_IDX -eq 0 ]]; then OUT="$1"; POS_IDX=1
            elif [[ $POS_IDX -eq 1 ]]; then CFG="$1"; POS_IDX=2
            else echo "error: unexpected arg '$1'" >&2; exit 1
            fi
            shift ;;
    esac
done

if [[ "$NO_OVERWRITE" == "1" && -e "$OUT" ]]; then
    echo "error: '$OUT' already exists (--no-overwrite set)" >&2
    exit 1
fi
if ! command -v blood >/dev/null 2>&1; then
    echo "error: 'blood' compiler not found on PATH" >&2
    exit 1
fi
if ! command -v ffmpeg >/dev/null 2>&1; then
    echo "error: 'ffmpeg' not found on PATH" >&2
    exit 1
fi

OUT_DIR="$(dirname "$OUT")"
mkdir -p "$OUT_DIR"
TMP_WAV=""
TMP_TEXT_DIR=""
TMP_MANIFEST=""
cleanup() {
    [[ -n "$TMP_WAV" && -f "$TMP_WAV" ]] && rm -f "$TMP_WAV"
    [[ -n "$TMP_MANIFEST" && -f "$TMP_MANIFEST" ]] && rm -f "$TMP_MANIFEST"
    [[ -n "$TMP_TEXT_DIR" && -d "$TMP_TEXT_DIR" ]] && rm -rf "$TMP_TEXT_DIR"
}
trap cleanup EXIT

blood build -o engine-bin >&2
read -r WIDTH HEIGHT FPS_NUM FPS_DEN TOTAL AUDIO_ENABLED CFG_CODEC CFG_CRF CFG_GRAIN CFG_BT709 CFG_PIXFMT CFG_POSTER < <(./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" --info)

CODEC="${CODEC_OVR:-$CFG_CODEC}"
CRF="${CRF_OVR:-$CFG_CRF}"
GRAIN="${GRAIN_OVR:-$CFG_GRAIN}"
BT709="${BT709_OVR:-$CFG_BT709}"
[[ "$MUTED_OVR" == "1" ]] && AUDIO_ENABLED=0

# Audio-only exports (wav / mp3 / aac)
if [[ "$CODEC" == "wav" || "$CODEC" == "mp3" || "$CODEC" == "aac" ]]; then
    if [[ "$CODEC" == "wav" ]]; then
        ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" --audio "$OUT" >&2
    else
        TMP_WAV="$(mktemp "${OUT_DIR}/.mix.XXXXXX.wav")"
        ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" --audio "$TMP_WAV" >&2
        if [[ "$CODEC" == "mp3" ]]; then
            ffmpeg -y -loglevel error -i "$TMP_WAV" -c:a libmp3lame -q:a 2 "$OUT"
        else
            ffmpeg -y -loglevel error -i "$TMP_WAV" -c:a aac -b:a 192k "$OUT"
        fi
    fi
    echo "wrote audio $OUT (codec=${CODEC})"
    exit 0
fi

TEXT_ARGS=()
if [[ -f tools/text_bridge.c ]] && command -v pkg-config >/dev/null 2>&1 && pkg-config --exists pangocairo fontconfig; then
    if [[ ! -x tools/text_bridge || tools/text_bridge.c -nt tools/text_bridge ]]; then
        cc -O2 tools/text_bridge.c -o tools/text_bridge $(pkg-config --cflags --libs pangocairo fontconfig) -lm >&2
    fi
fi
if [[ -x tools/text_bridge ]]; then
    TMP_TEXT_DIR="$(mktemp -d "${OUT_DIR}/.text.XXXXXX")"
    TMP_MANIFEST="$(mktemp "${OUT_DIR}/.manifest.XXXXXX.txt")"
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" --text-manifest "$TMP_MANIFEST" --text-cache "$TMP_TEXT_DIR"
    ./tools/text_bridge "$TMP_MANIFEST" "$TMP_TEXT_DIR" fonts >&2
    TEXT_ARGS=(--text-cache "$TMP_TEXT_DIR")
else
    echo "note: tools/text_bridge unavailable; falling back to built-in 5x7 font" >&2
fi

# Still frame mode
if [[ -n "$STILL_FRAME" ]]; then
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" --frame "$STILL_FRAME" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -i - -frames:v 1 "$OUT"
    echo "wrote still $OUT (frame ${STILL_FRAME}, ${WIDTH}x${HEIGHT})"
    exit 0
fi

# Remotion-style --frames=0,30,60 (discrete stills) or --frames=30-90 (sub-range video)
if [[ -n "$FRAMES_SPEC" ]]; then
    if [[ "$FRAMES_SPEC" == *","* ]]; then
        mkdir -p "$OUT"
        IFS=, read -ra F_LIST <<< "$FRAMES_SPEC"
        for f in "${F_LIST[@]}"; do
            PAD="$(printf "%05d" "$f")"
            ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" --frame "$f" | ffmpeg -y -loglevel error \
                -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -i - -frames:v 1 "${OUT}/frame_${PAD}.png"
        done
        echo "wrote ${#F_LIST[@]} frame still(s) into $OUT"
        exit 0
    elif [[ "$FRAMES_SPEC" == *"-"* ]]; then
        IFS=- read -r R_START R_END <<< "$FRAMES_SPEC"
        ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" --range "${R_START}:$((R_END + 1)):1" | ffmpeg -y -loglevel error \
            -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -r "${FPS_NUM}/${FPS_DEN}" -i - \
            -c:v libx264 -crf "$CRF" -pix_fmt "$CFG_PIXFMT" -movflags +faststart "$OUT"
        echo "wrote frame range $OUT (${R_START}..${R_END})"
        exit 0
    fi
fi

# Action strip mode
if [[ -n "$STRIP_SPEC" ]]; then
    IFS=: read -r S_START S_END S_STEP <<< "$STRIP_SPEC"
    S_STEP="${S_STEP:-1}"
    COUNT=$(( (S_END - S_START + S_STEP - 1) / S_STEP ))
    [[ $COUNT -lt 1 ]] && COUNT=1
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" --range "${S_START}:${S_END}:${S_STEP}" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -i - \
        -vf "scale=320:-2,tile=${COUNT}x1:padding=6:margin=8:color=0x11131a" -frames:v 1 "$OUT"
    echo "wrote strip $OUT (${S_START}:${S_END}:${S_STEP}, ${COUNT} panels)"
    exit 0
fi

# Contact sheet mode
if [[ -n "$SHEET_COLS" ]]; then
    STEP=$(( TOTAL / (SHEET_COLS * 2) ))
    [[ $STEP -lt 1 ]] && STEP=1
    COUNT=$(( (TOTAL + STEP - 1) / STEP ))
    ROWS=$(( (COUNT + SHEET_COLS - 1) / SHEET_COLS ))
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" --range "0:${TOTAL}:${STEP}" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -i - \
        -vf "scale=480:-2,tile=${SHEET_COLS}x${ROWS}:padding=8:margin=10:color=0x11131a" -frames:v 1 "$OUT"
    echo "wrote sheet $OUT (${SHEET_COLS}x${ROWS}, step=${STEP})"
    exit 0
fi

# Build video filter chain
VF=""
if [[ "$GRAIN" -gt 0 ]]; then
    VF="noise=c0s=${GRAIN}:allf=t"
fi
if [[ "$BT709" == "1" ]]; then
    TAG="scale=in_range=pc:out_range=tv:out_color_matrix=bt709,format=${CFG_PIXFMT},setparams=range=tv:colorspace=bt709:color_primaries=bt709:color_trc=bt709"
    VF="${VF:+${VF},}${TAG}"
    CARGS=(-color_range tv -colorspace bt709 -color_primaries bt709 -color_trc bt709)
else
    VF="${VF:+${VF},}format=${CFG_PIXFMT}"
    CARGS=()
fi

if [[ "$CODEC" == "png_seq" ]]; then
    mkdir -p "$OUT"
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -r "${FPS_NUM}/${FPS_DEN}" -i - \
        "${OUT}/frame_%05d.png"
    echo "wrote PNG sequence $OUT/frame_*.png (${WIDTH}x${HEIGHT}, ${TOTAL} frames)"
    exit 0
fi

if [[ "$CODEC" == "gif" ]]; then
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -r "${FPS_NUM}/${FPS_DEN}" -i - \
        -vf "split[s0][s1];[s0]palettegen[p];[s1][p]paletteuse" "$OUT"
    echo "wrote GIF $OUT (${WIDTH}x${HEIGHT}, ${TOTAL} frames)"
    exit 0
fi

V_ARGS=(-c:v libx264 -crf "$CRF" -movflags +faststart)
A_ARGS=(-c:a aac -b:a 192k)
case "$CODEC" in
    h264) V_ARGS=(-c:v libx264 -crf "$CRF" -movflags +faststart) ;;
    hevc|h265) V_ARGS=(-c:v libx265 -crf "$CRF" -tag:v hvc1 -movflags +faststart) ;;
    vp9) V_ARGS=(-c:v libvpx-vp9 -crf "$CRF" -b:v 0); A_ARGS=(-c:a libopus -b:a 128k) ;;
    prores) V_ARGS=(-c:v prores_ks -profile:v 3); VF="format=yuv422p10le"; A_ARGS=(-c:a pcm_s16le) ;;
    *) echo "error: unsupported codec '$CODEC'" >&2; exit 1 ;;
esac

if [[ "$AUDIO_ENABLED" == "1" ]]; then
    TMP_WAV="$(mktemp "${OUT_DIR}/.mix.XXXXXX.wav")"
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" --audio "$TMP_WAV" >&2
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -r "${FPS_NUM}/${FPS_DEN}" -i - \
        -i "$TMP_WAV" \
        -vf "$VF" "${CARGS[@]}" "${V_ARGS[@]}" "${A_ARGS[@]}" \
        -shortest "$OUT"
else
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -r "${FPS_NUM}/${FPS_DEN}" -i - \
        -vf "$VF" "${CARGS[@]}" "${V_ARGS[@]}" "$OUT"
fi

if [[ "$WANT_POSTER" == "1" || "$CFG_POSTER" -ge 0 ]]; then
    P_FRAME="${CFG_POSTER}"
    [[ "$P_FRAME" -lt 0 ]] && P_FRAME=$(( TOTAL / 2 ))
    POSTER_OUT="${OUT%.*}.poster.jpg"
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" --frame "$P_FRAME" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -i - -frames:v 1 -q:v 2 "$POSTER_OUT"
    echo "wrote poster $POSTER_OUT (frame ${P_FRAME})"
fi

echo "wrote $OUT (${WIDTH}x${HEIGHT}, ${FPS_NUM}/${FPS_DEN} fps, ${TOTAL} frames, codec=${CODEC}, crf=${CRF}, audio=${AUDIO_ENABLED})"
