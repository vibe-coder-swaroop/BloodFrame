# Project Context: blood-video-engine

> Concise repository context designed for Context7 indexing and AI coding agents.

- **Repository:** `vibe-coder-swaroop/blood-video-engine`
- **Language / Compiler:** Blood (`anomalyco/blood` `v0.0.25+`), zero C FFI, requires Clang 16+ and FFmpeg (temporary external encoder/muxer).
- **Dependencies (`package.lock`):** `motion`, `timeline`, `color`, `image`, `svg` (transitive `xml`), `audio`, `audio.sfx` (all pure Blood, zero C FFI).
- **Goal:** Deterministic, Remotion-alternative code-to-video engine in pure Blood with capability-enforced frame functions, unified audio/video timelines, and an incremental path to a native FFmpeg-free exporter.

## Module Layout (`v0.5.0`)
- `package.blood` / `package.lock` — Manifest (`engine` `0.5.0`, entry `engine.main`).
- `font.blood`, `color_util.blood`, `camera.blood`, `assets.blood`, `canvas.blood` — Font, CSS/OKLCH/LUT color science, `world -> screen` camera, preloaded `image`/`svg`/LUT assets, SDF & linear-light canvas.
- `cues.blood` — `collect_cues`, `cues_to_json` emitting 0 ms synced timeline sound events (`whoosh`, `whoosh_soft`, `whoosh_wide`, `chime`, `tick`, `key`, `stamp`, `riser`, `impact`).
- `captions.blood` — `parse_srt`, `format_srt`, `active_caption`, `draw_caption` (bottom-centered pill with word-level highlight).
- `audio_mix.blood` — `build_mix` (`audio.sfx.Track`, `master_clean(-14.0, -1.0)`, `analyze_qa`), `preload_wavs`, `trim_buffer`, `compute_envelope` (per-frame RMS), `encode_mix_wav`.
- `schema.blood` — `@derive(std.Json)` structs (`Config`, `Layer`, `BarItem`, `AudioTrack`, `CaptionItem`).
- `scene.blood` — Pure `render_scene_at_ns`, `draw_layer` (`camera`, `sliding_card`, `image`, `svg`, `circle_pulse`, `audio_meter`, `lower_third`, `bar_chart`, `iris`, `dissolve`, `flash`, `line_wipe`, `curtain`, `typewriter`, `text`, `rect`), `render_frame`.
- `readcheck.blood` — Validates text layers (`letters / 15 + 1.5s`) and captions (`max(1.8s, letters / 15 + 0.6s)`).
- `main.blood` — Zero-FFI CLI (`--config`, `--info`, `--events`, `--audio OUT.wav`, `--audio-qa`, `--srt OUT.srt`, `--frame N`, `--range A:B[:STEP]`, `--readcheck`, `--help`).
- `engine_tests.blood` — 13 unit tests.
- `render.sh` — Single FFmpeg boundary streaming raw RGB24 video and muxing Blood-synthesized WAV audio (`-c:a aac -b:a 192k`).
- `BUILD_PLAN.md` — Phases 1–3 complete; Phases 4–6 cover structured parallelism & frame caching, native FFmpeg-free exporters (GIF → MJPEG AVI → FFV1 → MP4), and live preview.

## Key Contracts
- `render_scene_at_ns` and `draw_layer` declare no `needs {}` and no `fails {}`.
- `audio_mix.blood` masters audio directly in Blood to `-14.0 LUFS` / `-1.0 dBTP` (independently verified via `ffmpeg -af ebur128`).
- `AudioEnvelope` is precomputed once before rendering frames so audio-reactive layers remain pure and deterministic.
