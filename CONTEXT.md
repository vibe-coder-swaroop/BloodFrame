# `blood-video-engine` — Project Context (`v0.20.0`)

Pure-Blood (`v0.0.25`) deterministic programmatic video engine with zero C FFI inside the Blood package (54 `.blood` files, enforced by [`scripts/check_architecture.sh`](scripts/check_architecture.sh) and [`scripts/check_layers.sh`](scripts/check_layers.sh) `--strict` = **0 upward refs**). Apache-2.0, CC0 1.0 (`minimp3`), and ISO/IEC 11172-3 / 14496-3 attributions live in [`NOTICE.md`](NOTICE.md).

## `v0.20.0` Status (Wave 8)
- **Downward-only layering clean (`0` upward refs / `0` edges, down from `78` / `14`)**: Tier 0 (`28` files: `17` `codecs/**` + `11` pure `core/*.blood` incl. new `core/errors.blood` holding `CliError`), Tier 1 (`22` files: `17` `core/*.blood` + `2` `films/*.blood` + `3` `styles_engine/*.blood`), Tier 2 (`1` file: `core/doctor.blood`), Tier 3 (`1` file: `core/main.blood`); `52` mapped + root `package.blood` + `engine_tests.blood` = **`54` `.blood` files**.
- **Phase 10 Step 2 live proof (`scripts/test_rational_fps.sh`)**: `24/1` (48f), `30/1` (60f), `60/1` (120f) — `12/12` pairs bit-exact (`DiffB=0`, `MAE=0.000000`, `PSNR=inf`) with `grain=0`; default `keynote` frame-index-seeded grain drift (`PSNR=36.82–36.91 dB`, identical rect `x`-bounds) tracked in [`docs/PHASE10_AUDIT.md`](docs/PHASE10_AUDIT.md) (note: audit line numbers reflect pre-Wave-8 start state).
- **Phase 11 agent skill**: [`skills/video/SKILL.md`](skills/video/SKILL.md) upgraded with Wave 7/8 CLI flags and Block → Check → Adjust → Render Lessons Learned.
- **CI**: `.github/workflows/ci.yml` now runs `bash scripts/check_layers.sh --strict` and `bash scripts/test_rational_fps.sh` (zero skipped checks).

## Architecture & Module Map

### `core/` (30 files — `namespace engine`, zero film symbols)
- **Tier 0 pure primitives (`11` files)**: `core/errors.blood` (`CliError`), `core/interpolation.blood` (incl. moved `resolve_spring`, `spring_progress`, `ease_progress`, `ns_to_s`, plus `cubic_hermite`, `interpolate_hermite`), `core/animations.blood` (named presets `smooth`, `snappy`, `gentle`, `bounce`), `core/canvas.blood` (RGB24/RGBA + `fill_glass_card_styled`, `sample_rgb_bilinear`, `blit_image_subpixel`), `core/camera.blood`, `core/color_util.blood`, `core/font.blood`, `core/lottie.blood`, `core/mesh3d.blood`, `core/post_fx.blood`, `core/yuv.blood`.
- **Tier 1 scene/model consumers (`17` files)**: `core/assets.blood`, `core/audio_mix.blood`, `core/batch.blood`, `core/captions.blood`, `core/cues.blood` (incl. `TimingGrid` / `TimingSpan`), `core/encoders.blood` (pure-Blood `png`/`bmp`/`ppm`/`qoi`, draft H.264 + AAC-LC `+faststart` MP4, `--probe-mp4`), `core/frame_cache.blood` (`--frame-cache` / `--full`), `core/layer_fx.blood` (17 CSS blend modes, alpha-preserving blur, parallel row bands), `core/pick.blood` (`--pick X,Y,FRAME`), `core/props.blood`, `core/readcheck.blood`, `core/remotion_sdk.blood` (`engine_schema_json` `"version"` field currently `"0.11.0"`), `core/scene.blood` (incl. moved `CueCheck`/`check_cue_sync`, RGBA transparent clear, `draw_film_layer`), `core/schema.blood` (incl. `Config.transparent`), `core/text_manifest.blood` (incl. real fonts in `group`/`series`), `core/tracks.blood`, `core/vector_font.blood`.
- **Tier 2 verify (`1` file)**: `core/doctor.blood` (`--doctor`, per-struct `--check-json`, `--review-frames`).
- **Tier 3 cli/host (`1` file)**: `core/main.blood` (CLI flags incl. `--pick`, `--quality`, `--export-seq`, `--pure-mp4`, `--pure-qp`, `--probe-mp4`, `--doctor`, `--check-json`, `--review-frames`, `--frame-cache`, `--full`, `--transparent`, `--rgba`, `--resolution`, `--fps`, `--json-rows`, `--output-pattern`, `--frame`, `--range`, `--hashes`, `--schema`, `--info`, `--list-*`, `--init-style`). Note `--doctor` currently reports `"0.14.0"` from `core/main.blood`.

