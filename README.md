<p align="center">
  <img src="assets/image_f1cbd809.jpg"  />
</p>


# <img src="assets/logo.svg" alt="" width="36" align="absmiddle" /> blood-video-engine (v0.17.0)

A deterministic, zero-FFI pure **Blood** programmatic video & motion-graphics engine with **100 original style packs across 15 categories ([`styles/INDEX.md`](styles/INDEX.md))**, **pure-Blood zero-FFmpeg draft H.264 + 48 kHz stereo AAC-LC `+faststart` MP4 export, MP4 header probe, and image sequence export**, parallel chunked rendering, `std.tasks` multi-core row bands, Agent DX JSON CLI modes, interactive HTML5 Studio player, HTTP render job queue API, AI scene writer CLI, Whisper.cpp transcription wrapper, software 3D, Lottie, bilingual captions, spectral audio reactivity, and cinema post-FX:

- **Enforced Modular Architecture ([`scripts/check_architecture.sh`](scripts/check_architecture.sh))**: 51 pure-Blood files with zero `Pipe` or C FFI split into `core/` (27 files, zero film symbols), `codecs/h264/` (8 files, `namespace engine.h264`), `codecs/sound/` (8 files, `namespace engine.sound`), `codecs/mp4_probe.blood` (1 file, `namespace engine.mp4_probe`), `styles_engine/` (3 files), `films/` (2 files via `film_registry.blood`), root (`package.blood`, `engine_tests.blood`), and pure-data `styles/` (100 packs).
- **100 Original Style Packs ([`styles/INDEX.md`](styles/INDEX.md))**: `styles/<slug>/{style.json,GUIDE.md,demo.json}` covering 15 categories — 100% original MIT-licensed guides and 10s demos (zero CC BY-NC text copied). Verified 100/100 by [`scripts/verify_styles.sh`](scripts/verify_styles.sh) + [`styles/hashes.json`](styles/hashes.json).
- **Pure-Blood Zero-FFmpeg Video, Audio, Probe & Sequence Export ([`codecs/`](codecs/mp4_probe.blood), [`core/encoders.blood`](core/encoders.blood), [`core/yuv.blood`](core/yuv.blood))**:
  - `--pure-mp4 OUT.mp4 [--pure-qp 12..51]` writes a Constrained Baseline H.264 `+faststart` (`moov` before `mdat`) draft MP4 with **48 kHz stereo AAC-LC audio @ 192 kbps (`-1.0 dBTP` true-peak limiter)** automatically when `audio_enabled` and unmuted (or video-only with `--muted`), with zero FFmpeg calls (tested with blocking `ffmpeg`/`ffprobe` shims in [`scripts/test_pure_mp4.sh`](scripts/test_pure_mp4.sh) and [`scripts/test_pure_mp4_audio.sh`](scripts/test_pure_mp4_audio.sh)). Use `render.sh` / `scripts/render_parallel.sh` (`libx264`) for final masters since `engine.h264` omits deblocking, CABAC, and B-frames.
  - `--probe-mp4 PATH` inspects MP4 headers without `ffprobe` via [`codecs/mp4_probe.blood`](codecs/mp4_probe.blood), printing JSON metadata.
  - `codecs/sound/mp3.blood` provides pure-Blood MP3 decoding (CC0 1.0 `minimp3`-derived; ISO/IEC 11172-3/14496-3 tables in `codecs/sound/tables.blood`).
  - `--export-seq DIR --seq-fmt png|bmp|ppm|qoi` exports deterministic frame sequences via `pkg/image` with zero FFmpeg calls (tested by [`scripts/test_encoders.sh`](scripts/test_encoders.sh)).
