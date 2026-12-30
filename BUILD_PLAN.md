# Build plan (`v0.20.0` progress)

Goal: close the gaps in [the Remotion comparison](docs/COMPARISON.md), then add features of our own.

## Rules

1. A frame depends only on frame number and input data.
2. Reuse Blood's `pkg/` libraries before writing our own (`motion`, `timeline`, `color`, `image`, `svg`, `audio`, `audio.sfx`).
3. FFmpeg handles final-master video encoding/decoding behind `render.sh` and `scripts/render_parallel.sh`; pure-Blood image sequences, draft H.264 + AAC-LC `+faststart` MP4s, and MP4 header probing live in `core/encoders.blood` and `codecs/`.
4. Every phase ends with tests and a rendered demo.
5. Architecture boundaries are enforced by [`scripts/check_architecture.sh`](scripts/check_architecture.sh) and [`scripts/check_layers.sh`](scripts/check_layers.sh) (`--strict` exit `0`, `0` upward refs): `core/` (30 files incl. `errors.blood`, zero film symbols), `styles_engine/` (3 files), `films/` (2 files), `codecs/h264/` (8 files, `namespace engine.h264`), `codecs/sound/` (8 files, `namespace engine.sound`), `codecs/mp4_probe.blood` (1 file, `namespace engine.mp4_probe`), root (`package.blood`, `engine_tests.blood`), `styles/` (100 pure-data packs), zero nested `codecs/*/package.blood`, zero `Pipe`/C FFI inside the Blood package (54 total `.blood` files).

## Phase 0: foundation
- [x] Split code into focused modules and enforced directories (`core/`: 30 files incl. `errors`, `pick`, `frame_cache`, `yuv`, `doctor`, `encoders`, `schema`, `scene`, `canvas`, `tracks`, `layer_fx`, `remotion_sdk`, `interpolation`, `post_fx`, `mesh3d`, `lottie`, `batch`, `captions`, `audio_mix`, `cues`, `readcheck`, `props`, `main`; `styles_engine/`: `styles`, `style_strokes`, `custom_defs`; `films/`: `tilt_shift_film`, `film_registry`; `codecs/h264/`: 8 files; `codecs/sound/`: 8 files; `codecs/mp4_probe.blood`; checked by `scripts/check_architecture.sh` and `scripts/check_layers.sh --strict`)
- [x] Composition struct with width, height, fps, duration, layers (incl. vertical 1080×1920)
- [x] Input validation rejecting invalid sizes, durations, playback rates, and missing paths cleanly
- [x] Typed JSON scene list decoded via `std.json`
- [x] CLI `render`, `still`, `list` subcommands + full flag suite + Agent DX JSON modes (`--doctor`, `--check-json`, `--review-frames`, `--probe-mp4`, `--pick`, `--quality`, `--frame-cache`, `--full`, `--resolution`, `--fps`, `--json-rows`, `--transparent`, `--rgba`, tested by `scripts/test_dx.sh`, `scripts/test_pick.sh`, `scripts/test_pure_mp4_audio.sh`, and `scripts/test_alpha_exports.sh`)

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
- [x] All system + custom `.ttf`/`.otf`/`.ttc` fonts (`tools/text_bridge.c`) + pure-Blood procedural vector fonts (incl. real fonts inside `group`/`series` layers via `core/text_manifest.blood`)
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
- [x] Parallel chunked rendering & SHA-256 disk frame cache (`scripts/render_parallel.sh`, tested by `scripts/test_parallel_studio.sh` and `scripts/test_phase9_parallel.sh`) + in-process `std.tasks` `par_for_chunks_mut` row bands in `core/yuv.blood` and `core/layer_fx.blood` — see [`docs/PLATFORM_SUPPORT.md`](docs/PLATFORM_SUPPORT.md) for Blood `0.0.25` notes
- [x] Interactive HTML5 Studio & Timeline Player (`tools/studio_player.py`, tested by `scripts/test_parallel_studio.sh`) — note: native desktop `pkg/ui` (requires C FFI) and a `Stdio`-only `wasm32` / WASI player entry remain future items in [`docs/PLATFORM_SUPPORT.md`](docs/PLATFORM_SUPPORT.md)
- [x] Linux CI workflow with pinned `actions/checkout` SHA & Blood `0.0.25` SHA-256 (`.github/workflows/ci.yml`, Apache-2.0 / CC0 / ISO notices in [`NOTICE.md`](NOTICE.md))

