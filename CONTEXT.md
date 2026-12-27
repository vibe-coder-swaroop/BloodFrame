# Project Context: blood-video-engine

> Concise repository context designed for Context7 indexing and AI coding agents.

- **Repository:** `vibe-coder-swaroop/blood-video-engine`
- **Language / Compiler:** Blood (`anomalyco/blood` `v0.0.25+`), zero-FFI pure Blood, requires Clang 16+ and FFmpeg (temporary external encoder).
- **Dependencies (`package.lock`, all `caps: []`):** `motion` (`0.1.0`), `timeline` (`0.1.0`), `color` (`0.1.0`), `image` (`0.1.0`), `svg` (`0.1.0`, transitive `xml`).
- **Goal:** Deterministic, Remotion-alternative code-to-video engine in pure Blood with capability-enforced frame functions and an incremental path to a native FFmpeg-free exporter.

## Module Layout (`v0.4.0`)
- `package.blood` / `package.lock` — Manifest (`engine` `0.4.0`, entry `engine.main`).
- `font.blood` — 5x7 ASCII bitmap font, UTF-8-safe `prefix_chars`, `ascii_char_count`, `text_width`, `u64_to_str`.
- `color_util.blood` — `parse_css_color`, `pick_css_color` (`#hex`, `oklch(...)`, `rgb(...)`, named), `apply_cube_lut` (tetrahedral `.cube` grading).
- `camera.blood` — Unified `Camera` (`cx`, `cy`, `zoom`), `world_to_screen_x`, `world_to_screen_y`, `world_to_screen_len`.
- `assets.blood` — Startup preloader (`Asset`, `AssetStore`, `load_image_asset`, `load_svg_asset`, `preload_assets`, `preload_lut`) keeping frame rendering free of `std.sys.Fs`.
- `canvas.blood` — `Rgb`, `Rgba`, `Canvas` (RGB24 with straight/linear-light alpha blending), `fill_gradient`, `fill_rect`, `fill_rounded_rect`, `fill_drop_shadow`, `fill_circle`, `fill_ellipse`, `stroke_line`, `draw_text`, `canvas_fade`, `blit_rgba`, `fill_iris_mask`, `canvas_tint`.
- `schema.blood` — `@derive(std.Json)` structs (`Config`, `Layer`, `BarItem`) with field defaults, CSS color overrides, `config_timebase`, `validate_config`, `total_frames`.
- `scene.blood` — Pure `sample_camera`, `render_scene_at_ns`, `draw_layer` (`camera`, `sliding_card`, `image`, `svg`, `circle_pulse`, `lower_third`, `bar_chart`, `iris`, `dissolve`, `flash`, `line_wipe`, `curtain`, `typewriter`, `text`, `rect`), `apply_fade`, `render_frame`.
- `readcheck.blood` — `check_readability` enforcing `letters / 15 + 1.5s` hold duration on text layers.
- `main.blood` — Zero-FFI CLI (`--config`, `--info`, `--frame N`, `--range A:B[:STEP]`, `--readcheck`, `--help`) using typed `CliError` + `fail`.
- `engine_tests.blood` — 12 unit tests including bit-exact `image.diff` determinism check.
- `assets/logo.svg`, `assets/look.cube` — Original vector emblem and 2x2x2 `.cube` LUT demo assets.
- `video.json` — Default `960x540` `30/1` fps declarative demo config showcasing SVG, camera zoom/pan, LUT grade, iris opening, and flash cut.
- `render.sh` — Single FFmpeg boundary querying `./engine-bin --config "$CFG" --info`.
- `BUILD_PLAN.md` — Phases 1–2 complete; Phases 3–6 cover `pkg/audio` & `.srt`, parallelism & caching, native FFmpeg-free exporters, and live preview.

## Key Contracts
- `render_scene_at_ns` and `draw_layer` declare no `needs {}` and no `fails {}`.
- `image` and `svg` assets are preloaded once in `main` before rendering; world-space layers project through `Camera` unless `screen_space: true`.
- `shutter_samples: 1` renders crisp UI/text graphics; `2..=16` enables Hann-weighted temporal motion blur.
- `main.blood` remains 100% zero-FFI (`CliError` + `fail`, no `std.os.Libc`).
