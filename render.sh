#!/usr/bin/env bash
# Renders a JSON config or code-level composition to video/audio/stills/sheets/preview/batch.
# Usage:
#   bash render.sh [OUT] [CONFIG] [options...]
# Options:
#   --code-comp ID       Render a Blood code-level composition registered in custom_defs.blood
#   --style SLUG         Override style preset or styles/<slug>/style.json pack
#   --composition ID     Select a named JSON composition preset inside CONFIG
#   --props FILE         Flat JSON or PropEntry[] file for {{key}} template substitution
#   --env-file FILE      KEY=VALUE .env file merged into {{key}} template props
#   --csv FILE           Batch render one video per CSV row (<OUT_DIR>/row_N.mp4)
#   --multi-aspect       Export 16:9 (OUT), 9:16 (*_9x16.mp4), and 1:1 (*_1x1.mp4)
#   --hashes OUT.json    Write deterministic FNV-1a frame hash reproducibility report
#   --preview OUT.html   Generate self-contained HTML5 frame-scrubber preview player
#   --codec NAME         h264 | hevc | vp9 | prores | gif | png_seq | wav | mp3 | aac
#   --crf N              Encoder quality factor (default 19)
#   --scale F            Output scale multiplier (0.5 draft, 1.0 default, 2.0 HiDPI)
#   --frames SPEC        Frame range (30-90) or discrete stills (0,30,60)
#   --every-nth N        Render every Nth frame
#   --no-overwrite       Fail if OUT already exists
#   --muted              Omit audio track
#   --transparent        Preserve RGBA alpha (vp9 -> yuva420p WebM, prores -> 4444 yuva444p10le MOV, png_seq -> RGBA)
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
TRANSPARENT_OVR=0
STILL_FRAME=""
FRAMES_SPEC=""
NO_OVERWRITE=0
WANT_POSTER=0
SHEET_COLS=""
STRIP_SPEC=""
CSV_FILE=""
MULTI_ASPECT=0
HASHES_OUT=""
PREVIEW_HTML=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --code-comp|--style|--composition|--props|--content|--env-file|--scale|--every-nth)
            CLI_FLAGS+=("$1" "$2"); shift 2 ;;
        --codec) CODEC_OVR="$2"; shift 2 ;;
        --crf) CRF_OVR="$2"; shift 2 ;;
        --grain) GRAIN_OVR="$2"; shift 2 ;;
        --frames) FRAMES_SPEC="$2"; shift 2 ;;
        --csv) CSV_FILE="$2"; shift 2 ;;
        --multi-aspect) MULTI_ASPECT=1; shift ;;
        --hashes) HASHES_OUT="$2"; shift 2 ;;
        --preview) PREVIEW_HTML="$2"; shift 2 ;;
        --no-overwrite) NO_OVERWRITE=1; shift ;;
        --bt709) BT709_OVR=1; shift ;;
        --muted) MUTED_OVR=1; CLI_FLAGS+=("--muted"); shift ;;
        --transparent) TRANSPARENT_OVR=1; shift ;;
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
            sed -n '2,29p' "$0"; exit 0 ;;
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
TMP_VIDEO_DIR=""
TMP_MANIFEST=""
TMP_PREVIEW_DIR=""
cleanup() {
    if [[ -n "$TMP_WAV" && -f "$TMP_WAV" ]]; then rm -f "$TMP_WAV"; fi
    if [[ -n "$TMP_MANIFEST" && -f "$TMP_MANIFEST" ]]; then rm -f "$TMP_MANIFEST"; fi
    if [[ -n "$TMP_TEXT_DIR" && -d "$TMP_TEXT_DIR" ]]; then rm -rf "$TMP_TEXT_DIR"; fi
    if [[ -n "$TMP_VIDEO_DIR" && -d "$TMP_VIDEO_DIR" ]]; then rm -rf "$TMP_VIDEO_DIR"; fi
    if [[ -n "$TMP_PREVIEW_DIR" && -d "$TMP_PREVIEW_DIR" ]]; then rm -rf "$TMP_PREVIEW_DIR"; fi
}
trap cleanup EXIT

