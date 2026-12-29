# `blood-video-engine` — Project Context (`v0.19.0`)

Pure-Blood (`v0.0.25`) deterministic programmatic video engine with zero C FFI inside the Blood package (53 `.blood` files, enforced by [`scripts/check_architecture.sh`](scripts/check_architecture.sh)). Apache-2.0, CC0 1.0 (`minimp3`), and ISO/IEC 11172-3 / 14496-3 attributions live in [`NOTICE.md`](NOTICE.md).

## Architecture & Module Map

### `core/` (29 files — `namespace engine`, zero film symbols)
- `core/pick.blood`: pixel-accurate cumulative layer hit-testing (`PickResult`, `pick_layer_at`, `format_pick_json` for `--pick X,Y,FRAME`; `-1` background, `-2` burned-in captions, out-of-bounds `CliError`).
- `core/frame_cache.blood`: content-addressed per-frame cache (`--frame-cache DIR`, atomic `.tmp` + rename, `.rgb` opaque / `.rgba` transparent payloads, bypassed via `--full`).
- `core/encoders.blood`: pure-Blood zero-FFmpeg sequence export (`png`, `bmp`, `ppm`, `qoi`; RGBA PNG `color_type=6`/QOI), draft H.264 `+faststart` MP4 writer **with optional 48 kHz stereo AAC-LC audio** (`PureMp4Encoder`, `encode_pure_mp4_av_frames`, `encode_aac_sound_file`), and MP4 header probe JSON wrapper (`Mp4ProbeReport`, `probe_mp4_file_json`).
- `core/yuv.blood`: pure-Blood BT.709 limited-range RGB24 → I420 planar converter (`canvas_to_i420`, `canvas_to_i420_parallel` via `std.tasks.par_for_chunks_mut`, `i420_to_packed`, `i420_diff_blocks`).
- `core/doctor.blood`: Agent/CLI DX JSON builders (`build_doctor_json`, `find_unknown_layer_kinds`, `find_unknown_config_keys` per-struct check via `std.json.Pull`, `eval_config_check`, `build_check_json`, `build_review_frames_json`).
- `core/layer_fx.blood`: 17 CSS/Skia blend modes, `apply_box_blur` (alpha-preserving when `c.has_alpha`), `composite_offscreen`, `composite_offscreen_parallel` (`std.tasks.par_for_chunks_mut`), RGBA `composite_row_band_rgba`, `draw_noise_bg`, `draw_gradient_rect`.
- `core/interpolation.blood`: `interpolate_range`, `interp`, `cubic_hermite`, `interpolate_hermite` (monotone-safe continuous-velocity splines), `interpolate_colors`, `spring_custom`, `monotone_sample`, `beat_to_s`, `bar_beat_to_ns`, `nearest_beat_error_ms`, `check_cue_sync`.
- `core/animations.blood`: named motion presets (`is_motion_preset`, `motion_preset_spring`, `motion_preset_eval` for `smooth`, `snappy`, `gentle`, `bounce`) plus existing animation evaluators.
- `core/canvas.blood`: RGB24 + optional `alpha` / `has_alpha` RGBA canvas (`canvas_new_rgba`, `canvas_clear_transparent`, `canvas_to_rgba32`, Porter-Duff `blend_pixel_pd`, `blend_pixel_pd_linear`, `canvas_fade`), subpixel bilinear helpers (`sample_rgb_bilinear`, `blit_image_subpixel`), and SDF/organic primitives.
- `core/cues.blood`: `Cue`, `collect_cues`, `cues_to_json`, and shared `TimingGrid` / `TimingSpan` API (`timing_grid_new`, `timing_add_span`, `timing_span_ns`, `timing_stagger_ns`, `timing_snap_beat_ns`).
- `core/batch.blood`: `parse_csv_rows`, `parse_json_rows`, `expand_output_pattern`, `json_escape_str`, `prop_row_to_json`, `canvas_fnv1a_hash`, `hash_hex16`, `compute_spectrum_bands`.
- `core/text_manifest.blood`: text sprite manifest builder (incl. real Pango/HarfBuzz/Cairo fonts inside nested `group`/`series` layers).
- `core/mesh3d.blood`, `core/lottie.blood`, `core/tracks.blood`, `core/remotion_sdk.blood` (`engine_schema_json` `"version"` field currently `"0.11.0"`), `core/post_fx.blood`, `core/props.blood`.
- `core/main.blood`: CLI entry (`--pick X,Y,FRAME`, `--quality draft|standard|high`, `--export-seq`, `--seq-fmt`, `--pure-mp4`, `--pure-qp`, `--probe-mp4`, `--doctor`, `--check-json`, `--review-frames`, `--frame-cache`, `--full`, `--transparent`, `--rgba`, `--resolution`, `--fps`, `--json-rows`, `--output-pattern`, `--frame`, `--range`, `--hashes`, `--schema`, `--info`, `--list-*`, `--init-style`, recursive `scale_layer`). Note `--doctor` currently reports `"0.14.0"` from `core/main.blood`.
- Supporting core modules: `core/assets.blood`, `core/audio_mix.blood`, `core/camera.blood`, `core/captions.blood`, `core/color_util.blood`, `core/font.blood`, `core/readcheck.blood`, `core/scene.blood` (RGBA transparent clear + dispatches unknown layer kinds through `draw_film_layer`), `core/schema.blood` (incl. `Config.transparent`), `core/vector_font.blood`.