- **Speed, Agent DX, Determinism, Studio, API, Writer & Captions**:
  - 17 CSS/Skia blend modes + `std.tasks.par_for_chunks_mut` parallel row bands ([`core/layer_fx.blood`](core/layer_fx.blood), [`core/yuv.blood`](core/yuv.blood))
  - Agent DX JSON modes: `--doctor`, `--check-json` (`0`/`1`/`2` exit codes), and `--review-frames` ([`core/doctor.blood`](core/doctor.blood), tested by [`scripts/test_dx.sh`](scripts/test_dx.sh))
  - Worker-count (`1` vs `3`) and cold/warm cache RGB24 determinism verifier ([`scripts/test_determinism.sh`](scripts/test_determinism.sh)) + stage cost profiler ([`scripts/bench_costs.sh`](scripts/bench_costs.sh))
  - Parallel multi-core renderer + SHA-256 chunk disk cache ([`scripts/render_parallel.sh`](scripts/render_parallel.sh))
  - Self-contained HTML5 Studio & Timeline Player ([`tools/studio_player.py`](tools/studio_player.py))
  - Stdlib HTTP render job queue API & worker runner ([`tools/render_api.py`](tools/render_api.py))
  - AI scene writer CLI: deterministic `local` planner + optional `OPENAI_API_KEY` ([`tools/scene_writer.py`](tools/scene_writer.py))
  - Optional Whisper.cpp wrapper + offline `--from-whisper-json` / `--mock-json` SRT/VTT/JSON converter ([`scripts/transcribe.sh`](scripts/transcribe.sh))
- **Optical Tilt-Shift Miniature Film ([`films/tilt_shift_film.blood`](films/tilt_shift_film.blood), [`examples/harbor_morning.json`](examples/harbor_morning.json))**: 1920×1080 @ 60 fps, 38s (2280 frames) 6-shot coastal town miniature film using real 2-pass separable optical DoF blur (`apply_tilt_shift`).
- **3D Meshes, Lottie, Video Layers, Overlays & Audio**: pure-Blood `mesh_3d` (`cube`, `pyramid`, `octahedron`), Lottie subset (`lottie`), `ffmpeg` pre-decoded `video` layers, 10-band DFT `audio_meter`, `sketch_stroke`, Bayer dither, bloom, pixelate, 14 `grid_mode` overlays, **WebVTT** + **SRT** bilingual Hindi/English captions (`text_alt`), `-14 LUFS` mastering, universal `tracks`/`color_tracks`, `CompositionRegistry` (`--code-comp remotion_sdk_demo`), `--csv` batch, `--multi-aspect`, `--hashes`, and `--preview`.

See [`NOTICE.md`](NOTICE.md), [`styles/INDEX.md`](styles/INDEX.md), [`styles/LICENSES.md`](styles/LICENSES.md), [`STYLES_PLAN.md`](STYLES_PLAN.md), [`BUILD_PLAN.md`](BUILD_PLAN.md), [`docs/PLATFORM_SUPPORT.md`](docs/PLATFORM_SUPPORT.md), [`docs/COMPARISON.md`](docs/COMPARISON.md), [`docs/GUIDE.md`](docs/GUIDE.md), [`CUSTOMIZATION.md`](CUSTOMIZATION.md), and [`CONTEXT.md`](CONTEXT.md).

## Directory Layout

```text
core/               27 pure-Blood engine modules (incl. yuv, doctor, encoders, scene, main)
codecs/h264/         8 pure-Blood H.264 encoder & +faststart MP4 muxer files (engine.h264, Apache-2.0)
codecs/sound/        8 pure-Blood AAC-LC / MP3 codec files (engine.sound, Apache-2.0 + CC0 minimp3 + ISO)
codecs/mp4_probe.blood  Zero-ffprobe MP4 header probe (engine.mp4_probe, Apache-2.0)
styles_engine/       3 style-engine modules (styles.blood, style_strokes.blood, custom_defs.blood)
films/               2 film modules (film_registry.blood, tilt_shift_film.blood)
styles/            100 pure-data MIT style packs (style.json, GUIDE.md, demo.json) + hashes.json
templates/         Ready scene templates (quote, product_promo, lower_third, bar_chart)
examples/          Showcase configs incl. harbor_morning.json (1080p60, 38s) & batch_demo.csv
tools/             text_bridge.c, studio_player.py, render_api.py, scene_writer.py
scripts/           check_architecture.sh, verify_styles.sh, render_parallel.sh, bench_costs.sh,
                   transcribe.sh, test_*.sh (9 suites)
docs/              COMPARISON.md, GUIDE.md, PLATFORM_SUPPORT.md
.github/workflows/ ci.yml (ubuntu-24.04, pinned checkout SHA & Blood 0.0.25 SHA-256)
package.blood      Zero-FFI Blood package manifest
engine_tests.blood 25 engine tests (+ 18 in codecs/h264/ + 10 in codecs/sound/ = 53 total)
NOTICE.md          Apache-2.0, CC0 1.0 minimp3 & ISO table notices; MIT / zero CC BY-NC / zero GPL/LGPL
render.sh          Primary ffmpeg encode/mux wrapper
```

