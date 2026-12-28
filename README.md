# blood-video-engine (`v0.14.0`)

A deterministic, zero-FFI pure **Blood** programmatic video & motion-graphics engine with **100 original style packs across 15 categories ([`styles/INDEX.md`](styles/INDEX.md))**, **pure-Blood zero-FFmpeg image sequence export**, parallel chunked rendering, interactive HTML5 Studio player, HTTP render job queue API, AI scene writer CLI, Whisper.cpp transcription wrapper, software 3D, Lottie, bilingual captions, spectral audio reactivity, and cinema post-FX:

- **Enforced Modular Architecture (`v0.14.0`, [`scripts/check_architecture.sh`](scripts/check_architecture.sh))**: 32 pure-Blood files under a single `namespace engine` split into `core/` (25 files incl. `core/encoders.blood`, zero film symbols), `styles_engine/` (3 files), `films/` (2 files via `film_registry.blood`), and pure-data `styles/` (100 packs).
- **100 Original Style Packs ([`styles/INDEX.md`](styles/INDEX.md))**: `styles/<slug>/{style.json,GUIDE.md,demo.json}` covering Screens & UI, Data & Maps, Line Diagrams, Games, Light & Lines, Graphic & Type, Sketch & Board, Print, Film & Tape, Edit & Documentary, Cartoons, Traditional Crafts, Painting, Instruments, and 3D & Miniature — 100% original MIT-licensed guides and 10s demos (zero CC BY-NC text copied). Verified 100/100 by [`scripts/verify_styles.sh`](scripts/verify_styles.sh) + [`styles/hashes.json`](styles/hashes.json).
- **Pure-Blood Zero-FFmpeg Sequence Export ([`core/encoders.blood`](core/encoders.blood))**: `--export-seq DIR --seq-fmt png|bmp|ppm|qoi` exports deterministic frame sequences directly via `pkg/image` with zero FFmpeg calls (tested with a blocking `ffmpeg` shim in [`scripts/test_encoders.sh`](scripts/test_encoders.sh)).
- **Speed, Studio, API, Writer & Captions (`v0.13.0`)**:
  - Parallel multi-core renderer + SHA-256 chunk disk cache ([`scripts/render_parallel.sh`](scripts/render_parallel.sh))
  - Self-contained HTML5 Studio & Timeline Player ([`tools/studio_player.py`](tools/studio_player.py))
  - Stdlib HTTP render job queue API & worker runner ([`tools/render_api.py`](tools/render_api.py))
  - AI scene writer CLI: deterministic `local` planner + optional `OPENAI_API_KEY` ([`tools/scene_writer.py`](tools/scene_writer.py))
  - Optional Whisper.cpp wrapper + offline `--from-whisper-json` / `--mock-json` SRT/VTT/JSON converter ([`scripts/transcribe.sh`](scripts/transcribe.sh))
- **Optical Tilt-Shift Miniature Film ([`films/tilt_shift_film.blood`](films/tilt_shift_film.blood), [`examples/harbor_morning.json`](examples/harbor_morning.json))**: 1920×1080 @ 60 fps, 38s (2280 frames) 6-shot coastal town miniature film using real 2-pass separable optical DoF blur (`apply_tilt_shift`, `tilt_shift_blur`/`tilt_shift_focus`/`tilt_shift_band`).
- **15 Procedural Overlays & Post-FX**: deterministic hand-drawn `sketch_stroke` ([`styles_engine/style_strokes.blood`](styles_engine/style_strokes.blood): jitter, dashes, `draw_on`), ordered 4×4 Bayer `apply_dither`, bright-pass `apply_bloom`, `apply_pixelate`, `frame_step`, and `grid_mode` overlays (`blueprint`, `swiss`, `ruled`, `dots`, `frame`, `brackets`, `terminal`, `pixel`, `circuit`, `transit`, `spreadsheet`, `hatch`, `radar`, `comic`).
- **3D Meshes, Lottie, Video Layers & Spectral Audio**: pure-Blood `mesh_3d` renderer (`cube`, `pyramid`, `octahedron`, back-face culling, Lambertian shading, wireframe), Lottie JSON subset animation (`lottie`), `ffmpeg` pre-decoded `video` clip layers, 10-band DFT spectral `audio_meter`, word-staggered text reveals (`stagger_mode: "word"`), **WebVTT** (`.vtt`) + **SRT** subtitles with stacked bilingual Hindi/English pill rendering (`text_alt`).
- **Batch, Multi-Aspect, Hashes, Preview & Templates**: `render`/`still`/`list` subcommands, `--csv` batch rendering, `--multi-aspect` (`16:9` + `9:16` + `1:1`), `--hashes` FNV-1a determinism reports, `--preview` self-contained HTML5 frame-scrubber, and ready-to-use `templates/` (`quote.json`, `product_promo.json`, `lower_third.json`, `bar_chart.json`).
- **Universal JSON `tracks`, `color_tracks`, Blend Modes, Masks & SDK**: inline `interpolate()` / `interpolateColors()` on any layer property, custom springs, monotone splines, `z_index`, `anchor`, nested `sequence`/`group`/`series` `children`, Photoshop/CSS blend modes, masks/clips, CSS filters, and `CompositionRegistry` (`--code-comp remotion_sdk_demo`).
- **24 built-in presets + 100 style packs**, all-font/multi-script typography (Pango/HarfBuzz/Cairo), vector fonts (`vector_text`), and audio mastering (`-14 LUFS`, ducking, silence windows, J/L-cut `lead_ms`, BPM `--cuecheck`).