if [[ "${BLOOD_VIDEO_SKIP_BUILD:-0}" != "1" ]]; then
    blood build -o engine-bin >&2
fi

# CSV batch mode (Phase 7: one template + CSV -> N videos)
if [[ -n "$CSV_FILE" ]]; then
    mkdir -p "$OUT"
    ROW_IDX=0
    mapfile -t CSV_ROWS < <(./engine-bin --csv-rows "$CSV_FILE")
    for ROW_JSON in "${CSV_ROWS[@]}"; do
        [[ -z "$ROW_JSON" ]] && continue
        ROW_IDX=$((ROW_IDX + 1))
        ROW_PROPS="$(mktemp "${OUT}/.props_${ROW_IDX}.XXXXXX.json")"
        printf '%s\n' "$ROW_JSON" > "$ROW_PROPS"
        ROW_OUT="${OUT}/row_${ROW_IDX}.mp4"
        BLOOD_VIDEO_SKIP_BUILD=1 bash "$0" "$ROW_OUT" "$CFG" --props "$ROW_PROPS" "${CLI_FLAGS[@]}" </dev/null
        rm -f "$ROW_PROPS"
    done
    echo "batch complete: rendered ${ROW_IDX} video(s) into ${OUT}"
    exit 0
fi

read -r WIDTH HEIGHT FPS_NUM FPS_DEN TOTAL AUDIO_ENABLED CFG_CODEC CFG_CRF CFG_GRAIN CFG_BT709 CFG_PIXFMT CFG_POSTER < <(./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" --info)

CODEC="${CODEC_OVR:-$CFG_CODEC}"
CRF="${CRF_OVR:-$CFG_CRF}"
GRAIN="${GRAIN_OVR:-$CFG_GRAIN}"
BT709="${BT709_OVR:-$CFG_BT709}"
[[ "$MUTED_OVR" == "1" ]] && AUDIO_ENABLED=0

TRANSPARENT=0
if [[ "$TRANSPARENT_OVR" == "1" ]]; then
    TRANSPARENT=1
elif [[ -f "$CFG" ]]; then
    TRANSPARENT="$(python3 -c '
import json, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
    print("1" if isinstance(d, dict) and d.get("transparent") is True else "0")
except Exception:
    print("0")
' "$CFG")"
fi
if [[ "$TRANSPARENT" == "1" ]]; then
    IN_PIXFMT="rgba"
    RENDER_ALPHA_FLAGS=(--transparent --rgba)
else
    IN_PIXFMT="rgb24"
    RENDER_ALPHA_FLAGS=()
fi

# Pre-decode any video clip layers into temp PNG frames (zero FFI in Blood)
VIDEO_ARGS=()
VIDEO_LIST="$(./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" --list-videos || true)"
if [[ -n "$VIDEO_LIST" ]]; then
    TMP_VIDEO_DIR="$(mktemp -d "${OUT_DIR}/.vid.XXXXXX")"
    while read -r V_IDX V_SRC V_NF; do
        [[ -z "$V_IDX" ]] && continue
        mkdir -p "${TMP_VIDEO_DIR}/v${V_IDX}"
        ffmpeg -y -loglevel error -i "$V_SRC" -frames:v "$V_NF" "${TMP_VIDEO_DIR}/v${V_IDX}/frame_%05d.png"
    done <<< "$VIDEO_LIST"
    VIDEO_ARGS=(--video-cache "$TMP_VIDEO_DIR")
fi

# Audio-only exports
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
fi

# Reproducibility hashes mode
if [[ -n "$HASHES_OUT" ]]; then
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" "${VIDEO_ARGS[@]}" --hashes "$HASHES_OUT"
    echo "wrote reproducibility report $HASHES_OUT"
    [[ "$OUT" == "out.mp4" ]] && exit 0
fi

