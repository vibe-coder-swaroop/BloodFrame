# Build plan (`v0.17.0` progress)

Goal: close the gaps in [the Remotion comparison](docs/COMPARISON.md), then add features of our own.

## Rules

1. A frame depends only on frame number and input data.
2. Reuse Blood's `pkg/` libraries before writing our own (`motion`, `timeline`, `color`, `image`, `svg`, `audio`, `audio.sfx`).
3. FFmpeg handles final-master video encoding/decoding behind `render.sh` and `scripts/render_parallel.sh`; pure-Blood image sequences, draft H.264 + AAC-LC `+faststart` MP4s, and MP4 header probing live in `core/encoders.blood` and `codecs/`.
4. Every phase ends with tests and a rendered demo.
5. Architecture boundaries are enforced by [`scripts/check_architecture.sh`](scripts/check_architecture.sh): `core/` (27 files, zero film symbols), `styles_engine/` (3 files), `films/` (2 files), `codecs/h264/` (8 files, `namespace engine.h264`), `codecs/sound/` (8 files, `namespace engine.sound`), `codecs/mp4_probe.blood` (1 file, `namespace engine.mp4_probe`), root (`package.blood`, `engine_tests.blood`), `styles/` (100 pure-data packs), zero nested `codecs/*/package.blood`, zero `Pipe`/C FFI inside the Blood package (51 total `.blood` files).

## Phase 0: foundation
- [x] Split code into focused modules and enforced directories (`core/`: 27 files incl. `yuv`, `doctor`, `encoders`, `schema`, `scene`, `canvas`, `tracks`, `layer_fx`, `remotion_sdk`, `interpolation`, `post_fx`, `mesh3d`, `lottie`, `batch`, `captions`, `audio_mix`, `cues`, `readcheck`, `props`, `main`; `styles_engine/`: `styles`, `style_strokes`, `custom_defs`; `films/`: `tilt_shift_film`, `film_registry`; `codecs/h264/`: 8 files; `codecs/sound/`: 8 files; `codecs/mp4_probe.blood`; checked by `scripts/check_architecture.sh`)
- [x] Composition struct with width, height, fps, duration, layers (incl. vertical 1080×1920)
- [x] Input validation rejecting invalid sizes, durations, playback rates, and missing paths cleanly
- [x] Typed JSON scene list decoded via `std.json`
- [x] CLI `render`, `still`, `list` subcommands + full flag suite + Agent DX JSON modes (`--doctor`, `--check-json`, `--review-frames`, `--probe-mp4`, tested by `scripts/test_dx.sh` and `scripts/test_pure_mp4_audio.sh`)

## Phase 1: animation and timeline
- [x] Closed-form `pkg/motion` springs + custom numeric harmonic `spring_custom`
- [x] Easing and multi-point `interpolate_range` (`clamp` | `extend` | `identity` + `posterize`) + JSON `PropertyTrack`
- [x] Linear-light `interpolate_colors` + JSON `ColorTrack`
- [x] `Sequence`, `Series`, `Loop`, `Freeze`, `trim_before`, `playback_rate`, `reverse`
- [x] Rational `pkg/timeline` frame rates

## Phase 2: graphics
- [x] RGBA alpha blending & full Photoshop/CSS blend modes (`normal`, `multiply`, `screen`, `overlay`, `add`/`linear_dodge`, `darken`, `lighten`, `hard_light`, `soft_light`, `color_dodge`, `color_burn`, `difference`, `exclusion`, `hue`, `saturation`, `color`, `luminosity`) + `std.tasks` parallel row bands (`core/layer_fx.blood`)
- [x] Signed distance fields for smooth circles, rounded boxes, arcs, rotated rects, waves
- [x] Parametric SVG shapes (`pkg/svg`) + inline `svg_path`
- [x] 2D transforms (`anchor`, `scale_x`/`scale_y`, rotation, flip, parallax camera + shake)
- [x] `pkg/image` decoding & resize (PNG, JPEG, WebP, GIF, BMP)
- [x] Transitions (`iris`, `dissolve`, `flash`, `line_wipe`, `curtain`, `clock_wipe`, `slide_wipe`, `dip_to_color`, `light_leak`)
- [x] Post-FX & layer filters (blur, shadow, glow, halftone, scanlines, chromatic, `.cube` LUT, letterbox, duotone, grade, Bayer dither, bloom, pixelate, 2-pass optical tilt-shift)
- [x] Hann shutter motion blur
- [x] Deterministic seeded random & 2D value noise
- [x] Pure-Blood BT.709 limited-range RGB24 → I420 planar converter + `std.tasks` parallel bands (`core/yuv.blood`)

