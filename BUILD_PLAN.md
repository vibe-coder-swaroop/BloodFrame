# Build plan (`v0.14.0` progress)

Goal: close the gaps in [the Remotion comparison](docs/COMPARISON.md), then add features of our own.

## Rules

1. A frame depends only on frame number and input data.
2. Reuse Blood's `pkg/` libraries before writing our own (`motion`, `timeline`, `color`, `image`, `svg`, `audio`, `audio.sfx`).
3. FFmpeg handles video encoding/decoding behind `render.sh` and `scripts/render_parallel.sh`; pure-Blood image-sequence export lives in `core/encoders.blood`.
4. Every phase ends with tests and a rendered demo.
5. Architecture boundaries are enforced by [`scripts/check_architecture.sh`](scripts/check_architecture.sh): `core/` (25 files, zero film symbols), `styles_engine/` (3 files), `films/` (2 files), `styles/` (100 pure-data packs), `namespace engine`, and zero C FFI inside the Blood package.

## Phase 0: foundation
- [x] Split code into focused modules and enforced directories (`core/`: 25 files incl. `encoders`, `schema`, `scene`, `canvas`, `tracks`, `layer_fx`, `remotion_sdk`, `interpolation`, `post_fx`, `mesh3d`, `lottie`, `batch`, `captions`, `audio_mix`, `cues`, `readcheck`, `props`, `main`; `styles_engine/`: `styles`, `style_strokes`, `custom_defs`; `films/`: `tilt_shift_film`, `film_registry`; checked by `scripts/check_architecture.sh`)
- [x] Composition struct with width, height, fps, duration, layers (incl. vertical 1080×1920)
- [x] Input validation rejecting invalid sizes, durations, playback rates, and missing paths cleanly
- [x] Typed JSON scene list decoded via `std.json`
- [x] CLI `render`, `still`, `list` subcommands + full flag suite

## Phase 1: animation and timeline
- [x] Closed-form `pkg/motion` springs + custom numeric harmonic `spring_custom`
- [x] Easing and multi-point `interpolate_range` (`clamp` | `extend` | `identity` + `posterize`) + JSON `PropertyTrack`
- [x] Linear-light `interpolate_colors` + JSON `ColorTrack`
- [x] `Sequence`, `Series`, `Loop`, `Freeze`, `trim_before`, `playback_rate`, `reverse`
- [x] Rational `pkg/timeline` frame rates

## Phase 2: graphics
- [x] RGBA alpha blending & Photoshop/CSS blend modes (`normal`, `multiply`, `screen`, `overlay`, `add`, `darken`, `lighten`)
- [x] Signed distance fields for smooth circles, rounded boxes, arcs, rotated rects, waves
- [x] Parametric SVG shapes (`pkg/svg`) + inline `svg_path`
- [x] 2D transforms (`anchor`, `scale_x`/`scale_y`, rotation, flip, parallax camera + shake)
- [x] `pkg/image` decoding & resize (PNG, JPEG, WebP, GIF, BMP)
- [x] Transitions (`iris`, `dissolve`, `flash`, `line_wipe`, `curtain`, `clock_wipe`, `slide_wipe`, `dip_to_color`, `light_leak`)
- [x] Post-FX & layer filters (blur, shadow, glow, halftone, scanlines, chromatic, `.cube` LUT, letterbox, duotone, grade, Bayer dither, bloom, pixelate, 2-pass optical tilt-shift)
- [x] Hann shutter motion blur
- [x] Deterministic seeded random & 2D value noise

## Phase 3: text
- [x] All system + custom `.ttf`/`.otf`/`.ttc` fonts (`tools/text_bridge.c`) + pure-Blood procedural vector fonts
- [x] Wrapping, alignment, letter spacing, line height, strokes, gradients, shadows
- [x] Hindi/Devanagari, Arabic, CJK shaping via Pango/HarfBuzz/Cairo (isolated from zero-FFI Blood core)
- [x] Color Emoji rendering
- [x] Per-word staggered text animation (`stagger_mode: "word"`, `stagger_ms`)