# Interactive HTML5 preview scrubber (Phase 5, self-contained single HTML file)
if [[ -n "$PREVIEW_HTML" ]]; then
    TMP_PREVIEW_DIR="$(mktemp -d "${OUT_DIR}/.prev.XXXXXX")"
    STEP=$(( TOTAL / 18 ))
    [[ $STEP -lt 1 ]] && STEP=1
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" "${VIDEO_ARGS[@]}" --range "0:${TOTAL}:${STEP}" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -i - -vf "scale=640:-2" -q:v 4 "${TMP_PREVIEW_DIR}/f_%03d.jpg"
    python3 - "$PREVIEW_HTML" "$TMP_PREVIEW_DIR" "$WIDTH" "$HEIGHT" "$TOTAL" "$STEP" "$FPS_NUM" <<'PY'
import base64, glob, json, sys
out, d, w, h, total, step, fps = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4]), int(sys.argv[5]), int(sys.argv[6]), int(sys.argv[7])
frames = []
for i, fp in enumerate(sorted(glob.glob(f"{d}/f_*.jpg"))):
    b64 = base64.b64encode(open(fp, "rb").read()).decode("ascii")
    frames.append({"frame": i * step, "src": f"data:image/jpeg;base64,{b64}"})
html = f"""<!doctype html><html><head><meta charset="utf-8"><title>blood-video-engine Preview</title>
<style>body{{margin:0;background:#0b1120;color:#f8fafc;font-family:system-ui,sans-serif;display:flex;flex-direction:column;align-items:center;padding:24px;gap:14px}}
img{{max-width:92vw;max-height:70vh;border-radius:14px;box-shadow:0 20px 60px rgba(0,0,0,.55);border:1px solid #334155}}
.bar{{display:flex;align-items:center;gap:12px;width:min(760px,92vw)}}input[type=range]{{flex:1}}
button{{background:#38bdf8;color:#082f49;border:none;border-radius:8px;padding:7px 14px;font-weight:700;cursor:pointer}}</style></head>
<body><h2>blood-video-engine Preview ({w}x{h}, {total} frames @ {fps} fps)</h2>
<img id="v"><div class="bar"><button id="p">Play</button><input id="s" type="range" min="0" max="{len(frames)-1}" value="0"><span id="lbl"></span></div>
<script>const F={json.dumps(frames)};const v=document.getElementById('v'),s=document.getElementById('s'),lbl=document.getElementById('lbl'),p=document.getElementById('p');
let t=null;function show(i){{v.src=F[i].src;lbl.textContent='Frame '+F[i].frame+' / {total}';s.value=i}}
s.oninput=()=>show(+s.value);p.onclick=()=>{{if(t){{clearInterval(t);t=null;p.textContent='Play'}}else{{p.textContent='Pause';t=setInterval(()=>show((+s.value+1)%F.length),220)}}}};show(0);</script></body></html>"""
open(out, "w").write(html)
print(f"wrote preview {out} ({len(frames)} scrubbed frames)")
PY
    exit 0
fi

if [[ -n "$STILL_FRAME" ]]; then
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" "${VIDEO_ARGS[@]}" --frame "$STILL_FRAME" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -i - -frames:v 1 "$OUT"
    echo "wrote still $OUT (frame ${STILL_FRAME}, ${WIDTH}x${HEIGHT})"
    exit 0
fi

if [[ -n "$FRAMES_SPEC" ]]; then
    if [[ "$FRAMES_SPEC" == *","* ]]; then
        mkdir -p "$OUT"
        IFS=, read -ra F_LIST <<< "$FRAMES_SPEC"
        for f in "${F_LIST[@]}"; do
            PAD="$(printf "%05d" "$f")"
            ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" "${VIDEO_ARGS[@]}" --frame "$f" | ffmpeg -y -loglevel error \
                -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -i - -frames:v 1 "${OUT}/frame_${PAD}.png"
        done
        echo "wrote ${#F_LIST[@]} frame still(s) into $OUT"
        exit 0
    elif [[ "$FRAMES_SPEC" == *"-"* ]]; then
        IFS=- read -r R_START R_END <<< "$FRAMES_SPEC"
        ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" "${VIDEO_ARGS[@]}" --range "${R_START}:$((R_END + 1)):1" | ffmpeg -y -loglevel error \
            -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -r "${FPS_NUM}/${FPS_DEN}" -i - \
            -c:v libx264 -crf "$CRF" -pix_fmt "$CFG_PIXFMT" -movflags +faststart "$OUT"
        echo "wrote frame range $OUT (${R_START}..${R_END})"
        exit 0
    fi