See [`styles/INDEX.md`](styles/INDEX.md), [`styles/LICENSES.md`](styles/LICENSES.md), [`STYLES_PLAN.md`](STYLES_PLAN.md), [`BUILD_PLAN.md`](BUILD_PLAN.md), [`docs/PLATFORM_SUPPORT.md`](docs/PLATFORM_SUPPORT.md), [`docs/COMPARISON.md`](docs/COMPARISON.md), [`docs/GUIDE.md`](docs/GUIDE.md), [`CUSTOMIZATION.md`](CUSTOMIZATION.md), and [`CONTEXT.md`](CONTEXT.md).

## Directory Layout

```text
core/             25 pure-Blood engine modules (incl. encoders.blood, scene.blood, main.blood)
styles_engine/     3 style-engine modules (styles.blood, style_strokes.blood, custom_defs.blood)
films/             2 film modules (film_registry.blood, tilt_shift_film.blood)
styles/          100 pure-data MIT style packs (style.json, GUIDE.md, demo.json) + hashes.json
templates/       Ready scene templates (quote, product_promo, lower_third, bar_chart)
examples/        Showcase configs incl. harbor_morning.json (1080p60, 38s) & batch_demo.csv
tools/           text_bridge.c, studio_player.py, render_api.py, scene_writer.py
scripts/         check_architecture.sh, verify_styles.sh, render_parallel.sh, transcribe.sh, test_*.sh
docs/            COMPARISON.md, GUIDE.md, PLATFORM_SUPPORT.md
package.blood    Zero-FFI Blood package manifest
engine_tests.blood  20 unit tests
render.sh        Primary ffmpeg encode/mux wrapper
```

## Features & Typography

- **All fonts, all scripts, zero blocky pixels ([`tools/text_bridge.c`](tools/text_bridge.c), [`core/text_manifest.blood`](core/text_manifest.blood)):**
  - Powered by **Pango + HarfBuzz + Cairo + Fontconfig** as a clean standalone boundary tool (so the Blood engine stays 100% pure zero-FFI).
  - Supports every installed system font (`Inter Display`, `Inter`, `Bitstream Charter`, `Noto Sans Devanagari`, `Lohit Devanagari`, `Noto Mono`, `Noto Serif`, `Noto Color Emoji`, etc.) plus custom `.ttf`/`.otf`/`.ttc` files dropped into `fonts/`.
  - Shapes complex scripts natively (**Hindi/Devanagari**, Marathi, Tamil, Bengali, Arabic RTL, CJK) and preserves **full-color Emoji**, with weights `100–900`, italics, letter-spacing, line-height, wrapping, alignment, linear-gradient text, outer strokes, soft drop shadows / neon glows, and reveal animations (`slide_up`, `fade`, `pop`/`bounce`, `wipe_left`, `typewriter`, `none`).
  - Automatically falls back to the built-in 5×7 font if `tools/text_bridge` isn't available.
