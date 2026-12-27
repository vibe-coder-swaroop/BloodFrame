# Project Context: blood-video-engine

> Concise repository context designed for Context7 indexing and AI coding agents.

- **Repository:** `vibe-coder-swaroop/blood-video-engine`
- **Language / Compiler:** Blood (`anomalyco/blood` `v0.0.25+`), requires Clang 16+ and FFmpeg (temporary external encoder).
- **Goal:** A deterministic, Remotion-alternative code-to-video engine written in pure Blood with capability-enforced frame functions and an incremental path to a native FFmpeg-free exporter.

## Entrypoints & Files
- `package.blood` — Blood package manifest (`engine` `0.2.0`, entry `engine.main`).
- `main.blood` — Complete engine (`Config`, `BarItem`, `Spring`, `spring_unit`, `spring_value`, `tween`, `ease`, `push_rect`, `Clip`, `Sequence`, `clip_rects`, `glyph`, `text_color`, `text`, `prefix_chars`, `timeline`, `scene`, `fade`, `draw`, `render_frames`, `main`) and 10 unit tests.
- `video.json` — Declarative JSON video template driving title, lower-third label/subtitle, intro/chart/outro frame durations, accent RGB color, and bar chart data.
- `render.sh` — Single FFmpeg boundary: compiles `engine-bin` and pipes raw RGB24 (`640x360`, `30 fps`) from stdout directly into `ffmpeg` to produce `yuv420p` MP4 with zero temporary `.rgb` file.
- `BUILD_PLAN.md` — Full phased architecture & roadmap (including native Blood `pkg/*` adoption and FFmpeg replacement stages).

## Key Design Contracts
- `scene(config, frame) -> Vec<Rect>` declares no `needs {}` and no `fails {}` — pure and deterministic.
- `clip_rects` evaluates clips at local frame `n` (`0..total`), allowing clips to be moved or overlapped on `timeline(config)`.
- `spring_unit(frame, fps, Spring)` uses closed-form damped harmonic oscillator equations (underdamped, critically damped, overdamped) so no state is carried across frames.
- `prefix_chars` and `text_color` decode Unicode scalars cleanly so multi-byte UTF-8 strings (e.g., Hindi, emoji) never trap on byte boundaries.
- `render_frames` keeps RAM usage constant (`O(1)` frames in memory) and streams directly to stdout.

## Standard Commands
```sh
blood check
blood test
blood lint
bash render.sh [output.mp4]
```

## Relevant Blood Standard Packages (`anomalyco/blood/pkg/`)
`motion`, `timeline`, `image` (PNG/JPEG 4:2:0/GIF/WebP/diff), `svg`, `color`, `audio`, `ffv1`, `shader`, `ui`.

## Current Constraints
- Fixed resolution `640x360` at `30 fps` (configurable dimensions planned in `BUILD_PLAN.md` Phase 1).
- Built-in 5x7 bitmap font supports uppercase ASCII (`A-Z`, `0-9`, basic punctuation); non-ASCII characters are safely skipped until TrueType/shaping lands in Phase 2.
- Silent MP4 only; audio mixing and native exporters (GIF -> MJPEG AVI -> FFV1 -> H.264 MP4) are planned in Phases 3 and 5.
