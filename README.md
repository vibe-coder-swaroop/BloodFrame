<p align="center">
  <img src="assets/image_f1cbd809.jpg"  />
</p>


# <img src="assets/logo.svg" alt="" width="36" align="absmiddle" /> blood-video-engine (v0.20.0)

A deterministic, zero-FFI pure **Blood** programmatic video & motion-graphics engine with **100 original style packs across 15 categories ([`styles/INDEX.md`](styles/INDEX.md))**, **strict downward-only module layering (`0` upward refs)**, **transparent RGBA WebM/MOV/PNG exports**, **per-frame content-addressed caching**, **pure-Blood zero-FFmpeg draft H.264 + 48 kHz stereo AAC-LC `+faststart` MP4 export & MP4 header probe**, **smooth 60 fps presets/splines/analyzer**, **pixel-accurate `--pick` layer inspection**, parallel chunked rendering, `std.tasks` multi-core row bands, Agent DX JSON CLI modes, contact-sheet snapshots, SSIM picture tests, POSIX Linux installer, interactive HTML5 Studio player, HTTP render job queue API, AI scene writer CLI, Whisper.cpp transcription wrapper, pre-render layout & flash/loop checks, software 3D, Lottie, bilingual captions, spectral audio reactivity, and cinema post-FX:

- **Enforced Modular Architecture ([`scripts/check_architecture.sh`](scripts/check_architecture.sh), [`scripts/check_layers.sh`](scripts/check_layers.sh))**: 54 pure-Blood files with zero `Pipe` or C FFI split into `core/` (30 files incl. `errors.blood`, `pick.blood` & `frame_cache.blood`, zero film symbols), `codecs/h264/` (8 files, `namespace engine.h264`), `codecs/sound/` (8 files, `namespace engine.sound`), `codecs/mp4_probe.blood` (1 file, `namespace engine.mp4_probe`), `styles_engine/` (3 files), `films/` (2 files via `film_registry.blood`), root (`package.blood`, `engine_tests.blood`), and pure-data `styles/` (100 packs). `bash scripts/check_layers.sh --strict` exits `0` (**`0` upward refs / `0` edges**; T0=`28`, T1=`22`, T2=`1`, T3=`1`).
- **100 Original Style Packs ([`styles/INDEX.md`](styles/INDEX.md))**: `styles/<slug>/{style.json,GUIDE.md,demo.json}` covering 15 categories — 100% original MIT-licensed guides and 10s demos (zero CC BY-NC text copied). Verified 100/100 by [`scripts/verify_styles.sh`](scripts/verify_styles.sh) + [`styles/hashes.json`](styles/hashes.json).
- **Pure-Blood Zero-FFmpeg Video, Audio, Probe & Sequence Export ([`codecs/`](codecs/mp4_probe.blood), [`core/encoders.blood`](core/encoders.blood), [`core/yuv.blood`](core/yuv.blood))**:
  - `--pure-mp4 OUT.mp4 [--pure-qp 12..51]` writes a Constrained Baseline H.264 `+faststart` (`moov` before `mdat`) draft MP4 with **48 kHz stereo AAC-LC audio @ 192 kbps (`-1.0 dBTP` true-peak limiter)** automatically when `audio_enabled` and unmuted (or video-only with `--muted`), with zero FFmpeg calls (tested with blocking `ffmpeg`/`ffprobe` shims in [`scripts/test_pure_mp4.sh`](scripts/test_pure_mp4.sh) and [`scripts/test_pure_mp4_audio.sh`](scripts/test_pure_mp4_audio.sh)). Use `render.sh` / `scripts/render_parallel.sh` (`libx264`) for final masters or `--transparent` WebM/ProRes 4444.
  - `--probe-mp4 PATH` inspects MP4 headers without `ffprobe` via [`codecs/mp4_probe.blood`](codecs/mp4_probe.blood), printing JSON metadata.
  - `codecs/sound/mp3.blood` provides pure-Blood MP3 decoding (CC0 1.0 `minimp3`-derived; ISO/IEC 11172-3/14496-3 tables in `codecs/sound/tables.blood`).
  - `--export-seq DIR --seq-fmt png|bmp|ppm|qoi` exports deterministic frame sequences via `pkg/image` with zero FFmpeg calls (tested by [`scripts/test_encoders.sh`](scripts/test_encoders.sh)).
