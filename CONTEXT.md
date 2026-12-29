# `blood-video-engine` — Project Context (`v0.18.0`)

Pure-Blood (`v0.0.25`) deterministic programmatic video engine with zero C FFI inside the Blood package (52 `.blood` files, enforced by [`scripts/check_architecture.sh`](scripts/check_architecture.sh)). Apache-2.0, CC0 1.0 (`minimp3`), and ISO/IEC 11172-3 / 14496-3 attributions live in [`NOTICE.md`](NOTICE.md).

## Architecture & Module Map

### `core/` (28 files — `namespace engine`, zero film symbols)
- `core/frame_cache.blood`: content-addressed per-frame cache (`--frame-cache DIR`, atomic `.tmp` + rename, `.rgb` opaque / `.rgba` transparent payloads, bypassed via `--full`). `frame_cache_key` hashes format version, frame, canvas size, timebase, total frames, shutter, fade, `cfg.transparent`, resolved `NamedStyle` theme/fonts, post-FX, LUT/asset/sprite/lottie digests, `custom_animations`, active layers, reactive audio sample, and active captions.
- `core/encoders.blood`: pure-Blood zero-FFmpeg sequence export (`is_supported_seq_fmt`, `encode_canvas_bytes`, `write_sequence_frame` for `png`, `bmp`, `ppm`, `qoi`; preserves `c.alpha` for RGBA PNG `color_type=6`/QOI; `gif` excluded due to lack of palette quantization in `pkg/image`), draft H.264 `+faststart` MP4 writer **with optional 48 kHz stereo AAC-LC audio** (`PureMp4Encoder`, `encode_pure_mp4_frames`, `encode_pure_mp4_av_frames`, `write_pure_mp4_file`, `write_pure_mp4_file_with_sound`, `encode_aac_sound_file`), and MP4 header probe JSON wrapper (`Mp4ProbeReport`, `parse_mp4_probe_json`, `probe_mp4_file_json`).
- `core/yuv.blood`: pure-Blood BT.709 limited-range (TV range: Y `16..235`, U/V `16..240`) RGB24 `Canvas` → I420 planar converter (`Yuv420Frame`, `canvas_to_i420`, `canvas_to_i420_parallel` via `std.tasks.par_for_chunks_mut`, `i420_to_packed`, `i420_diff_blocks`; odd dims clamp edge sample).
- `core/doctor.blood`: pure-Blood Agent/CLI DX JSON builders (`format_fixed_decimals`, `probe_doctor_checks`, `build_doctor_json`, `find_unknown_layer_kinds`, `find_unknown_config_keys` per-struct check via `std.json.Pull`, `collect_missing_assets`, `eval_config_check`, `build_check_json`, `build_check_error_json`, `build_review_frames_json`).
- `core/layer_fx.blood`: `random_seeded`, `noise_2d`, `apply_box_blur` (preserves & blurs alpha when `c.has_alpha`), `apply_layer_filters`, `blend_mode_supported`, `composite_offscreen`, `composite_offscreen_parallel` (`std.tasks.par_for_chunks_mut` 64-row bands), RGBA `composite_row_band_rgba`, 17 CSS/Skia blend modes (7 legacy byte-identical + 10 extended: `hard_light`, `soft_light`, `color_dodge`, `color_burn`, `difference`, `exclusion`, `hue`, `saturation`, `color`, `luminosity`), `build_shape_svg`, `draw_noise_bg`, `draw_gradient_rect`.
- `core/batch.blood`: `parse_csv_rows`, `parse_json_rows` (flat scalar object arrays), `expand_output_pattern` (traversal-safe `{name}`/`{key}` substitution), `json_escape_str`, `prop_row_to_json`, `canvas_fnv1a_hash`, `hash_hex16`, `compute_spectrum_bands` (10-band DFT spectral magnitude).
- `core/text_manifest.blood`: text sprite manifest builder (incl. real Pango/HarfBuzz/Cairo fonts inside nested `group`/`series` layers).
- `core/canvas.blood`: RGB24 + optional `alpha` / `has_alpha` RGBA canvas (`canvas_new_rgba`, `canvas_clear_transparent`, `canvas_to_rgba32`, Porter-Duff `blend_pixel_pd`, `blend_pixel_pd_linear`, `canvas_fade` alpha scaling) plus SDF/organic primitives.
- `core/mesh3d.blood`: pure-Blood software 3D triangle renderer (`draw_mesh_3d`: `cube`, `pyramid`, `octahedron`, XYZ rotation, back-face culling, Lambertian shading, painter's depth sort, wireframe).
- `core/lottie.blood`: Lottie JSON subset parser & vector renderer (`LottieDoc`, `LottieShape`, `LottieKeyframe`, `draw_lottie_doc`).
- `core/tracks.blood`, `core/remotion_sdk.blood` (`engine_schema_json` reads `film_layer_kinds()`; JSON `"version"` field currently `"0.11.0"`), `core/interpolation.blood`, `core/post_fx.blood`, `core/props.blood`.
- `core/main.blood`: CLI entry (`--export-seq DIR --seq-fmt png|bmp|ppm|qoi`, `--pure-mp4 OUT.mp4`, `--pure-qp 12..51`, `--probe-mp4 PATH`, `--doctor`, `--check-json`, `--review-frames`, `--frame-cache DIR`, `--full`, `--transparent`, `--rgba`, `--resolution WxH|720p|1080p|4k`, `--fps N`, `--json-rows FILE`, `--output-pattern PAT`, `--frame`, `--range`, `--hashes`, `--schema`, `--info`, `--list-*`, `--init-style`, recursive `scale_layer`). Note `--doctor` currently reports `"0.14.0"` from `core/main.blood`.
- Supporting core modules: `core/animations.blood`, `core/assets.blood`, `core/audio_mix.blood`, `core/camera.blood`, `core/captions.blood`, `core/color_util.blood`, `core/cues.blood`, `core/font.blood`, `core/readcheck.blood`, `core/scene.blood` (RGBA transparent clear + dispatches unknown layer kinds through `draw_film_layer`), `core/schema.blood` (incl. `Config.transparent`), `core/vector_font.blood`.

### `codecs/` (17 files — zero FFI, no nested `package.blood`)
- `codecs/h264/` (8 files — `namespace engine.h264`, Apache-2.0): `bits`, `cavlc`, `coder`, `film`, `guess`, `head`, `tables`, `turn` — pure-Blood H.264 Constrained Baseline encoder (`Taste`, `Coder`) & `+faststart` MP4 muxer (`Film`, `sound_file`), ported verbatim from `bikinmotion/bloodmotion` (`h264/`) with `kilat.h264` → `engine.h264` namespace adaptation. Supports even positive dimensions, BT.709 limited-range VUI tags matching `core/yuv.blood`, I+P CAVLC frames (no B-frames/CABAC/deblocking), and `ftyp` + `moov` before `mdat`.
- `codecs/sound/` (8 files — `namespace engine.sound`, zero `Pipe`/FFI, Apache-2.0 + CC0 1.0 `minimp3` + ISO/IEC 11172-3/14496-3): `aac`, `deliver`, `fold`, `fx`, `mp3`, `shape`, `tables`, `time` — stereo 48 kHz `Wave`, AAC-LC encoder @ 192 kbps (`encode_aac_frames`, `Wave.coded`, `Wave.encode_delivered` with `-1.0 dBTP` true-peak limiter), MP3 decoder (`decode_mp3`), and audio DSP helpers.
- `codecs/mp4_probe.blood` (1 file — `namespace engine.mp4_probe`, Apache-2.0): zero-`ffprobe` MP4 header probe (`head_of`, `head_of_bytes`) adapted from `media/mp4.blood` (`Pipe` test block removed).

### `styles_engine/` (3 files — `namespace engine`)
- `styles_engine/styles.blood`, `styles_engine/style_strokes.blood`, `styles_engine/custom_defs.blood`.

### `films/` (2 files — `namespace engine`)
- `films/film_registry.blood`: film boundary registry exposing `film_layer_kinds()` and `draw_film_layer(...)` so `core/` carries zero film names or direct film imports.
- `films/tilt_shift_film.blood`: pure-Blood 3D/isometric Tilt-Shift Miniature coastal town film renderer (`draw_tilt_shift_city`: 6 camera shots).

### Root package, data packs, assets & examples
- `package.blood`: Blood package manifest (`entry: "engine.main"`, zero FFI).
- `engine_tests.blood`: 30 engine unit tests (+ 18 in `codecs/h264/*.blood` + 10 in `codecs/sound/*.blood` = **58/58** passing `blood test` tests).
- `styles/`: **100** original MIT-licensed pure-data style packs across 15 categories (`styles/INDEX.md`), `styles/LICENSES.md`, and `styles/hashes.json` (**100/100** verified by `scripts/verify_styles.sh`).
- `templates/`: `quote.json`, `product_promo.json`, `lower_third.json`, `bar_chart.json`.
- `examples/`: `harbor_morning.json` (1920×1080 @ 60 fps, 2280 frames / 38s `tilt_shift` film), `catalog_gallery.json`, `build_plan_showcase.json`, `batch_demo.csv`, and additional showcase configs.
- `tests/pictures/`: 4 compact lossless SSIM reference PNGs (`blueprint.png`, `neon.png`, `bar_charts.png`, `harbor_morning.png`) verified by `scripts/test_pictures.sh`.

### External tools, installer, skill, scripts, CI & docs
- `tools/text_bridge.c`: standalone Pango/HarfBuzz/Cairo/Fontconfig text rasterizer (compiled to gitignored `tools/text_bridge`).
- `tools/studio_player.py`, `tools/render_api.py`, `tools/scene_writer.py`.
- `tools/check_fields.py`: flat pub-field typo checker (`exit 0/1`).
- Phase 11 Python tools (**14/14** unit tests via `python3 -m unittest discover -s tools -p 'test_*.py'`): `tools/verify_layout.py` (incl. `--text`), `tools/check_video.py` (incl. `--loop`), `tools/render_set.py` (`--set PATH=VALUE`), `tools/catalog.py`.
- `render.sh`: primary `ffmpeg` encode/mux wrapper (`--transparent` WebM VP9 `yuva420p` / ProRes 4444 `yuva444p10le` / RGBA `png_seq`, `--csv`, `--multi-aspect`, `--hashes`, `--preview`, `--codec`).
- `scripts/render_parallel.sh`: parallel multi-core chunked renderer with SHA-256 disk chunk cache, `--full`, `--frame-cache`, `--resolution`, `--fps`, `--batch-json`, `--out-pattern`, and `loudnorm` AAC + `+faststart`.
- `scripts/snapshot.sh` (labeled contact-sheet PNG from `--review-frames`, `--json`), `scripts/transcribe.sh` (Whisper.cpp wrapper + offline JSON conversion), `scripts/bench_costs.sh` (stage profiler), `scripts/bench_public.sh` (5-run benchmark).
- `scripts/check_architecture.sh`, `scripts/verify_styles.sh`, and 14 `scripts/test_*.sh` suites (`test_alpha_exports`, `test_determinism`, `test_dx`, `test_encoders`, `test_install`, `test_parallel_studio`, `test_phase9_parallel`, `test_pictures`, `test_pure_mp4`, `test_pure_mp4_audio`, `test_render_api`, `test_scene_writer`, `test_snapshot`, `test_transcribe`).
- `install.sh` (POSIX Linux `x86_64`/`aarch64` installer with SHA-256 + hardlink/traversal checks + `--from-dir`), `skills/video/SKILL.md` (`bloodframe-video` agent guide).
- `.github/workflows/ci.yml` & `.github/workflows/release.yml` (pinned `actions/checkout` SHA & Blood `0.0.25` SHA-256).
- `NOTICE.md`, `docs/BENCHMARKS.md`, `docs/PLATFORM_SUPPORT.md`.