## Phase 6: advanced
- [x] Pure-Blood software 3D triangle renderer (`core/mesh3d.blood`: `cube`, `pyramid`, `octahedron`, Lambertian shading, wireframe)
- [x] Documented Lottie JSON subset renderer (`core/lottie.blood`)
- [ ] Hardware GPU acceleration — deferred because Blood `0.0.25` `pkg/gpu` ships `Gpu.Sim()` simulator-only and `pkg/shader` runs WGSL on CPU (see [`docs/PLATFORM_SUPPORT.md`](docs/PLATFORM_SUPPORT.md))
- [x] HTTP render job queue API & worker runner (`tools/render_api.py`, tested by `scripts/test_render_api.sh`; stdlib-only threaded queue with safe path containment and validation)

## Phase 7: our own features
- [x] Batch CSV render (`--csv data.csv` -> one video per row)
- [x] Ready templates (`templates/quote.json`, `templates/product_promo.json`, `templates/lower_third.json`, `templates/bar_chart.json`, `templates/smooth_showcase.json`)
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

### 9a: speed and trust
| Feature | How it is built | Verification |
|---|---|---|
| [x] Redraw only changed frames | Content-addressed per-frame cache (`core/frame_cache.blood`, `--frame-cache DIR`, atomic `.rgb`/`.rgba` files) | 1-word edit re-renders only affected frames; `--hashes` matches `--full` |
| [x] `--full` flag | Bypasses `--frame-cache` and segment caches (`core/main.blood`, `scripts/render_parallel.sh`) | `scripts/test_phase9_parallel.sh` (`hits=0`, identical RGB24 SHA-256) |
| [x] Complete "not supported" report | Per-struct JSON unknown/misplaced key checker merged into `--check-json` (`core/doctor.blood`) + `tools/check_fields.py` | `engine_tests.blood` + live `--check-json` exit `1` on misplaced keys |
| [x] Picture tests | Lossless reference PNGs in `tests/pictures/*.png` compared via `ffmpeg -lavfi ssim` (`scripts/test_pictures.sh`) | 4/4 scenes `SSIM=1.000000` (threshold `0.985`) |
| [x] Public benchmark | Fixed scene, machine specs, 5 uncached runs reporting fastest and median (`scripts/bench_public.sh`, [`docs/BENCHMARKS.md`](docs/BENCHMARKS.md)) | Results recorded in `docs/BENCHMARKS.md` |

### 9b: output and sound
| Feature | Implementation |
|---|---|
| [x] Transparent WebM, MOV, PNG sequence | End-to-end RGBA (`--transparent` / `--rgba` / `Config.transparent`): `png_seq` RGBA (`color_type=6`), WebM VP9 (`yuva420p`, `alpha_mode=1`), MOV ProRes 4444 (`yuva444p10le`, `ap4h`); `apply_box_blur` alpha-preserving (`scripts/test_alpha_exports.sh`) |
| [x] `--resolution` and `--fps` overrides | `WxH|720p|1080p|4k` scaling via `scale_layer` and rational FPS remap preserving duration (`core/main.blood`, `scripts/render_parallel.sh`) |
| [x] Batch from JSON rows, `{name}` in output path | `parse_json_rows` + traversal-safe `expand_output_pattern` (`core/batch.blood`, `--json-rows` / `--output-pattern`, `scripts/render_parallel.sh --batch-json --out-pattern`, `scripts/test_phase9_parallel.sh`) |
| [x] Pure-Blood AAC writer, WAV and MP3 reader | Ported in `codecs/sound/` (AAC-LC @ 192 kbps + `deliver.blood` + `mp3.blood`; WAV via `pkg/audio`) |

### 9c: tools for users and agents
| Feature | Implementation |
|---|---|
| [x] Agent skill file | Original [`skills/video/SKILL.md`](skills/video/SKILL.md) (`name: bloodframe-video`) with verified commands, JSON shapes, exit codes, and workflow |
| [x] `snapshot` sheets | Labeled contact-sheet PNG from `--review-frames` (`scripts/snapshot.sh`, `scripts/test_snapshot.sh`, `--json` metadata, clean `drawtext` fallback) |
| [x] Installer and releases | POSIX [`install.sh`](install.sh) (Linux `x86_64`/`aarch64`, SHA-256 + hardlink/traversal checks, `--from-dir`), `.github/workflows/release.yml`, and `scripts/test_install.sh` (7/7 checks) |