- **Smooth Motion, Quality Presets, Hit-Testing & Shared Timing Grid (Phase 10 & Phase 11)**:
  - `--quality draft|standard|high` sets shutter & CRF presets (`draft`: 1 / 26, `standard`: 3 / 180° / 19, `high`: 5 / 180° / 15).
  - Rational `24`/`30`/`60` fps parity verified by [`scripts/test_rational_fps.sh`](scripts/test_rational_fps.sh) (`12/12` pairs byte-exact with `grain=0`; frame-index-seeded grain drift documented and tracked in [`docs/PHASE10_AUDIT.md`](docs/PHASE10_AUDIT.md), whose line numbers reflect pre-Wave-8 state).
  - Continuous-velocity Hermite splines (`cubic_hermite`, `interpolate_hermite` in [`core/interpolation.blood`](core/interpolation.blood)), named spring presets (`smooth`, `snappy`, `gentle`, `bounce` in [`core/animations.blood`](core/animations.blood)), subpixel bilinear helpers (`sample_rgb_bilinear`, `blit_image_subpixel` in [`core/canvas.blood`](core/canvas.blood)), and shared `TimingGrid` ([`core/cues.blood`](core/cues.blood)).
  - Smoothness analyzer ([`scripts/check_smooth.sh`](scripts/check_smooth.sh), [`scripts/test_check_smooth.sh`](scripts/test_check_smooth.sh)) detecting frozen duplicate runs, pops/jumps, and strobe flicker; 60 fps showcase template ([`templates/smooth_showcase.json`](templates/smooth_showcase.json), [`scripts/test_smooth_template.sh`](scripts/test_smooth_template.sh)).
  - `--pick X,Y,FRAME` ([`core/pick.blood`](core/pick.blood), [`scripts/test_pick.sh`](scripts/test_pick.sh)): cumulative pixel-accurate hit-testing returning topmost layer index, kind, title, and hex color.
- **Transparent Alpha, Caching, Overrides & Batch (Phase 9)**:
  - `--transparent` / `--rgba` (or `"transparent": true`): end-to-end RGBA PNG sequence (`color_type=6`), WebM VP9 (`yuva420p`, `alpha_mode=1`), and MOV ProRes 4444 (`yuva444p10le`, `ap4h`) verified by [`scripts/test_alpha_exports.sh`](scripts/test_alpha_exports.sh).
  - `--frame-cache DIR` & `--full`: content-addressed per-frame `.rgb`/`.rgba` cache ([`core/frame_cache.blood`](core/frame_cache.blood)); 1-word edits re-render only affected frames while `--full` forces clean renders with identical `--hashes`.
  - `--resolution WxH|720p|1080p|4k`, `--fps N`, and traversal-safe `--json-rows FILE` / `--output-pattern PAT` (plus `scripts/render_parallel.sh --batch-json --out-pattern`, tested by [`scripts/test_phase9_parallel.sh`](scripts/test_phase9_parallel.sh)).
- **Verification, Benchmarks, Installer & Agent Tooling**:
  - Per-struct unknown/misplaced JSON key checking in `--check-json` ([`core/doctor.blood`](core/doctor.blood)) + [`tools/check_fields.py`](tools/check_fields.py), `--doctor`, and `--review-frames` ([`scripts/test_dx.sh`](scripts/test_dx.sh)).
  - Labeled contact-sheet snapshots ([`scripts/snapshot.sh`](scripts/snapshot.sh)), SSIM picture tests ([`scripts/test_pictures.sh`](scripts/test_pictures.sh), `tests/pictures/*.png` — 4/4 `SSIM=1.000000`), worker-count & cache determinism ([`scripts/test_determinism.sh`](scripts/test_determinism.sh)), stage cost profiler ([`scripts/bench_costs.sh`](scripts/bench_costs.sh)), and 5-run public benchmark ([`scripts/bench_public.sh`](scripts/bench_public.sh), [`docs/BENCHMARKS.md`](docs/BENCHMARKS.md)).
  - Agent skill with filmmaking Lessons Learned ([`skills/video/SKILL.md`](skills/video/SKILL.md)), POSIX Linux installer ([`install.sh`](install.sh), `.github/workflows/release.yml`, [`scripts/test_install.sh`](scripts/test_install.sh)).
  - Phase 11 Python helpers (**14/14** unit tests): [`tools/verify_layout.py`](tools/verify_layout.py) (incl. `--text`), [`tools/check_video.py`](tools/check_video.py) (incl. `--loop`), [`tools/render_set.py`](tools/render_set.py) (`--set PATH=VALUE`), and [`tools/catalog.py`](tools/catalog.py) (plus [`examples/catalog_gallery.json`](examples/catalog_gallery.json)).