### `codecs/` (17 files — Tier 0, zero FFI, no nested `package.blood`)
- `codecs/h264/` (8 files — `namespace engine.h264`, Apache-2.0): `bits`, `cavlc`, `coder`, `film`, `guess`, `head`, `tables`, `turn`.
- `codecs/sound/` (8 files — `namespace engine.sound`, zero `Pipe`/FFI, Apache-2.0 + CC0 1.0 `minimp3` + ISO/IEC 11172-3/14496-3): `aac`, `deliver`, `fold`, `fx`, `mp3`, `shape`, `tables`, `time`.
- `codecs/mp4_probe.blood` (1 file — `namespace engine.mp4_probe`, Apache-2.0): zero-`ffprobe` MP4 header probe.

### `styles_engine/` (3 files — Tier 1) & `films/` (2 files — Tier 1)
- `styles_engine/`: `styles.blood` (incl. `StyleTheme` wrapper `fill_glass_card`), `style_strokes.blood`, `custom_defs.blood`.
- `films/`: `film_registry.blood` (`film_layer_kinds`, `draw_film_layer`), `tilt_shift_film.blood` (`draw_tilt_shift_city`).

### Root package, data packs, assets & examples
- `package.blood`: Blood package manifest (`entry: "engine.main"`, zero FFI).
- `engine_tests.blood`: 35 engine unit tests (+ 18 in `codecs/h264/*.blood` + 10 in `codecs/sound/*.blood` = **63/63** passing `blood test` tests).
- `styles/`: **100** original MIT-licensed pure-data style packs (`styles/INDEX.md`, `styles/LICENSES.md`, `styles/hashes.json` — **100/100** verified).
- `templates/`: `quote.json`, `product_promo.json`, `lower_third.json`, `bar_chart.json`, `smooth_showcase.json`.
- `examples/`: `harbor_morning.json` (1920×1080 @ 60 fps, 2280 frames / 38s), `catalog_gallery.json`, `build_plan_showcase.json`, `batch_demo.csv`, and additional showcase configs.
- `tests/pictures/`: 4 compact lossless SSIM reference PNGs (`blueprint.png`, `neon.png`, `bar_charts.png`, `harbor_morning.png`).

### External tools, installer, skill, scripts, CI & docs
- `tools/`: `text_bridge.c`, `studio_player.py`, `render_api.py`, `scene_writer.py`, `check_fields.py`, plus Phase 11 Python helpers (**14/14** `tools/test_*.py` unit tests): `verify_layout.py` (incl. `--text`), `check_video.py` (incl. `--loop`), `render_set.py` (`--set PATH=VALUE`), `catalog.py`.
- `render.sh`: primary `ffmpeg` encode/mux wrapper (`--transparent` WebM VP9 `yuva420p` / ProRes 4444 `yuva444p10le` / RGBA `png_seq`, `--csv`, `--multi-aspect`, `--hashes`, `--preview`, `--codec`).
- `scripts/`: `render_parallel.sh`, `snapshot.sh`, `transcribe.sh`, `bench_costs.sh`, `bench_public.sh`, `check_architecture.sh`, `check_layers.sh` (`--strict` = `0` upward refs), `check_smooth.sh`, `verify_styles.sh`, and **18** `scripts/test_*.sh` suites (`test_alpha_exports`, `test_check_smooth`, `test_determinism`, `test_dx`, `test_encoders`, `test_install`, `test_parallel_studio`, `test_phase9_parallel`, `test_pick`, `test_pictures`, `test_pure_mp4`, `test_pure_mp4_audio`, `test_rational_fps`, `test_render_api`, `test_scene_writer`, `test_smooth_template`, `test_snapshot`, `test_transcribe`).
- `install.sh`, `skills/video/SKILL.md`, `.github/workflows/ci.yml`, `.github/workflows/release.yml`.
- `NOTICE.md`, `docs/BENCHMARKS.md`, `docs/PHASE10_AUDIT.md`, `docs/PLATFORM_SUPPORT.md`.