## Phase 3: text
- [x] All system + custom `.ttf`/`.otf`/`.ttc` fonts (`tools/text_bridge.c`) + pure-Blood procedural vector fonts
- [x] Wrapping, alignment, letter spacing, line height, strokes, gradients, shadows
- [x] Hindi/Devanagari, Arabic, CJK shaping via Pango/HarfBuzz/Cairo (isolated from zero-FFI Blood core)
- [x] Color Emoji rendering
- [x] Per-word staggered text animation (`stagger_mode: "word"`, `stagger_ms`)

## Phase 4: media and captions
- [x] `pkg/audio` & `audio.sfx` mastering (`-14 LUFS`), trim, speed, loop, fades, J/L-cut `lead_ms`, ducking, silence windows; FFmpeg for MP3/AAC masters
- [x] Video clip layers (`kind: "video"`, pre-decoded via `render.sh` FFmpeg bridge)
- [x] GIF export (`--codec gif`) and decode (`pkg/image`)
- [x] SRT and WebVTT (`.vtt`) parser/writer + karaoke active-word highlight
- [x] DFT spectral band visualizer (`audio_meter` with `spectrum: true`)
- [x] Whisper.cpp transcription wrapper (`scripts/transcribe.sh`, tested by `scripts/test_transcribe.sh`; optional external `whisper-cli`/`whisper-cpp`/`main`, offline `--from-whisper-json` / `--mock-json` conversion to SRT, VTT, and caption JSON)

## Phase 5: speed and preview
- [x] Reproducibility frame-hash report (`--hashes`) + worker-count & cold/warm cache determinism suite (`scripts/test_determinism.sh`) + stage cost profiler (`scripts/bench_costs.sh`)
- [x] Self-contained HTML5 frame-scrubber preview (`render.sh --preview`)
- [x] Parallel chunked rendering & SHA-256 disk frame cache (`scripts/render_parallel.sh`, tested by `scripts/test_parallel_studio.sh`) + in-process `std.tasks` `par_for_chunks_mut` row bands in `core/yuv.blood` and `core/layer_fx.blood` — see [`docs/PLATFORM_SUPPORT.md`](docs/PLATFORM_SUPPORT.md) for Blood `0.0.25` notes
- [x] Interactive HTML5 Studio & Timeline Player (`tools/studio_player.py`, tested by `scripts/test_parallel_studio.sh`) — note: native desktop `pkg/ui` (requires C FFI) and a `Stdio`-only `wasm32` / WASI player entry remain future items in [`docs/PLATFORM_SUPPORT.md`](docs/PLATFORM_SUPPORT.md)
- [x] Linux CI workflow with pinned `actions/checkout` SHA & Blood `0.0.25` SHA-256 (`.github/workflows/ci.yml`, Apache-2.0 / CC0 / ISO notices in [`NOTICE.md`](NOTICE.md))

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
- [x] Pure-Blood zero-FFmpeg H.264 Constrained Baseline draft encoder & `+faststart` MP4 muxer (`codecs/h264/`, Apache-2.0 port from `bikinmotion/bloodmotion`, `--pure-mp4 OUT.mp4` / `--pure-qp 12..51`; tested by `scripts/test_pure_mp4.sh` with `ffmpeg`/`ffprobe` blocked; keep `render.sh` / `scripts/render_parallel.sh` with `libx264` for final masters since `engine.h264` omits deblocking, CABAC, and B-frames)
- [x] Pure-Blood 48 kHz stereo AAC-LC encoder @ 192 kbps + `-1.0 dBTP` true-peak limiter (`codecs/sound/aac.blood`, `codecs/sound/deliver.blood`, auto-muxed by `--pure-mp4` when unmuted and video-only with `--muted`; tested by `scripts/test_pure_mp4_audio.sh` with `ffmpeg`/`ffprobe` blocked)
- [x] Pure-Blood MP3 decoder (`codecs/sound/mp3.blood`, CC0 1.0 `minimp3`-derived, ISO/IEC 11172-3/14496-3 tables in `codecs/sound/tables.blood`)
- [x] Pure-Blood zero-`ffprobe` MP4 header probe (`codecs/mp4_probe.blood`, `--probe-mp4 PATH`, tested by `scripts/test_pure_mp4_audio.sh` with `ffprobe` blocked)
- [ ] Multi-frame GIF and MJPEG AVI pure-Blood encoders (see [`docs/PLATFORM_SUPPORT.md`](docs/PLATFORM_SUPPORT.md) for `pkg/image` single-frame GIF limit and early `pkg/ffv1` / `pkg/flac` notes)

