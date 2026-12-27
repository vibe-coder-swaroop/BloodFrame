# Build Plan: blood-video-engine

A deterministic, code-to-video engine written in [Blood](https://github.com/anomalyco/blood) (`v0.0.25+`) — an alternative to Remotion designed around capability-enforced pure frame functions, native performance, zero browser dependency, and an eventual FFmpeg-free export pipeline.

> **Original code & licensing note:** All engine code in this repository is written from scratch. Ideas are drawn from Remotion's public programming model and [lemomo-ai/lemo-opuscar](https://github.com/lemomo-ai/lemo-opuscar)'s `TECHNIQUE.md` / `DIRECTOR.md` guides. No code or assets are copied from either project.

---

## 1. Core Architectural Principles

1. **The picture is a pure function of `(config, frame)`** *(Remotion + Lemo-Opuscar)*
   - `scene(config, frame)` and all clip functions declare **no capabilities** (`needs {}` / `caps: []`) and no errors (`fails {}`).
   - They cannot read the filesystem, system clock, network, or unseeded randomness.
   - Any frame `n` can be rendered independently, in any order, across worker threads or cached safely.
2. **One timeline drives everything** *(Lemo-Opuscar)*
   - Clips are placed on a single timeline via `Sequence { clip, from, duration }`, each counting its own local frame from `0`.
   - Future audio cues, beat grids, subtitles, and `readcheck` hold-duration verification read from this exact same timeline definition.
3. **Strict encoder boundary**
   - The Blood binary emits raw RGB24 frames to stdout (`render_frames`).
   - Today, `render.sh` is the **only** file that invokes `ffmpeg`. Swapping FFmpeg out for a native Blood exporter (GIF, MJPEG AVI, FFV1, or minimal H.264/MP4) requires zero changes to scene code.
4. **Streaming memory footprint**
   - Frames are rendered, faded, and flushed one at a time, so RAM usage stays constant regardless of video length, and piping directly to the encoder eliminates multi-GB intermediate `.rgb` files.
5. **Leverage Blood's pure standard packages**
   - `anomalyco/blood` (`v0.0.25`) ships pure-Blood, zero-FFI, `caps: []` packages directly relevant to this engine:
     - `pkg/motion` — closed-form springs, motion tokens, easing curves, `flow` paths
     - `pkg/timeline` — drift-free nanosecond timebases, rational frame rates, shutter sampling, `EditClock`, `TimeRamp`
     - `pkg/image` — PNG/JPEG/GIF/WebP/BMP/QOI/PPM encode & decode (incl. JPEG 4:2:0 baseline for MJPEG AVI!), Lanczos resize/resample, SIMD `image.diff` for golden-frame regression testing
     - `pkg/svg` — SVG 1.1 parser & analytic anti-aliased RGBA8 CPU rasterizer
     - `pkg/color` — Oklab, Rec.709, Display P3, ACES, `.cube` 3D LUTs, CSS/hex/OKLCH color parsing
     - `pkg/audio` — WAV encode/decode (PCM 8/16/24/32 & float), DSP synths, SFX, mixers, Foley-to-beat sync, BS.1770-4 LUFS verifier
     - `pkg/ffv1` — pure-Blood lossless FFV1 video codec
     - `pkg/shader` — WGSL fragment shaders runnable on CPU (and GPU later)
     - `pkg/ui` — native cross-platform desktop/web windows for future live preview

---

## 2. Current Status (`v0.3.0`)

Completed milestones from prototype through `v0.3.0`:

- [x] **Prototype v0.0.1:** Moving rectangle rendered in Blood 0.0.25, eased, piped to FFmpeg (`out.mp4`).
- [x] **Streaming & Timeline:** Frame-by-frame streaming (`O(1)` memory) and `Sequence` timeline supporting overlapping clips.
- [x] **Built-in Bitmap Font:** 5×7 uppercase ASCII + digits + basic punctuation (`glyph`, `text`, `text_color`).
- [x] **JSON Template Engine:** `@derive(std.Json)` config (`video.json`) for zero-recompile video variants, typewriter title, fade-in/fade-out, and `tween()`.
- [x] **Zero Temp File Streaming:** Blood writes raw RGB24 to stdout; `render.sh` pipes straight into FFmpeg.
- [x] **v0.2.0 — Spring & Data-Driven Scenes:** Closed-form springs, bounds-safe clipping, `LowerThird`, `BarChart`, UTF-8-safe `prefix_chars`.
- [x] **v0.3.0 — Phase 1 Complete (Declarative Layers, SDF Canvas, `pkg/motion` & `pkg/timeline`):**
  - Modularized into `font.blood`, `canvas.blood`, `schema.blood`, `scene.blood`, `readcheck.blood`, `main.blood`, and `engine_tests.blood` (100% pure zero-FFI).
  - Adopted `anomalyco/blood` packages `motion` (`0.1.0`) and `timeline` (`0.1.0`) locked in `package.lock`.
  - Configurable `width`, `height`, rational `fps_num`/`fps_den` (validated via `timeline.Timebase`), `shutter_samples` (`1..=16` Hann motion blur), `shutter_deg`, fades, and theme palette in `video.json`.
  - Full declarative `layers` array in JSON (`sliding_card`, `circle_pulse`, `lower_third`, `bar_chart`, `line_wipe`, `curtain`, `typewriter`, `text`, `rect`).
  - Software RGB24/RGBA straight alpha-blended canvas with linear gradients, SDF anti-aliased rounded rectangles, soft drop shadows, circles, ellipses, and anti-aliased capsule lines.
  - CLI modes: `--config`, `--info` (consumed dynamically by `render.sh`), `--frame N`, `--range A:B[:STEP]` for fast contact sheets, and `--readcheck` (Lemo-Opuscar `letters / 15 + 1.5s` hold-duration verification).

---

## 3. Phased Roadmap

### Phase 1 — Core Engine Polish (`v0.3.0`) ✅
- [x] Configurable `width`, `height`, `fps`, and background/theme palette in `video.json` (passed cleanly to `render.sh` via `--info`).
- [x] Full declarative scene list in JSON (array of typed layers so users can author arbitrary timelines without editing `.blood` files).
- [x] Richer primitives: rounded rectangles, circles/ellipses, anti-aliased lines, linear gradients, alpha blending (`Rgba`), and drop shadows.
- [x] Adopt `pkg/motion` and `pkg/timeline` for rational frame rates (23.976 / 24 / 29.97 / 30 / 60 fps), motion-blur sub-frame shutter taps, and designer spring tokens.
- [x] Single-frame CLI mode (`--frame N` / `--range a:b:step`) for fast contact-sheet inspection (from Lemo-Opuscar's review loop).
- [x] Readability check (`--readcheck`): verify every on-screen text stays visible long enough to read (inspired by Lemo-Opuscar: `letters / 15 + 1.5s` for English).

### Phase 2 — Assets, Color, Typography & Multilingual Text (`v0.4.0`) ✅
- [x] Integrate `pkg/image` for PNG/JPEG/WebP/GIF/BMP/QOI/PPM image layers, `cover`/`contain`/`stretch` fitting, Lanczos3 resizing, and `image.diff` deterministic regression testing.
- [x] Integrate `pkg/svg` for crisp analytic anti-aliased vector logos, icons, and illustrations (`assets/logo.svg`).
- [x] Integrate `pkg/color` for CSS hex/OKLCH/rgb/named color parsing, linear-light alpha compositing, and tetrahedral Adobe `.cube` 3D LUT grading (`assets/look.cube`).
- [x] Real TrueType/OpenType font rasterization & HarfBuzz shaping for **Hindi/Devanagari**, Arabic RTL, CJK, and color emoji via swappable `tools/text_bridge.c` (`Pango + HarfBuzz + Cairo + Fontconfig` + custom `fonts/*.ttf/.otf`, keeping the Blood core 100% zero-FFI until a pure-Blood shaper exists).
- [x] Camera rig (`camera.blood` `world -> screen` transform): pan, push, pull, zoom, keeping tracked effects like `iris` locked to world coordinates.
- [x] Transitions grammar: `curtain`, `line_wipe`, `iris` (open/close), `dissolve`, and `flash`.

### Phase 3 — Audio, Captions & Beat Sync (`v0.5.0`) ✅
- [x] Unified cue/event export (`cues.blood`, `--events` JSON array aligned at 0 ms with every visual transition, hit, bar pop, SVG dock, and typewriter keypress).
- [x] Integrate `pkg/audio` and `pkg/audio.sfx` (`audio_mix.blood`) to decode/trim/gain-adjust/mix WAV tracks, synthesize procedural studio bed + foley SFX, master to `-14.0 LUFS` / `-1.0 dBTP`, and export 48 kHz 16-bit PCM WAV (`--audio OUT.wav`).
- [x] Subtitle engine (`captions.blood`): `.srt` import/export (`--srt OUT.srt`), styled burned-in caption pills (now using HarfBuzz/Pango sprites for Hindi/emoji in `v0.6.0`), and subtitle hold-time checks in `--readcheck`.
- [x] Audio-reactive animation: deterministic per-frame RMS `AudioEnvelope` computed once from the mastered buffer so `audio_meter` bars and `reactive: true` `circle_pulse` layers remain capability-free.
- [x] Automated loudness QA (`--audio-qa` via `audio.analyze_qa`, verified against `ffmpeg -af ebur128` at `-14.0 LUFS` / `0` clipped / `0` clicks) and `blackdetect`.

### Phase 3.5 — Anti-Boxy Studio Styles & Multi-Font Engine (`v0.6.0`) ✅
- [x] Standalone `tools/text_bridge.c` boundary (grayscale AA, gradients, strokes, soft Gaussian shadows/glows, all system + `fonts/` fonts, Hindi/Devanagari/Arabic/CJK/Color Emoji) wired through `text_manifest.blood` & `render.sh`.
- [x] 8 built-in style presets (`styles.blood`: `keynote`, `glass`, `editorial`, `neon`, `sunset`, `minimal`, `bauhaus`, `festive`).
- [x] Organic primitives & FX (`aurora_bg`, `wave_ribbon`, `particles`, `glass_card`, `badge`, `rotated_card`, `ring_chart`, `line_chart`, `stroke_rounded_rect`, `stroke_arc`, `fill_glow_orb`, `apply_vignette`, `apply_grain`).
- [x] Dynamic sprite-metric layout preventing overlap on multi-line headlines and radial ring charts.
- [x] Showcase presets: `video.json` (`1280x720` `glass`), `examples/editorial.json`, and `examples/neon_hindi.json`.

### Phase 4 — Speed: Parallelism & Incremental Caching (`v0.6.0`)
- [ ] Because `scene(config, frame)` declares no services, fan out frame chunks across CPU cores using Blood's structured concurrency (`PoolTasks`) and reorder packets for streaming output.
- [ ] Content-addressed scene/frame cache: hash `(clip, config_slice, local_frame)` so editing one clip only re-renders affected frames.
- [ ] CPU shader/post-processing pass using `pkg/shader` (film grain, vignette, chromatic aberration, CRT, bloom). Note from Lemo-Opuscar: keep optional grain at encode time to preserve compression efficiency.
- [ ] Performance profiling & zero-alloc hot loops using `blood profile`, `blood bench`, and `@budget`.

### Phase 5 — FFmpeg-Free Native Exporter (`v0.7.0`–`v1.0.0`)
Define an `Exporter` interface behind `render_frames` so FFmpeg becomes optional:

| Stage | Format | Implementation Strategy | Trade-off |
| --- | --- | --- | --- |
| 1 | **GIF** | `pkg/image.gif_encode` + color quantizer / median-cut palette | Easy, universal preview, 256 colors, no audio |
| 2 | **AVI (MJPEG + PCM)** | RIFF/AVI writer in Blood + `pkg/image.jpeg_encode_420` + 16-bit PCM WAV from `pkg/audio` | Real video with sound, zero external tools; ~1–2 GB container limit |
| 3 | **FFV1 (Lossless)** | `pkg/ffv1` wrapped in Matroska/AVI | Pure-Blood lossless archival master |
| 4 | **MP4 (Stage 1: I_PCM)** | Pure-Blood ISO BMFF (`ftyp`/`moov`/`mdat`) muxer + H.264 Annex-B / AVCC `I_PCM` raw macroblocks | Valid silent MP4 without FFmpeg, huge files |
| 5 | **MP4 (Stage 2–3)** | Intra prediction + integer DCT + quantization + CAVLC, then P_Skip blocks for static motion-graphics backgrounds | Practical file sizes for motion graphics |
| 6 | **MP4 (Stage 4 + Audio)** | Motion search (optional) + AAC encoder (or OS hardware encoder fallback) | Full FFmpeg replacement |

> **Patent reminder:** H.264 and AAC can involve patent licensing depending on distribution and commercial use. Evaluate licensing (or consider royalty-free codecs like AV1/VP9/FFV1) before shipping a commercial product.

### Phase 6 — Live Preview, Templates & Bulk SaaS (`v1.1+`)
- [ ] Native desktop live-preview window using `pkg/ui` with timeline scrubber and hot-reload on `video.json` / `.blood` changes.
- [ ] CLI batch renderer: CSV/JSONL rows -> hundreds of personalized videos from one template.
- [ ] Automated contact-sheet QA tool + golden-frame regression suite using `pkg/image.diff`.
- [ ] Optional HTTP rendering service using `pkg/http` for cloud/API bulk generation.
- [ ] WebAssembly target preview (`--target wasm32`) reusing the exact same pure `scene()` code.

---

## 4. Testing & Quality Bar

Every change must pass:
```sh
blood check
blood test
blood lint
bash render.sh out/test.mp4
```

Visual review loop (adapted from Lemo-Opuscar):
1. Extract key frames at scene transitions (e.g., intro + lower third, bar chart rise/settled, curtain wipe) via `ffmpeg -ss ... -frames:v 1` (or `--frame` mode in Phase 1).
2. Inspect contact sheets to verify legibility, contrast, alignment, clipping, and spring timing.
3. Verify video metadata with `ffprobe` (resolution, pixel format `yuv420p`, fps, frame count, duration).
4. Once `pkg/image.diff` is wired in, maintain golden PNG frames for regression tests with `DiffOptions.within(1)`.