## Phase 4: media and captions
- [x] `pkg/audio` & `audio.sfx` mastering (`-14 LUFS`), trim, speed, loop, fades, J/L-cut `lead_ms`, ducking, silence windows; FFmpeg for MP3/AAC
- [x] Video clip layers (`kind: "video"`, pre-decoded via `render.sh` FFmpeg bridge)
- [x] GIF export (`--codec gif`) and decode (`pkg/image`)
- [x] SRT and WebVTT (`.vtt`) parser/writer + karaoke active-word highlight
- [x] DFT spectral band visualizer (`audio_meter` with `spectrum: true`)
- [x] Whisper.cpp transcription wrapper (`scripts/transcribe.sh`, tested by `scripts/test_transcribe.sh`; optional external `whisper-cli`/`whisper-cpp`/`main`, offline `--from-whisper-json` / `--mock-json` conversion to SRT, VTT, and caption JSON)

## Phase 5: speed and preview
- [x] Reproducibility frame-hash report (`--hashes`)
- [x] Self-contained HTML5 frame-scrubber preview (`render.sh --preview`)
- [x] Parallel chunked rendering & SHA-256 disk frame cache (`scripts/render_parallel.sh`, tested by `scripts/test_parallel_studio.sh`) — note: native in-process `std.tasks` `par_map` batching is documented as a future Blood `0.0.25` option in [`docs/PLATFORM_SUPPORT.md`](docs/PLATFORM_SUPPORT.md)
- [x] Interactive HTML5 Studio & Timeline Player (`tools/studio_player.py`, tested by `scripts/test_parallel_studio.sh`) — note: native desktop `pkg/ui` (requires C FFI) and a `Stdio`-only `wasm32` / WASI player entry remain future items in [`docs/PLATFORM_SUPPORT.md`](docs/PLATFORM_SUPPORT.md)

## Phase 6: advanced
- [x] Pure-Blood software 3D triangle renderer (`core/mesh3d.blood`: `cube`, `pyramid`, `octahedron`, Lambertian shading, wireframe)
- [x] Documented Lottie JSON subset renderer (`core/lottie.blood`)
- [ ] Hardware GPU acceleration — deferred because Blood `0.0.25` `pkg/gpu` ships `Gpu.Sim()` simulator-only and `pkg/shader` runs WGSL on CPU (see [`docs/PLATFORM_SUPPORT.md`](docs/PLATFORM_SUPPORT.md))
- [x] HTTP render job queue API & worker runner (`tools/render_api.py`, tested by `scripts/test_render_api.sh`; stdlib-only threaded queue with safe path containment and validation)

## Phase 7: our own features
- [x] Batch CSV render (`--csv data.csv` -> one video per row)
- [x] Ready templates (`templates/quote.json`, `templates/product_promo.json`, `templates/lower_third.json`, `templates/bar_chart.json`)
- [x] Bilingual Hindi-English stacked captions (`text_alt`)
- [x] Multi-aspect export (`--multi-aspect` -> 16:9, 9:16, 1:1)
- [x] Reproducibility hash report (`--hashes` FNV-1a JSON)
- [x] AI scene writer CLI (`tools/scene_writer.py`, tested by `scripts/test_scene_writer.sh`; deterministic `local` planner scanning `styles/*/style.json` + optional `OPENAI_API_KEY` provider, validated via `./engine-bin --info`)

## Phase 8: replace FFmpeg (in progress)
- [x] Pure-Blood zero-FFmpeg image sequence export (`core/encoders.blood`, `--export-seq DIR --seq-fmt png|bmp|ppm|qoi`, tested by `scripts/test_encoders.sh` with `ffmpeg` blocked)
- [ ] Multi-frame GIF, MJPEG AVI, MP4 muxer, and H.264/AAC pure-Blood encoders (see [`docs/PLATFORM_SUPPORT.md`](docs/PLATFORM_SUPPORT.md) for `pkg/image` single-frame GIF limit and early `pkg/ffv1` / `pkg/flac` notes)