- **Studio, API, Scene Writer, Captions & Film**: HTML5 Studio Player ([`tools/studio_player.py`](tools/studio_player.py)), HTTP job queue API ([`tools/render_api.py`](tools/render_api.py)), AI scene writer CLI ([`tools/scene_writer.py`](tools/scene_writer.py)), Whisper.cpp wrapper ([`scripts/transcribe.sh`](scripts/transcribe.sh)), `Harbor Morning` 1080p60 38s film ([`examples/harbor_morning.json`](examples/harbor_morning.json)), 17 CSS blend modes + `std.tasks` parallel row bands, 3D `mesh_3d`, Lottie subset, `video` layers, 10-band DFT `audio_meter`, `sketch_stroke`, Bayer dither, bloom, pixelate, 14 `grid_mode` overlays, bilingual Hindi/English SRT/WebVTT captions (`text_alt`), `-14 LUFS` mastering, universal `tracks`/`color_tracks`, `CompositionRegistry`, `--csv`, `--multi-aspect`, `--hashes`, and `--preview`.

See [`NOTICE.md`](NOTICE.md), [`styles/INDEX.md`](styles/INDEX.md), [`styles/LICENSES.md`](styles/LICENSES.md), [`STYLES_PLAN.md`](STYLES_PLAN.md), [`BUILD_PLAN.md`](BUILD_PLAN.md), [`docs/PHASE10_AUDIT.md`](docs/PHASE10_AUDIT.md), [`docs/BENCHMARKS.md`](docs/BENCHMARKS.md), [`docs/PLATFORM_SUPPORT.md`](docs/PLATFORM_SUPPORT.md), [`docs/COMPARISON.md`](docs/COMPARISON.md), [`docs/GUIDE.md`](docs/GUIDE.md), [`CUSTOMIZATION.md`](CUSTOMIZATION.md), [`skills/video/SKILL.md`](skills/video/SKILL.md), and [`CONTEXT.md`](CONTEXT.md).

## Directory Layout

```text
core/                   30 pure-Blood engine modules (incl. errors, pick, frame_cache, yuv, doctor, encoders, scene, main)
codecs/h264/             8 pure-Blood H.264 encoder & +faststart MP4 muxer files (engine.h264, Apache-2.0)
codecs/sound/            8 pure-Blood AAC-LC / MP3 codec files (engine.sound, Apache-2.0 + CC0 minimp3 + ISO)
codecs/mp4_probe.blood   Zero-ffprobe MP4 header probe (engine.mp4_probe, Apache-2.0)
styles_engine/           3 style-engine modules (styles.blood, style_strokes.blood, custom_defs.blood)
films/                   2 film modules (film_registry.blood, tilt_shift_film.blood)
styles/                100 pure-data MIT style packs (style.json, GUIDE.md, demo.json) + hashes.json
templates/             Ready scene templates (quote, product_promo, lower_third, bar_chart, smooth_showcase)
examples/              Showcase configs incl. harbor_morning.json, catalog_gallery.json & batch_demo.csv
tests/pictures/          4 compact lossless SSIM reference PNGs (blueprint, neon, bar_charts, harbor_morning)
tools/                 text_bridge.c, studio_player.py, render_api.py, scene_writer.py, check_fields.py,
                       verify_layout.py, check_video.py, render_set.py, catalog.py (+ 4 test_*.py, 14 tests)
scripts/               check_architecture.sh, check_layers.sh, check_smooth.sh, verify_styles.sh,
                       render_parallel.sh, snapshot.sh, bench_costs.sh, bench_public.sh,
                       transcribe.sh, test_*.sh (18 suites)
skills/video/SKILL.md  Original BloodFrame agent skill guide (with Lessons Learned)
docs/                  BENCHMARKS.md, COMPARISON.md, GUIDE.md, PHASE10_AUDIT.md, PLATFORM_SUPPORT.md
.github/workflows/     ci.yml & release.yml (ubuntu-24.04, pinned checkout SHA & Blood 0.0.25 SHA-256)
install.sh             POSIX Linux x86_64/aarch64 installer with SHA-256 verification
package.blood          Zero-FFI Blood package manifest
engine_tests.blood     35 engine tests (+ 18 in codecs/h264/ + 10 in codecs/sound/ = 63 total)
NOTICE.md              Apache-2.0, CC0 1.0 minimp3 & ISO table notices; MIT / zero CC BY-NC / zero GPL/LGPL
render.sh              Primary ffmpeg encode/mux wrapper (incl. --transparent WebM/ProRes 4444/PNG)
```