## Features & Typography

- **All fonts, all scripts, zero blocky pixels ([`tools/text_bridge.c`](tools/text_bridge.c), [`core/text_manifest.blood`](core/text_manifest.blood)):** standalone Pango + HarfBuzz + Cairo + Fontconfig boundary supporting installed system fonts and custom `.ttf`/`.otf`/`.ttc` files in `fonts/`, native Devanagari/Arabic/CJK shaping, color Emoji, weights `100–900`, gradients, strokes, shadows, and reveal animations (falls back cleanly to the built-in 5×7 font if `tools/text_bridge` isn't available).
- **24 built-in presets ([`styles_engine/styles.blood`](styles_engine/styles.blood)) + 100 style packs (`styles/`):** organic primitives (`aurora_bg`, `wave_ribbon`, `particles`, `glass_card`, `badge`, `rotated_card`, `ring_chart`, `line_chart`, `bar_chart`), vignette, grain, `-14.0 LUFS` / `-1.0 dBTP` audio mastering, BS.1770-4 QA, camera rig, and Unicode-aware `--readcheck`.

## Requirements

- [Blood compiler](https://github.com/anomalyco/blood) `0.0.25+` (with Clang 16+)
- `python3` (for `tools/*.py`, `scripts/transcribe.sh`, `scripts/verify_styles.sh`, and test suites)
- `ffmpeg` (for final-master encoding/muxing in `render.sh` and `scripts/render_parallel.sh`; **not** required for `--pure-mp4`, `--probe-mp4`, or `--export-seq`)
- Optional: `libpango1.0-dev`, `libcairo2-dev`, `fonts-inter`, `fonts-noto-core`, `fonts-noto-color-emoji`, and external `whisper-cli` / `whisper-cpp` for live speech transcription

## Quick Start

```sh
# Validate, test (53/53), lint, and check architecture + 100/100 style hashes
blood check
blood test
blood lint
bash scripts/check_architecture.sh
bash scripts/verify_styles.sh

# Build & render default 1280x720 showcase (or Harbor Morning 1080p60 film)
blood build -o engine-bin
bash render.sh out/glass.mp4 video.json
bash render.sh out/harbor_morning.mp4 examples/harbor_morning.json

# Pure-Blood zero-FFmpeg draft H.264 + 48 kHz stereo AAC-LC +faststart MP4 (--muted for video-only)
./engine-bin --config examples/build_plan_showcase.json --scale 0.25 --range 0:30:1 --pure-mp4 out/draft.mp4 --pure-qp 24
./engine-bin --config templates/quote.json --scale 0.5 --range 0:15:1 --muted --pure-mp4 out/draft_muted.mp4

# Pure-Blood zero-ffprobe MP4 header probe (JSON output)
./engine-bin --probe-mp4 out/draft.mp4

# Pure-Blood zero-FFmpeg image sequence export (png | bmp | ppm | qoi)
./engine-bin --config templates/quote.json --scale 0.5 --range 0:3:1 --export-seq out/seq --seq-fmt png

# Agent DX JSON modes (readiness, validation exit 0/1/2, review keyframes)
./engine-bin --doctor
./engine-bin --config templates/quote.json --check-json
./engine-bin --config templates/quote.json --review-frames

# Parallel chunked renderer with SHA-256 disk chunk cache & stage cost profiler
bash scripts/render_parallel.sh --config templates/quote.json --out out/parallel.mp4 --workers 4 --cache-dir out/cache
bash scripts/bench_costs.sh --config examples/build_plan_showcase.json --frames 15 --scale 0.5 --json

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
bash scripts/test_pure_mp4.sh
bash scripts/test_pure_mp4_audio.sh
bash scripts/test_dx.sh
bash scripts/test_determinism.sh
bash scripts/test_encoders.sh
bash scripts/test_transcribe.sh
bash scripts/test_parallel_studio.sh
bash scripts/test_render_api.sh
bash scripts/test_scene_writer.sh
```

## CLI Modes

```sh
./engine-bin --probe-mp4 out/draft.mp4
./engine-bin --doctor
./engine-bin --config video.json --check-json
./engine-bin --config video.json --review-frames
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
