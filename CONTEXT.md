# `blood-video-engine` — Project Context (`v0.17.0`)

Pure-Blood (`v0.0.25`) deterministic programmatic video engine with zero C FFI inside the Blood package (51 `.blood` files, enforced by [`scripts/check_architecture.sh`](scripts/check_architecture.sh)). Apache-2.0, CC0 1.0 (`minimp3`), and ISO/IEC 11172-3 / 14496-3 attributions live in [`NOTICE.md`](NOTICE.md).

## Architecture & Module Map

### `core/` (27 files — `namespace engine`, zero film symbols)
- `core/encoders.blood`: pure-Blood zero-FFmpeg sequence export (`is_supported_seq_fmt`, `encode_canvas_bytes`, `write_sequence_frame` for `png`, `bmp`, `ppm`, `qoi`; `gif` excluded due to lack of palette quantization in `pkg/image`), draft H.264 `+faststart` MP4 writer **with optional 48 kHz stereo AAC-LC audio** (`PureMp4Encoder`, `pure_mp4_new`, `pure_mp4_push_i420`, `pure_mp4_push_canvas`, `pure_mp4_finish`, `pure_mp4_finish_with_sound`, `encode_pure_mp4_frames`, `encode_pure_mp4_av_frames`, `write_pure_mp4_file`, `write_pure_mp4_file_with_sound`, `audio_buffer_to_wave_slice`, `encode_aac_sound_file`), and MP4 header probe JSON wrapper (`Mp4ProbeReport`, `parse_mp4_probe_json`, `probe_mp4_file_json`).
- `core/yuv.blood`: pure-Blood BT.709 limited-range (TV range: Y `16..235`, U/V `16..240`) RGB24 `Canvas` → I420 planar converter (`Yuv420Frame`, `canvas_to_i420`, `canvas_to_i420_parallel` via `std.tasks.par_for_chunks_mut`, `i420_to_packed`, `i420_diff_blocks`; odd dims clamp edge sample).
- `core/doctor.blood`: pure-Blood Agent/CLI DX JSON builders (`format_fixed_decimals`, `probe_doctor_checks`, `build_doctor_json`, `find_unknown_layer_kinds`, `collect_missing_assets`, `eval_config_check`, `build_check_json`, `build_check_error_json`, `build_review_frames_json`).
- `core/layer_fx.blood`: `random_seeded`, `noise_2d`, `apply_box_blur`, `apply_layer_filters`, `blend_mode_supported`, `composite_offscreen`, `composite_offscreen_parallel` (`std.tasks.par_for_chunks_mut` 64-row bands), 17 CSS/Skia blend modes (7 legacy byte-identical + 10 extended: `hard_light`, `soft_light`, `color_dodge`, `color_burn`, `difference`, `exclusion`, `hue`, `saturation`, `color`, `luminosity`), `build_shape_svg`, `draw_noise_bg`, `draw_gradient_rect`.
- `core/mesh3d.blood`: pure-Blood software 3D triangle renderer (`draw_mesh_3d`: `cube`, `pyramid`, `octahedron`, XYZ rotation, back-face culling, Lambertian shading, painter's depth sort, wireframe).
- `core/lottie.blood`: Lottie JSON subset parser & vector renderer (`LottieDoc`, `LottieShape`, `LottieKeyframe`, `draw_lottie_doc` supporting `el`/`rc` + animated `p`/`s`/`r`/`o` keyframes).
- `core/batch.blood`: `parse_csv_rows`, `prop_row_to_json`, `canvas_fnv1a_hash`, `hash_hex16`, `compute_spectrum_bands` (10-band DFT spectral magnitude).
- `core/tracks.blood`: `PropertyTrack`, `ColorTrack`, `LayerTrackState` (incl. `draw_on`), `eval_layer_tracks`, `resolve_anchor_xy`, `format_counter_value`.
- `core/remotion_sdk.blood`: `CodeComposition`, `CompositionRegistry`, `sdk_sequence`, `sdk_series`, `sdk_loop`, `sdk_freeze`, `sdk_shape`, `sdk_counter`, `sdk_gradient_rect`, `sdk_prop_track`, `sdk_color_track`, `engine_schema_json` (reads `film_layer_kinds()`; JSON `"version"` field currently `"0.11.0"`).
- `core/interpolation.blood`: `interpolate_range`, `interp`, `interpolate_colors`, `lerp_rgb_linear`, `spring_custom`, `monotone_sample`, `beat_to_s`, `bar_beat_to_ns`, `nearest_beat_error_ms`, `check_cue_sync`.
- `core/post_fx.blood`: `apply_color_grade`, `apply_duotone`, `apply_pixelate`, `apply_bloom`, `apply_chromatic_aberration`, `apply_halftone`, `apply_dither` (Bayer 4×4), `apply_scanlines`, `apply_tilt_shift` (2-pass optical DoF blur), `apply_grid_overlay` (`blueprint`, `swiss`, `ruled`, `dots`, `frame`, `brackets`, `terminal`, `pixel`, `circuit`, `transit`, `spreadsheet`, `hatch`, `radar`, `comic`), `apply_letterbox`.
- `core/props.blood`: `PropEntry`, `parse_props_json`, `apply_template`, `merge_props`, `apply_props_to_config`.
- `core/main.blood`: CLI entry (`--export-seq DIR --seq-fmt png|bmp|ppm|qoi`, `--pure-mp4 OUT.mp4`, `--pure-qp 12..51`, `--probe-mp4 PATH`, `--doctor`, `--check-json`, `--review-frames`, `--frame`, `--range`, `--hashes`, `--schema`, `--info`, `--list-*`, `--init-style`, recursive `scale_layer`). Note `--doctor` currently reports `"0.14.0"` from `core/main.blood`.
- Supporting core modules: `core/animations.blood`, `core/assets.blood`, `core/audio_mix.blood`, `core/camera.blood`, `core/canvas.blood`, `core/captions.blood`, `core/color_util.blood`, `core/cues.blood`, `core/font.blood`, `core/readcheck.blood`, `core/scene.blood` (dispatches unknown layer kinds through `draw_film_layer`), `core/schema.blood`, `core/text_manifest.blood`, `core/vector_font.blood`.

### `codecs/` (17 files — zero FFI, no nested `package.blood`)
- `codecs/h264/` (8 files — `namespace engine.h264`, Apache-2.0): `bits`, `cavlc`, `coder`, `film`, `guess`, `head`, `tables`, `turn` — pure-Blood H.264 Constrained Baseline encoder (`Taste`, `Coder`) & `+faststart` MP4 muxer (`Film`, `sound_file`), ported verbatim from `bikinmotion/bloodmotion` (`h264/`) with `kilat.h264` → `engine.h264` namespace adaptation. Supports even positive dimensions (SPS cropping handles non-multiples of 16), BT.709 limited-range VUI tags matching `core/yuv.blood`, I+P CAVLC frames (no B-frames/CABAC/deblocking), and `ftyp` + `moov` before `mdat`.
- `codecs/sound/` (8 files — `namespace engine.sound`, zero `Pipe`/FFI, Apache-2.0 + CC0 1.0 `minimp3` + ISO/IEC 11172-3/14496-3): `aac`, `deliver`, `fold`, `fx`, `mp3`, `shape`, `tables`, `time` — stereo 48 kHz `Wave`, AAC-LC encoder @ 192 kbps (`encode_aac_frames`, `Wave.coded`, `Wave.encode_delivered` with `-1.0 dBTP` true-peak limiter), MP3 decoder (`decode_mp3`), and audio DSP helpers.
- `codecs/mp4_probe.blood` (1 file — `namespace engine.mp4_probe`, Apache-2.0): zero-`ffprobe` MP4 header probe (`head_of`, `head_of_bytes`) adapted from `media/mp4.blood` (`Pipe` test block removed).

### `styles_engine/` (3 files — `namespace engine`)
- `styles_engine/styles.blood`: 24 original built-in style presets + `StyleRegistry` + `CustomStyleDef` (`surface`, `transition_default`, `dither`, `bloom`, `pixelate`, `stroke_jitter`, `stroke_dash`, `frame_step`), `--init-style` generating `style.json` + `GUIDE.md` + `demo.json`.
- `styles_engine/style_strokes.blood`: deterministic hand-drawn stroke engine (`draw_styled_polyline`, `draw_sketch_line`, `draw_sketch_rect`, `draw_sketch_circle`, `draw_sketch_arrow`, `draw_sketch_underline` with `wrapping_mul` jitter, dash/gap, and `draw_on`).
- `styles_engine/custom_defs.blood`: user/custom style, font, animation, and `remotion_sdk_demo` composition registrations.

### `films/` (2 files — `namespace engine`)
- `films/film_registry.blood`: film boundary registry exposing `film_layer_kinds()` and `draw_film_layer(...)` so `core/` carries zero film names or direct film imports.
- `films/tilt_shift_film.blood`: pure-Blood 3D/isometric Tilt-Shift Miniature coastal town film renderer (`draw_tilt_shift_city`: 6 camera shots, depth-sorted buildings, twilight windows, cast shadows, ferries with wakes, 5-car viaduct train, traffic lights, cars/buses, park fountain, trees, cloud shadows).

### Root package, data packs, assets & examples
- `package.blood`: Blood package manifest (`entry: "engine.main"`, zero FFI).
- `engine_tests.blood`: 25 engine unit tests (+ 18 in `codecs/h264/*.blood` + 10 in `codecs/sound/*.blood` = **53/53** passing `blood test` tests).
- `styles/`: **100** original MIT-licensed pure-data style packs across 15 categories (`styles/INDEX.md`), `styles/LICENSES.md`, and `styles/hashes.json` (**100/100** verified by `scripts/verify_styles.sh`).
- `templates/`: `quote.json`, `product_promo.json`, `lower_third.json`, `bar_chart.json`.
- `assets/sample_lottie.json`, `video.json`, `examples/harbor_morning.json` (**Harbor Morning** 1920×1080 @ 60 fps, 2280 frames / 38s `tilt_shift` film), `examples/build_plan_showcase.json`, `examples/batch_demo.csv`, and additional showcase configs in `examples/`.

### External tools, scripts, CI & docs
- `tools/text_bridge.c`: standalone Pango/HarfBuzz/Cairo/Fontconfig text rasterizer (compiled to gitignored `tools/text_bridge`).
- `tools/studio_player.py`: zero-external-dep HTML5 Studio & Timeline Player generator (scrubber, speed `0.25x`–`2x`, inspector, read-only `styles/*/style.json` metadata).
- `tools/render_api.py`: Python stdlib HTTP render job queue API & worker runner (`/health`, `/styles`, `/jobs`, `/jobs/<id>`, `/jobs/<id>/output`, `DELETE /jobs/<id>`).
- `tools/scene_writer.py`: Python stdlib prompt-to-scene-JSON CLI (deterministic `local` planner scanning `styles/*/style.json` + optional `OPENAI_API_KEY` provider, validated via `./engine-bin --info`).
- `render.sh`: primary `ffmpeg` encode/mux wrapper (`--csv`, `--multi-aspect`, `--hashes`, `--preview`, `--codec`).
- `scripts/render_parallel.sh`: parallel multi-core chunked renderer with SHA-256 disk chunk cache and `loudnorm` AAC + `+faststart`.
- `scripts/transcribe.sh`: optional Whisper.cpp CLI wrapper (`whisper-cli`/`whisper-cpp`/`main`) + offline `--from-whisper-json` / `--mock-json` converter to SRT, WebVTT, and engine caption JSON.
- `scripts/bench_costs.sh`: stage-by-stage wall-clock profiler (`text_manifest_ms`, `text_bridge_ms`, `render_raw_ms`, `audio_mix_ms`, `ffmpeg_encode_ms`, optional `--json`).
- `scripts/check_architecture.sh`, `scripts/verify_styles.sh`, and 9 test suites (`scripts/test_pure_mp4.sh`, `scripts/test_pure_mp4_audio.sh`, `scripts/test_dx.sh`, `scripts/test_determinism.sh`, `scripts/test_encoders.sh`, `scripts/test_transcribe.sh`, `scripts/test_parallel_studio.sh`, `scripts/test_render_api.sh`, `scripts/test_scene_writer.sh`).
- `.github/workflows/ci.yml`: Linux CI workflow (`ubuntu-24.04`, `contents: read`, pinned `actions/checkout` SHA & Blood `0.0.25` SHA-256).
- `NOTICE.md`: Apache-2.0, CC0 1.0 (`minimp3`), and ISO/IEC 11172-3/14496-3 attributions plus explicit MIT / zero CC BY-NC / zero GPL/LGPL boundaries.
- `docs/PLATFORM_SUPPORT.md`: verified Blood `0.0.25` capability matrix (`std.tasks`, `pkg/ui` FFI boundary, `pkg/gpu` `Gpu.Sim()`, `pkg/shader` CPU WGSL, `wasm32` flags, `pkg/image` encoders, early `pkg/ffv1`/`pkg/flac`).
