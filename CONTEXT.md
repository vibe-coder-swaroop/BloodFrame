# Project Context: blood-video-engine

> Concise repository context designed for Context7 indexing and AI coding agents.

- **Repository:** `vibe-coder-swaroop/blood-video-engine`
- **Language / Compiler:** Blood (`anomalyco/blood` `v0.0.25+`), zero-FFI pure Blood, requires Clang 16+ and FFmpeg (temporary external encoder).
- **Dependencies:** `motion` (`0.1.0`) and `timeline` (`0.1.0`) from `anomalyco/blood` (locked in `package.lock`, `caps: []`).
- **Goal:** A deterministic, Remotion-alternative code-to-video engine written in pure Blood with capability-enforced frame functions and an incremental path to a native FFmpeg-free exporter.

## Module Layout (`v0.3.0`)
- `package.blood` / `package.lock` — Manifest (`engine` `0.3.0`, entry `engine.main`).
- `font.blood` — 5x7 ASCII bitmap font, UTF-8-safe `prefix_chars`, `ascii_char_count`, `text_width`, `u64_to_str`.
- `canvas.blood` — `Rgb`, `Rgba`, `Canvas` (RGB24 buffer with straight alpha blending), `fill_gradient`, `fill_rect`, `fill_rounded_rect`, `fill_drop_shadow`, `fill_circle`, `fill_ellipse`, `stroke_line`, `draw_text`, `canvas_fade`.
- `schema.blood` — `@derive(std.Json)` structs (`Config`, `Layer`, `BarItem`) with field defaults, `config_timebase`, `validate_config`, `total_frames`.
- `scene.blood` — Pure `render_scene_at_ns`, `draw_layer` (`sliding_card`, `circle_pulse`, `lower_third`, `bar_chart`, `line_wipe`, `curtain`, `typewriter`, `text`, `rect`), `spring_progress` (`pkg/motion`), `ease_progress` (`pkg/motion`), `apply_fade`, `rational_subsample_ns`, `render_frame` (optional Hann motion blur via `timeline.shutter_weight`).
- `readcheck.blood` — `check_readability` enforcing `letters / 15 + 1.5s` hold duration on text layers.
- `main.blood` — Thin zero-FFI CLI (`--config`, `--info`, `--frame N`, `--range A:B[:STEP]`, `--readcheck`, `--help`) using typed `CliError` + `fail`.
- `engine_tests.blood` — 9 unit tests.
- `video.json` — Default `960x540` `30/1` fps declarative layer demo config.
- `render.sh` — Single FFmpeg boundary querying `./engine-bin --config "$CFG" --info`.
- `BUILD_PLAN.md` — Phased roadmap (Phase 1 complete; Phases 2–6 cover `pkg/image`, `pkg/svg`, `pkg/color`, Hindi/TrueType text, `pkg/audio`, parallelism/caching, and native exporters).

## Key Contracts
- `render_scene_at_ns` and `draw_layer` declare no `needs {}` and no `fails {}`.
- `shutter_samples: 1` renders crisp motion graphics; `shutter_samples: 2..=16` accumulates Hann-weighted sub-frame timestamps across `shutter_deg`.
- `render.sh` never hardcodes resolution or frame rate.
- `main.blood` uses typed `CliError` instead of `std.os.Libc` / `std.os.exit` to remain 100% zero-FFI.

## Standard Commands
```sh
blood check
blood test
blood lint
bash render.sh [output.mp4] [config.json]
./engine-bin --info
./engine-bin --readcheck
./engine-bin --frame 180 > frame.rgb
./engine-bin --range 15:260:48 > strip.rgb
```