## Features & Typography

- **All fonts, all scripts, zero blocky pixels ([`tools/text_bridge.c`](tools/text_bridge.c), [`core/text_manifest.blood`](core/text_manifest.blood)):** standalone Pango + HarfBuzz + Cairo + Fontconfig boundary supporting installed system fonts and custom `.ttf`/`.otf`/`.ttc` files in `fonts/` (including nested `group`/`series` layers), native Devanagari/Arabic/CJK shaping, color Emoji, weights `100–900`, gradients, strokes, shadows, and reveal animations (falls back cleanly to the built-in 5×7 font if `tools/text_bridge` isn't available).
- **24 built-in presets ([`styles_engine/styles.blood`](styles_engine/styles.blood)) + 100 style packs (`styles/`):** organic primitives (`aurora_bg`, `wave_ribbon`, `particles`, `glass_card`, `badge`, `rotated_card`, `ring_chart`, `line_chart`, `bar_chart`), vignette, grain, `-14.0 LUFS` / `-1.0 dBTP` audio mastering, BS.1770-4 QA, camera rig, and Unicode-aware `--readcheck`.

## Requirements

- [Blood compiler](https://github.com/anomalyco/blood) `0.0.25+` (with Clang 16+)
- `python3` (for `tools/*.py`, `scripts/transcribe.sh`, `scripts/verify_styles.sh`, and test suites)
- `ffmpeg` (for final-master encoding/muxing in `render.sh`, `scripts/render_parallel.sh`, and `scripts/check_smooth.sh`; **not** required for `--pure-mp4`, `--probe-mp4`, or `--export-seq`)
- Optional: `libpango1.0-dev`, `libcairo2-dev`, `fonts-inter`, `fonts-noto-core`, `fonts-noto-color-emoji`, and external `whisper-cli` / `whisper-cpp` for live speech transcription

## Quick Start

```sh
# Validate, test (63/63 Blood + 14/14 Python), lint, architecture, layering audit & 100/100 style hashes
blood check
blood test
blood lint
python3 -m unittest discover -s tools -p 'test_*.py'
bash scripts/check_architecture.sh
bash scripts/check_layers.sh --strict
bash scripts/verify_styles.sh

# Build & render default 1280x720 showcase (or Harbor Morning 1080p60 film)
blood build -o engine-bin
bash render.sh out/glass.mp4 video.json
bash render.sh out/harbor_morning.mp4 examples/harbor_morning.json

# Smooth 60 fps showcase, --quality preset, rational FPS proof & smoothness analyzer
./engine-bin --config templates/smooth_showcase.json --quality high --info
bash scripts/render_parallel.sh --config templates/smooth_showcase.json --out out/smooth.mp4 --workers 4 --muted
bash scripts/check_smooth.sh --video out/smooth.mp4 --json
bash scripts/test_rational_fps.sh

# Pixel-accurate layer hit-testing (--pick X,Y,FRAME)
./engine-bin --config templates/quote.json --pick 640,360,30

# Transparent RGBA exports (WebM VP9 yuva420p, ProRes 4444 MOV, or RGBA PNG sequence)
bash render.sh out/alpha.webm templates/quote.json --codec vp9 --transparent --scale 0.5
bash render.sh out/alpha.mov templates/quote.json --codec prores --transparent --scale 0.5
./engine-bin --config templates/quote.json --transparent --scale 0.5 --export-seq out/alpha_png --seq-fmt png

# Per-frame cache, --full bypass, --resolution / --fps overrides & JSON batch
./engine-bin --config templates/quote.json --frame-cache out/fcache --resolution 1080p --fps 60 --info
./engine-bin --config templates/quote.json --frame-cache out/fcache --full --hashes out/hashes.json
./engine-bin --json-rows rows.json --output-pattern 'out/{name}.mp4'
bash scripts/render_parallel.sh --config templates/quote.json --batch-json rows.json --out-pattern 'out/{name}.mp4'

# Pure-Blood zero-FFmpeg draft H.264 + 48 kHz stereo AAC-LC +faststart MP4 & MP4 probe
./engine-bin --config examples/build_plan_showcase.json --scale 0.25 --range 0:30:1 --pure-mp4 out/draft.mp4 --pure-qp 24
./engine-bin --probe-mp4 out/draft.mp4

# Agent DX JSON modes, contact-sheet snapshot, layout/video checks & catalog
./engine-bin --doctor
./engine-bin --config templates/quote.json --check-json
./engine-bin --config examples/harbor_morning.json --review-frames
bash scripts/snapshot.sh --config examples/build_plan_showcase.json --out out/snapshot.png --scale 0.5 --cols 3 --json
python3 tools/verify_layout.py --text examples/harbor_morning.json
python3 tools/check_video.py --loop out/draft.mp4
python3 tools/render_set.py templates/quote.json out/alt.mp4 --set style=neon
python3 tools/catalog.py

# Parallel chunked renderer, stage cost profiler & 5-run public benchmark
bash scripts/render_parallel.sh --config templates/quote.json --out out/parallel.mp4 --workers 4 --cache-dir out/cache
bash scripts/bench_costs.sh --config examples/build_plan_showcase.json --frames 15 --scale 0.5 --json
bash scripts/bench_public.sh --config examples/build_plan_showcase.json --frames 30 --scale 0.5 --runs 5

# Studio Player, HTTP job queue API, AI scene writer & Whisper.cpp wrapper
python3 tools/studio_player.py --config templates/quote.json --video out/parallel.mp4 --out out/studio.html
python3 tools/render_api.py --host 127.0.0.1 --port 8787 --workers 2 --work-dir out/api_jobs
python3 tools/scene_writer.py --prompt "Blueprint architecture overview" --aspect 16:9 --out out/written.json
bash scripts/transcribe.sh --from-whisper-json sample.json --format srt --out out/subs.srt

# Offline/release installer (Linux x86_64/aarch64 with SHA-256 verification)
sh install.sh --help
```

Run the standalone verification suites (18 scripts):

```sh
bash scripts/test_rational_fps.sh
bash scripts/test_pick.sh
bash scripts/test_check_smooth.sh
bash scripts/test_smooth_template.sh
bash scripts/test_alpha_exports.sh
bash scripts/test_pictures.sh
bash scripts/test_snapshot.sh
bash scripts/test_install.sh
bash scripts/test_phase9_parallel.sh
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
./engine-bin --pick 640,360,30
./engine-bin --probe-mp4 out/draft.mp4
./engine-bin --doctor
./engine-bin --config video.json --check-json
./engine-bin --config video.json --review-frames
./engine-bin --config video.json --info
./engine-bin --config video.json --schema
./engine-bin --config examples/custom_studio.json --list-styles
./engine-bin --config examples/custom_studio.json --list-fonts
./engine-bin --config examples/custom_studio.json --list-anims
./engine-bin --config video.json --transparent --rgba --frame 0 > frame.rgba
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