fi

if [[ -n "$STRIP_SPEC" ]]; then
    IFS=: read -r S_START S_END S_STEP <<< "$STRIP_SPEC"
    S_STEP="${S_STEP:-1}"
    COUNT=$(( (S_END - S_START + S_STEP - 1) / S_STEP ))
    [[ $COUNT -lt 1 ]] && COUNT=1
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" "${VIDEO_ARGS[@]}" --range "${S_START}:${S_END}:${S_STEP}" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -i - \
        -vf "scale=320:-2,tile=${COUNT}x1:padding=6:margin=8:color=0x11131a" -frames:v 1 "$OUT"
    echo "wrote strip $OUT (${S_START}:${S_END}:${S_STEP}, ${COUNT} panels)"
    exit 0
fi

if [[ -n "$SHEET_COLS" ]]; then
    STEP=$(( TOTAL / (SHEET_COLS * 2) ))
    [[ $STEP -lt 1 ]] && STEP=1
    COUNT=$(( (TOTAL + STEP - 1) / STEP ))
    ROWS=$(( (COUNT + SHEET_COLS - 1) / SHEET_COLS ))
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" "${VIDEO_ARGS[@]}" --range "0:${TOTAL}:${STEP}" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -i - \
        -vf "scale=480:-2,tile=${SHEET_COLS}x${ROWS}:padding=8:margin=10:color=0x11131a" -frames:v 1 "$OUT"
    echo "wrote sheet $OUT (${SHEET_COLS}x${ROWS}, step=${STEP})"
    exit 0
fi

VF=""
if [[ "$GRAIN" -gt 0 ]]; then VF="noise=c0s=${GRAIN}:allf=t"; fi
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
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${RENDER_ALPHA_FLAGS[@]}" "${TEXT_ARGS[@]}" "${VIDEO_ARGS[@]}" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt "$IN_PIXFMT" -s "${WIDTH}x${HEIGHT}" -r "${FPS_NUM}/${FPS_DEN}" -i - \
        "${OUT}/frame_%05d.png"
    echo "wrote PNG sequence $OUT/frame_*.png (${WIDTH}x${HEIGHT}, ${TOTAL} frames, transparent=${TRANSPARENT})"
    exit 0
fi

if [[ "$CODEC" == "gif" ]]; then
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" "${VIDEO_ARGS[@]}" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -r "${FPS_NUM}/${FPS_DEN}" -i - \
        -vf "split[s0][s1];[s0]palettegen[p];[s1][p]paletteuse" "$OUT"
    echo "wrote GIF $OUT (${WIDTH}x${HEIGHT}, ${TOTAL} frames)"
    exit 0
fi