### 9d: HTML input (decide before starting)

bloodmotion renders HTML, CSS, SVG, canvas, WebGL and GSAP with its own engine. Rebuilding that here is a very large project.

Proposal: do not rebuild it. Keep our JSON engine, and if a client needs HTML input, call `bloodmotion` as an optional external renderer.

## Phase 10: smoothest video (in progress)

Goal: no judder, shimmer, jagged edges, colour banding or sudden jumps. Some items may partly exist (shutter motion blur, optional linear-light blending); audit before building.

### Order of work

| Step | Work | How | Pass when |
|---|---|---|---|
| [x] 1. Measure | [`scripts/check_smooth.sh`](scripts/check_smooth.sh) + [`scripts/test_check_smooth.sh`](scripts/test_check_smooth.sh) | `ffmpeg` `split=2` raw `YAVG` + `tblend=difference` `YAVG` | Flags frozen `dup_runs`, pop `jumps`, and strobe `flicker_events` (exit `1`); smooth 60 fps clip passes (exit `0`) |
| [x] 2. Frame rate | 60 fps preset, exact rational time ([`scripts/test_rational_fps.sh`](scripts/test_rational_fps.sh)) | `24/1` (`48`f), `30/1` (`60`f), `60/1` (`120`f) computed from frame index | `12/12` pairs byte-exact (`MAE=0.000000`, `PSNR=inf`) with `grain=0`; caveat: default `keynote` frame-index-seeded grain drifts (`PSNR=36.82–36.91 dB`, identical rect bounds), tracked as #5 in [`docs/PHASE10_AUDIT.md`](docs/PHASE10_AUDIT.md) |
| [x] 3. Subpixel motion (API) | `sample_rgb_bilinear` + `blit_image_subpixel` (`core/canvas.blood`) | Edge-clamped bilinear RGB24 sampler + float-coordinate coverage blit; default `blit_rgba*` gaps audited in [`docs/PHASE10_AUDIT.md`](docs/PHASE10_AUDIT.md) (line numbers reflect pre-Wave-8 state) | Tested `0.25 px` smooth delta (`engine_tests.blood`) |
| [ ] 4. Anti-aliasing | Coverage-based edges | All shapes, strokes, masks and rotated images (see [`docs/PHASE10_AUDIT.md`](docs/PHASE10_AUDIT.md)) | No stair-step crawl on a slowly rotating box |
| [x] 5. Motion curves | `cubic_hermite` + `interpolate_hermite` (`core/interpolation.blood`) | Monotone-safe finite-difference tangents with continuous velocity across keyframes | Tested endpoints, clamping, and velocity continuity (`engine_tests.blood`) |
| [x] 6. Motion blur (`--quality`) | `--quality draft\|standard\|high` (`core/main.blood`: `draft` `1`/`26`, `standard` `3`/`180°`/`19`, `high` `5`/`180°`/`15`) | 180-degree shutter presets; dynamic velocity-scaled sampling still open (see [`docs/PHASE10_AUDIT.md`](docs/PHASE10_AUDIT.md)) | Tested in `scripts/test_pick.sh` |
| [ ] 7. Text | Smooth moving text | Subpixel placement; render larger then downscale when scaling (see [`docs/PHASE10_AUDIT.md`](docs/PHASE10_AUDIT.md)) | No shimmer on a slow zoom |
| [ ] 8. Colour | Linear-light compositing by default for new projects | Dither gradients before 8-bit output; tag BT.709 (see [`docs/PHASE10_AUDIT.md`](docs/PHASE10_AUDIT.md)) | No visible banding or dark fringes |
| [ ] 9. Transitions | Ease every fade, wipe and camera move | Overlap clips; blend premultiplied alpha | No flash or pop at cuts |
| [ ] 10. Sound timing | Cues from the same timeline | Sample-accurate offsets | Sound within one frame of its picture |
| [x] 11. Encoding (`--quality`) | `--quality draft\|standard\|high` CRF preset mapping (`26`/`19`/`15`) | Final master preset still uses `render.sh` / `render_parallel.sh` `libx264` | Verified via `scripts/test_pick.sh` |

