# Build plan (`v0.9.0` progress)

Goal: close the gaps in [the Remotion comparison](docs/COMPARISON.md), then add features of our own.

## Rules

1. A frame depends only on frame number and input data.
2. Reuse Blood's `pkg/` libraries before writing our own (`motion`, `timeline`, `color`, `image`, `svg`, `audio`, `audio.sfx`).
3. FFmpeg handles encoding and decoding for now, behind one exporter interface (`render.sh`).
4. Every phase ends with tests and a rendered demo.

## Phase 0: foundation
- [x] Split code into focused modules (`schema`, `scene`, `canvas`, `styles`, `tracks`, `layer_fx`, `remotion_sdk`, `interpolation`, `post_fx`, `mesh3d`, `lottie`, `batch`, `captions`, `audio_mix`, `cues`, `readcheck`, `props`, `main`)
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
- [x] Post-FX & layer filters (blur, shadow, glow, halftone, scanlines, chromatic, `.cube` LUT, letterbox, duotone, grade)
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
- [ ] Whisper.cpp transcription wrapper (optional external CLI integration)

## Phase 5: speed and preview
- [x] Reproducibility frame-hash report (`--hashes`)
- [x] Self-contained HTML5 frame-scrubber preview (`render.sh --preview`)
- [ ] Parallel batch rendering via `std.tasks` `par_map` & disk frame cache
- [ ] Native desktop Studio (`pkg/ui`) & WebAssembly Player

## Phase 6: advanced
- [x] Pure-Blood software 3D triangle renderer (`mesh3d.blood`: `cube`, `pyramid`, `octahedron`, Lambertian shading, wireframe)
- [x] Documented Lottie JSON subset renderer (`lottie.blood`)
- [ ] GPU acceleration (`pkg/gpu` / `pkg/shader`)
- [ ] Cloud rendering & HTTP job queue API

## Phase 7: our own features
- [x] Batch CSV render (`--csv data.csv` -> one video per row)
- [x] Ready templates (`templates/quote.json`, `product_promo.json`, `lower_third.json`, `bar_chart.json`)
- [x] Bilingual Hindi-English stacked captions (`text_alt`)
- [x] Multi-aspect export (`--multi-aspect` -> 16:9, 9:16, 1:1)
- [x] Reproducibility hash report (`--hashes` FNV-1a JSON)
- [ ] AI scene writer CLI (prompt -> validated scene JSON)

## Phase 8: replace FFmpeg (future)
- [ ] PNG sequence (supported via FFmpeg today), GIF, MJPEG AVI, MP4 muxer, H.264/AAC encoders