V_ARGS=(-c:v libx264 -crf "$CRF" -movflags +faststart)
A_ARGS=(-c:a aac -b:a 192k)
case "$CODEC" in
    h264)
        V_ARGS=(-c:v libx264 -crf "$CRF" -movflags +faststart)
        if [[ "$TRANSPARENT" == "1" ]]; then
            echo "warning: codec 'h264' does not preserve alpha; use vp9 (.webm), prores (.mov), or png_seq" >&2
        fi ;;
    hevc|h265)
        V_ARGS=(-c:v libx265 -crf "$CRF" -tag:v hvc1 -movflags +faststart)
        if [[ "$TRANSPARENT" == "1" ]]; then
            echo "warning: codec '$CODEC' does not preserve alpha; use vp9 (.webm), prores (.mov), or png_seq" >&2
        fi ;;
    vp9)
        if [[ "$TRANSPARENT" == "1" ]]; then
            V_ARGS=(-c:v libvpx-vp9 -crf "$CRF" -b:v 0 -pix_fmt yuva420p -auto-alt-ref 0)
            VF="format=yuva420p"
            if [[ "$BT709" == "1" ]]; then
                VF="scale=in_range=pc:out_range=tv:out_color_matrix=bt709,format=yuva420p,setparams=range=tv:colorspace=bt709:color_primaries=bt709:color_trc=bt709"
            fi
        else
            V_ARGS=(-c:v libvpx-vp9 -crf "$CRF" -b:v 0)
        fi
        A_ARGS=(-c:a libopus -b:a 128k) ;;
    prores)
        if [[ "$TRANSPARENT" == "1" ]]; then
            V_ARGS=(-c:v prores_ks -profile:v 4 -pix_fmt yuva444p10le)
            VF="format=yuva444p10le"
        else
            V_ARGS=(-c:v prores_ks -profile:v 3)
            VF="format=yuv422p10le"
        fi
        A_ARGS=(-c:a pcm_s16le) ;;
    *) echo "error: unsupported codec '$CODEC'" >&2; exit 1 ;;
esac

if [[ "$AUDIO_ENABLED" == "1" ]]; then
    TMP_WAV="$(mktemp "${OUT_DIR}/.mix.XXXXXX.wav")"
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" --audio "$TMP_WAV" >&2
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${RENDER_ALPHA_FLAGS[@]}" "${TEXT_ARGS[@]}" "${VIDEO_ARGS[@]}" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt "$IN_PIXFMT" -s "${WIDTH}x${HEIGHT}" -r "${FPS_NUM}/${FPS_DEN}" -i - \
        -i "$TMP_WAV" \
        -vf "$VF" "${CARGS[@]}" "${V_ARGS[@]}" "${A_ARGS[@]}" \
        -shortest "$OUT"
else
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${RENDER_ALPHA_FLAGS[@]}" "${TEXT_ARGS[@]}" "${VIDEO_ARGS[@]}" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt "$IN_PIXFMT" -s "${WIDTH}x${HEIGHT}" -r "${FPS_NUM}/${FPS_DEN}" -i - \
        -vf "$VF" "${CARGS[@]}" "${V_ARGS[@]}" "$OUT"
fi

if [[ "$WANT_POSTER" == "1" || "$CFG_POSTER" -ge 0 ]]; then
    P_FRAME="${CFG_POSTER}"
    [[ "$P_FRAME" -lt 0 ]] && P_FRAME=$(( TOTAL / 2 ))
    POSTER_OUT="${OUT%.*}.poster.jpg"
    ./engine-bin --config "$CFG" "${CLI_FLAGS[@]}" "${TEXT_ARGS[@]}" "${VIDEO_ARGS[@]}" --frame "$P_FRAME" | ffmpeg -y -loglevel error \
        -f rawvideo -pix_fmt rgb24 -s "${WIDTH}x${HEIGHT}" -i - -frames:v 1 -q:v 2 "$POSTER_OUT"
    echo "wrote poster $POSTER_OUT (frame ${P_FRAME})"
fi

# Phase 7 multi-aspect export (9:16 vertical + 1:1 square alongside 16:9 master)
if [[ "$MULTI_ASPECT" == "1" ]]; then
    BASE="${OUT%.*}"
    ffmpeg -y -loglevel error -i "$OUT" -vf "scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920" -c:v libx264 -crf "$CRF" -c:a copy "${BASE}_9x16.mp4"
    ffmpeg -y -loglevel error -i "$OUT" -vf "scale=1080:1080:force_original_aspect_ratio=increase,crop=1080:1080" -c:v libx264 -crf "$CRF" -c:a copy "${BASE}_1x1.mp4"
    echo "wrote multi-aspect exports: ${BASE}_9x16.mp4 and ${BASE}_1x1.mp4"
fi

echo "wrote $OUT (${WIDTH}x${HEIGHT}, ${FPS_NUM}/${FPS_DEN} fps, ${TOTAL} frames, codec=${CODEC}, crf=${CRF}, audio=${AUDIO_ENABLED})"