- **Built-in presets ([`styles_engine/styles.blood`](styles_engine/styles.blood)) & organic primitives ([`core/canvas.blood`](core/canvas.blood)):**
  - 24 built-in style presets (`glass`, `keynote`, `editorial`, `neon`, `sunset`, `minimal`, `bauhaus`, `festive`, etc.) plus 100 data-driven packs under `styles/`.
  - `aurora_bg`, `wave_ribbon`, `particles`, `glass_card`, `badge`, `rotated_card`, `ring_chart`, `line_chart`, `bar_chart`, vignette, grain, `-14.0 LUFS` / `-1.0 dBTP` procedural audio bed & foley, BS.1770-4 QA, `.srt`/`.vtt` import/export, frosted captions, audio-reactive equalizer bars, camera rig, and Unicode-aware `--readcheck`.

## Requirements

- [Blood compiler](https://github.com/anomalyco/blood) `0.0.25+` (with Clang 16+)
- `python3` (for `tools/*.py` and `scripts/transcribe.sh` / `scripts/verify_styles.sh`)
- `ffmpeg` (for video encoding/muxing in `render.sh` and `scripts/render_parallel.sh`; **not** required for `--export-seq`)
- Optional: `libpango1.0-dev`, `libcairo2-dev`, `fonts-inter`, `fonts-noto-core`, `fonts-noto-color-emoji`, and external `whisper-cli` / `whisper-cpp` for live speech transcription

## Quick Start

```sh
# Validate, test (20/20), lint, and check architecture + 100/100 style hashes
blood check
blood test
blood lint
bash scripts/check_architecture.sh
bash scripts/verify_styles.sh

# Build & render default 1280x720 showcase (or Harbor Morning 1080p60 film)
blood build -o engine-bin
bash render.sh out/glass.mp4 video.json
bash render.sh out/harbor_morning.mp4 examples/harbor_morning.json

# Pure-Blood zero-FFmpeg image sequence export (png | bmp | ppm | qoi)
./engine-bin --config templates/quote.json --scale 0.5 --range 0:3:1 --export-seq out/seq --seq-fmt png

# Parallel chunked renderer with SHA-256 disk chunk cache
bash scripts/render_parallel.sh --config templates/quote.json --out out/parallel.mp4 --workers 4 --cache-dir out/cache

# Interactive HTML5 Studio & Timeline Player
python3 tools/studio_player.py --config templates/quote.json --video out/parallel.mp4 --out out/studio.html

# HTTP render job queue API (defaults: 127.0.0.1:8787, 2 workers)
python3 tools/render_api.py --host 127.0.0.1 --port 8787 --workers 2 --work-dir out/api_jobs

# AI scene writer CLI (local deterministic planner; set OPENAI_API_KEY for --provider openai)
python3 tools/scene_writer.py --prompt "Blueprint architecture overview" --aspect 16:9 --out out/written.json

# Whisper.cpp transcription wrapper (offline JSON conversion or live external whisper-cli)
bash scripts/transcribe.sh --from-whisper-json sample.json --format srt --out out/subs.srt
bash scripts/transcribe.sh --input assets/vo.wav --model models/ggml-base.bin --dry-run
```

Run the standalone verification suites:

```sh
bash scripts/test_encoders.sh
bash scripts/test_transcribe.sh
bash scripts/test_parallel_studio.sh
bash scripts/test_render_api.sh
bash scripts/test_scene_writer.sh
```

## CLI Modes

```sh
./engine-bin --config video.json --info
./engine-bin --config video.json --schema
./engine-bin --config examples/custom_studio.json --list-styles
./engine-bin --config examples/custom_studio.json --list-fonts
./engine-bin --config examples/custom_studio.json --list-anims
./engine-bin --config video.json --text-manifest out/m.txt --text-cache out/tc
./engine-bin --config video.json --text-cache out/tc --frame 60 > frame.rgb
./engine-bin --config video.json --text-cache out/tc --range 18:264:44 > strip.rgb
./engine-bin --config video.json --events
./engine-bin --config video.json --audio out/mix.wav
./engine-bin --config video.json --audio-qa
./engine-bin --config video.json --srt out/subs.srt
./engine-bin --config video.json --vtt out/subs.vtt
./engine-bin --config video.json --readcheck
```