## Phase 9: features learned from bloodmotion

Source: https://github.com/bikinmotion/bloodmotion (Apache-2.0; keep notices in `NOTICE.md` for any port). Its speed and accuracy figures are its own claims, not tested here.

Already here: H.264 draft encoder, AAC-LC encoder, MP3 decoder, MP4 header probe (all ported), `--doctor`, `--check-json`, review frames, CSV batch, preview, chunk cache, unknown-key checker (`tools/check_fields.py`).

### 9a: speed and trust (do first)

| Feature | How to build | Done when |
|---|---|---|
| [ ] Redraw only changed frames | Hash each frame's evaluated draw list and asset contents; reuse pixels on a match | One changed word redraws only affected frames; output matches a full render |
| [ ] `--full` flag | Ignore all caches | Cached and full renders have equal frame hashes |
| [ ] Complete "not supported" report | Merge the unknown-key check into `--check-json`, checked per struct | Nothing ignored goes unreported |
| [ ] Picture tests | Stored reference frames compared with SSIM | CI fails on a visual change |
| [ ] Public benchmark | Fixed scene, fixed machine, 5 runs, report fastest and median | Script and results in repo |

### 9b: output and sound

| Feature | How to build |
|---|---|
| [ ] Transparent WebM, MOV, PNG sequence | Keep alpha to the encoder; current ProRes and VP9 paths need checking |
| [ ] `--resolution` and `--fps` overrides | Scale the composition and remap time |
| [ ] Batch from JSON rows, `{name}` in output path | Extend `core/batch.blood` |
| [x] Pure-Blood AAC writer, WAV and MP3 reader | Ported in `codecs/sound/` (AAC-LC @ 192 kbps + `deliver.blood` + `mp3.blood`; WAV via `pkg/audio`) |

### 9c: tools for users and agents

| Feature | How to build |
|---|---|
| [ ] Agent skill file | `skills/video/SKILL.md` with commands, JSON reports and exit codes |
| [ ] `snapshot` sheets | Stills from each scene and cut in one image |
| [ ] Installer and releases | Prebuilt binaries with checksums; Linux first |

### 9d: HTML input (decide before starting)

bloodmotion renders HTML, CSS, SVG, canvas, WebGL and GSAP with its own engine. Rebuilding that here is a very large project.

Proposal: do not rebuild it. Keep our JSON engine, and if a client needs HTML input, call `bloodmotion` as an optional external renderer.

## Phase 10: smoothest video

Goal: no judder, shimmer, jagged edges, colour banding or sudden jumps. Some items may partly exist (shutter motion blur, optional linear-light blending); audit before building.

### Order of work

| Step | Work | How | Pass when |
|---|---|---|---|
| [ ] 1. Measure | `scripts/check_smooth.sh` | Track test-object positions and frame-to-frame differences | Flags repeated frames, jumps and flicker in a known bad clip |
| [ ] 2. Frame rate | 60 fps preset, exact rational time | Compute time from frame number; never add up deltas | Same motion at 24, 30 and 60 fps |
| [ ] 3. Subpixel motion | Float positions to the rasterizer | No rounding of x, y or scale before drawing; bilinear or better image sampling | A 0.25 px per frame move changes every frame evenly |
| [ ] 4. Anti-aliasing | Coverage-based edges | All shapes, strokes, masks and rotated images | No stair-step crawl on a slowly rotating box |
| [ ] 5. Motion curves | Good defaults | Springs and ease-in-out; keep speed continuous between keyframes (cubic Hermite) | No speed jump at a keyframe |
| [ ] 6. Motion blur | `draft`, `standard`, `high` presets | 180 degree shutter; more samples for faster movement | Fast pans show no separate ghost copies |
| [ ] 7. Text | Smooth moving text | Subpixel placement; render larger then downscale when scaling | No shimmer on a slow zoom |
| [ ] 8. Colour | Linear-light compositing by default for new projects | Dither gradients before 8-bit output; tag BT.709 | No visible banding or dark fringes |
| [ ] 9. Transitions | Ease every fade, wipe and camera move | Overlap clips; blend premultiplied alpha | No flash or pop at cuts |
| [ ] 10. Sound timing | Cues from the same timeline | Sample-accurate offsets | Sound within one frame of its picture |
| [ ] 11. Encoding | Final master preset | libx264, constant frame rate, low CRF | Every frame present; gradients stay clean |