### `codecs/` (17 files — zero FFI, no nested `package.blood`)
- `codecs/h264/` (8 files — `namespace engine.h264`, Apache-2.0): `bits`, `cavlc`, `coder`, `film`, `guess`, `head`, `tables`, `turn` (Constrained Baseline H.264 encoder & `+faststart` MP4 muxer, `kilat.h264` → `engine.h264`).
- `codecs/sound/` (8 files — `namespace engine.sound`, zero `Pipe`/FFI, Apache-2.0 + CC0 1.0 `minimp3` + ISO/IEC 11172-3/14496-3): `aac`, `deliver`, `fold`, `fx`, `mp3`, `shape`, `tables`, `time` (48 kHz stereo AAC-LC @ 192 kbps + `-1.0 dBTP` limiter + MP3 decoder).
- `codecs/mp4_probe.blood` (1 file — `namespace engine.mp4_probe`, Apache-2.0): zero-`ffprobe` MP4 header probe (`head_of`, `head_of_bytes`).

### `styles_engine/` (3 files) & `films/` (2 files)
- `styles_engine/`: `styles.blood`, `style_strokes.blood`, `custom_defs.blood`.
- `films/`: `film_registry.blood` (`film_layer_kinds`, `draw_film_layer`), `tilt_shift_film.blood` (`draw_tilt_shift_city`).

### Root package, data packs, assets & examples
- `package.blood`: Blood package manifest (`entry: "engine.main"`, zero FFI).
- `engine_tests.blood`: 35 engine unit tests (+ 18 in `codecs/h264/*.blood` + 10 in `codecs/sound/*.blood` = **63/63** passing `blood test` tests).
- `styles/`: **100** original MIT-licensed pure-data style packs (`styles/INDEX.md`, `styles/LICENSES.md`, `styles/hashes.json` — **100/100** verified).
- `templates/`: `quote.json`, `product_promo.json`, `lower_third.json`, `bar_chart.json`, `smooth_showcase.json` (60 fps, `linear_blend: true`, `180°` shutter).
- `examples/`: `harbor_morning.json` (1920×1080 @ 60 fps, 2280 frames / 38s), `catalog_gallery.json`, `build_plan_showcase.json`, `batch_demo.csv`, and additional showcase configs.
- `tests/pictures/`: 4 compact lossless SSIM reference PNGs (`blueprint.png`, `neon.png`, `bar_charts.png`, `harbor_morning.png`).

### External tools, installer, skill, scripts, CI & docs
- `tools/`: `text_bridge.c`, `studio_player.py`, `render_api.py`, `scene_writer.py`, `check_fields.py`, plus Phase 11 Python helpers (**14/14** `tools/test_*.py` unit tests): `verify_layout.py` (incl. `--text`), `check_video.py` (incl. `--loop`), `render_set.py` (`--set PATH=VALUE`), `catalog.py`.
- `render.sh`: primary `ffmpeg` encode/mux wrapper (`--transparent` WebM VP9 `yuva420p` / ProRes 4444 `yuva444p10le` / RGBA `png_seq`, `--csv`, `--multi-aspect`, `--hashes`, `--preview`, `--codec`).
- `scripts/`: `render_parallel.sh`, `snapshot.sh`, `transcribe.sh`, `bench_costs.sh`, `bench_public.sh`, `check_architecture.sh`, `check_layers.sh` (Phase 11 downward tier audit; current baseline: **78 upward sites / 14 edges**, 52 `CliError`), `check_smooth.sh` (60 fps smoothness/dup/jump/flicker analyzer), `verify_styles.sh`, and **17** `scripts/test_*.sh` suites (`test_alpha_exports`, `test_check_smooth`, `test_determinism`, `test_dx`, `test_encoders`, `test_install`, `test_parallel_studio`, `test_phase9_parallel`, `test_pick`, `test_pictures`, `test_pure_mp4`, `test_pure_mp4_audio`, `test_render_api`, `test_scene_writer`, `test_smooth_template`, `test_snapshot`, `test_transcribe`).
- `install.sh`, `skills/video/SKILL.md`, `.github/workflows/ci.yml`, `.github/workflows/release.yml`.
- `NOTICE.md`, `docs/BENCHMARKS.md`, `docs/PLATFORM_SUPPORT.md`.