Audit & Wave 9 prioritized fixes: [`docs/PHASE10_AUDIT.md`](docs/PHASE10_AUDIT.md) (note: cited line numbers reflect pre-Wave-8 start state before `core/` tier refactoring).

### Render speed (needed for 60 fps and blur)

1. Redraw only changed frames (Phase 9a — done via `--frame-cache`).
2. Parallel chunks, measured on a multi-core machine.
3. Draft preset for editing, full quality for the final file (`--quality draft|standard|high`).
4. GPU later, when Blood supports real hardware.

### Video creator experience

- [x] Motion presets by name (`smooth`, `snappy`, `gentle`, `bounce` in `core/animations.blood`: `is_motion_preset`, `motion_preset_spring`, `motion_preset_eval`)
- [ ] Live preview that reloads when JSON changes
- [ ] Timeline editing in the HTML studio: drag clips, edit keyframes and curves
- [x] Ready scene template using smooth defaults ([`templates/smooth_showcase.json`](templates/smooth_showcase.json), verified by [`scripts/test_smooth_template.sh`](scripts/test_smooth_template.sh): `60 fps`, `linear_blend: true`, `180°` shutter, `check_smooth` `pass=true`)

### Before calling it done

- [ ] Fixed font files in the repo, so frame hashes match across machines.
- `verify_styles.sh` passes on a clean machine.
- [ ] One 60 second 1080p60 showcase, reviewed by eye at full speed.

"Best" is a goal to test, not a claim: compare the same scenes side by side with Remotion before saying so.

## Phase 11: architecture and features inspired by bloodshot

Source: https://github.com/anomalyco/bloodshot (MIT; keep the notice for any port). It targets Blood 0.0.23, so ported code needs adapting. Not built or benchmarked here.

### Architecture

| Step | What to do | Done when |
|---|---|---|
| [x] Layers that only depend downwards | `primitives/codecs (T0: 28) < scene/styles/films (T1: 22) < verify (T2: 1) < cli/host (T3: 1)` (`52` mapped + root `package.blood` + `engine_tests.blood` = `54` `.blood` files; `core/errors.blood` holds `CliError`, `fill_glass_card` wrapper in `styles_engine/styles.blood`) | [`scripts/check_layers.sh`](scripts/check_layers.sh) `--strict` exits `0` (**`0` upward refs / `0` edges**, enforced in CI) |
| [ ] Pure scene function | `frame(scene, time)` with integer nanoseconds; no files or clock inside | Any frame renders alone with the same pixels |
| [ ] Load assets before drawing | Only `host` reads files, fonts and media | Scene tests run with no disk access |
| [ ] Separate native code | All C bridges behind `host` services | Core builds without them |

### Features, in order

| Feature | How |
|---|---|
| [x] Verify before render | `tools/verify_layout.py` (incl. `--text` real text width measurement, tested by `tools/test_verify_layout.py`) |
| [x] Flash, flicker and loop-seam checks | `tools/check_video.py` (incl. `--loop`, tested by `tools/test_check_video.py`) |
| [x] `--pick x,y,frame` | `core/pick.blood` (`pick_layer_at`, `format_pick_json`) wired into `core/main.blood` (tested by `scripts/test_pick.sh` hitting `-1`, `0`, `1` + hex colors) |
| [x] `--set name=value` | `tools/render_set.py` (`--set PATH=VALUE` without editing JSON, tested by `tools/test_render_set.py`) |
| [x] `catalog` command | `tools/catalog.py` (plus `examples/catalog_gallery.json` and `core/text_manifest.blood` real fonts inside `group`/`series`, tested by `tools/test_catalog.py`) |
| [x] One timing grid | Shared `TimingGrid` / `TimingSpan` API in `core/cues.blood` (`timing_grid_new`, `timing_add_span`, `timing_span_ns`, `timing_stagger_ns`, `timing_snap_beat_ns`, tested in `engine_tests.blood`) |
| [x] Agent skill with lessons | [`skills/video/SKILL.md`](skills/video/SKILL.md) updated with Wave 7/8 CLI flags and Block → Check → Adjust → Render Lessons Learned |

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
- [ ] Full status and plan: `3d engain repot.md` §9.2