### Render speed (needed for 60 fps and blur)

1. Redraw only changed frames (Phase 9a).
2. Parallel chunks, measured on a multi-core machine.
3. Draft preset for editing, full quality for the final file.
4. GPU later, when Blood supports real hardware.

### Video creator experience

- [ ] Motion presets by name (`smooth`, `snappy`, `gentle`, `bounce`)
- [ ] Live preview that reloads when JSON changes
- [ ] Timeline editing in the HTML studio: drag clips, edit keyframes and curves
- [ ] Ready scene templates using the smooth defaults

### Before calling it done

- Fixed font files in the repo, so frame hashes match across machines.
- `verify_styles.sh` passes on a clean machine.
- One 60 second 1080p60 showcase, reviewed by eye at full speed.

"Best" is a goal to test, not a claim: compare the same scenes side by side with Remotion before saying so.

## Phase 11: architecture and features inspired by bloodshot

Source: https://github.com/anomalyco/bloodshot (MIT; keep the notice for any port). It targets Blood 0.0.23, so ported code needs adapting. Not built or benchmarked here.

### Architecture

| Step | What to do | Done when |
|---|---|---|
| [ ] Layers that only depend downwards | `core < scene < verify < host < cli` | A script rejects an upward import |
| [ ] Pure scene function | `frame(scene, time)` with integer nanoseconds; no files or clock inside | Any frame renders alone with the same pixels |
| [ ] Load assets before drawing | Only `host` reads files, fonts and media | Scene tests run with no disk access |
| [ ] Separate native code | All C bridges behind `host` services | Core builds without them |

### Features, in order

| Feature | How |
|---|---|
| [ ] Verify before render | Check layout data for clipped text, overlaps, off-screen items and sudden pops; exit non-zero |
| [ ] Flash, flicker and loop-seam checks | Compare frames and audio; extends Phase 10 step 1 |
| [ ] `--pick x,y,frame` | Report which layer produced a pixel |
| [ ] `--set name=value` | Change typed settings without editing JSON or rebuilding |
| [ ] `catalog` command | Search layer kinds, fields and effects (useful for AI agents) |
| [ ] One timing grid | Named spans, stagger and beats shared by picture and sound |
| [ ] Agent skill with lessons | Small example films: block, check, adjust, render |

Extend existing timing, readability and loudness checks instead of adding second copies.

### Not for now

3D path tracing, physics, fluids and character rigs. Each is a large project and depends on GPU support. Revisit after 2D is smooth and verified.

## Phase 3D: lit scenes and animation (in progress)
- [x] Multi-light shading: ambient, directional, point (range falloff), and spot (cone) lights; Lambert diffuse + Blinn-Phong specular per face (`core/scene3d.blood`)
- [x] Keyframed clips (position, Euler rotation, scale) with smoothstep easing, looping, and a named clip library (`clip_library`); JSON clip form (`Clip3Def` → `clip_from_def`)
- [x] Parented objects (scene graph) and an orbit camera
- [x] `lit_scene_3d` film layer with `studio_bounce` and `studio_orbit` presets; docs in `docs/3d-scenes.md`
- [ ] Verify under the Blood toolchain (compile and run the `v0.12 lit 3D scene` test, render stills)
- [ ] Wire JSON clips into `video.json` (like 2D custom animations)
- [x] Matrix (not Euler-add) hierarchy transforms
- [x] Per-vertex smooth normals (Gouraud) and a z-buffer rasterizer
- [ ] Shadow maps and environment light
- [x] OBJ import (`core/scene3d_mesh.blood`)
- [ ] glTF import and export
- [ ] Full status and plan: `3d engine report.md` §9.2
