# blood-video-engine

Code-to-video engine written in [Blood](https://github.com/anomalyco/blood) (`v0.0.25+`), designed as a deterministic, native, zero-FFI alternative to Remotion.

See [BUILD_PLAN.md](BUILD_PLAN.md) for the complete architecture, reference analysis (Remotion & [lemo-opuscar](https://github.com/lemomo-ai/lemo-opuscar)), Blood standard package roadmap, and FFmpeg-free export strategy. See [CONTEXT.md](CONTEXT.md) for a compact technical summary.

## Features (`v0.5.0`)

- **Pure, deterministic frame graph:** `render_scene_at_ns` declares no services (`needs {}`) or errors (`fails {}`). Assets, LUTs, captions, and the per-frame audio-reactive RMS envelope are prepared once in `main` before rendering begins.
- **Powered by Blood's pure standard packages (zero C FFI):**
  - `pkg/motion` — closed-form designer spring tokens & analytic ease curves.
  - `pkg/timeline` — canonical rational frame rates (`24/1`, `30/1`, `60/1`, `24000/1001`, `30000/1001`, `60000/1001`) and optional Hann-weighted shutter blur (`shutter_samples: 1..=16`).
  - `pkg/image` — decodes & Lanczos3-resizes PNG, JPEG, WebP, GIF, BMP, QOI, and PPM layers, plus bit-exact `image.diff` regression testing.
  - `pkg/svg` — pure-Blood analytic anti-aliased SVG 1.1 rasterizer (`assets/logo.svg`, vector icons, pre-rendered multilingual/emoji overlays).
  - `pkg/color` — CSS hex/OKLCH/rgb/named color parsing, linear-light alpha blending, and tetrahedral Adobe `.cube` 3D LUT grading (`assets/look.cube`).
  - `pkg/audio` & `pkg/audio.sfx` — procedural studio bed & calibrated foley (`whoosh`, `verify_chime`, `cascade_tick`, `key_press`, `proof_stamp`, risers, cinema impacts), WAV track decode/trim/mix, `-14.0 LUFS` / `-1.0 dBTP` mastering, 48 kHz 16-bit PCM WAV export, and BS.1770-4 loudness QA.
- **Unified timeline cues & audio-reactive motion:** `collect_cues` aligns sound hits at 0 ms offset with visual transitions (`--events`), and `compute_envelope` feeds deterministic RMS levels into `"audio_meter"` equalizer bars and `"reactive": true` `circle_pulse` layers.
- **SRT captions & readability QA:** Parse/export standard `.srt` files (`--srt`), burn in styled word-highlighted caption pills, and verify text + subtitle hold times with `--readcheck`.
- **Unified `world -> screen` camera rig (`camera.blood`):** Animate `pan`/`zoom`/`push`/`pull` via `"camera"` layers while pinning HUD layers (`lower_third`, `typewriter`, `audio_meter`) via `"screen_space": true`.
- **Declarative JSON layers (`video.json`):** `camera`, `sliding_card`, `image`, `svg`, `circle_pulse`, `audio_meter`, `lower_third`, `bar_chart`, `iris`, `dissolve`, `flash`, `line_wipe`, `curtain`, `typewriter`, `text`, and `rect`.

## Requirements

- [Blood compiler](https://github.com/anomalyco/blood) `0.0.25+` (with Clang 16+)
- `ffmpeg` (temporary encoder/muxer boundary in `render.sh`)

## Quick Start

```sh
blood check
blood test
blood lint
bash render.sh                       # renders video.json + mastered audio -> out.mp4
bash render.sh out/demo.mp4          # custom output path
bash render.sh out/alt.mp4 alt.json  # custom output + config

# CLI inspection & QA
./engine-bin --info
./engine-bin --events
./engine-bin --audio-qa
./engine-bin --audio out/mix.wav
./engine-bin --srt out/subs.srt
./engine-bin --readcheck
./engine-bin --range 15:255:42 | ffmpeg -y -loglevel error \
  -f rawvideo -pix_fmt rgb24 -s 960x540 -i - \
  -vf "scale=480:270,tile=3x2" -frames:v 1 out/sheet.png
```

## Module Layout

| File | Responsibility |
| --- | --- |
| `package.blood` / `package.lock` | Manifest (`engine` `0.5.0`) locking `motion`, `timeline`, `color`, `image`, `svg` (`xml`), `audio`, `audio.sfx` |
| `font.blood` | 5×7 ASCII bitmap font, UTF-8-safe `prefix_chars`, `text_width` |
| `color_util.blood` | CSS hex/OKLCH/rgb/named parsing & tetrahedral `.cube` 3D LUT grading |
| `camera.blood` | Unified `world -> screen` `Camera` transform |
| `assets.blood` | Startup preloader for `image`, `svg`, and `.cube` LUT files |
| `canvas.blood` | RGB24/RGBA alpha-blended & linear-light canvas, SDF shapes, `blit_rgba`, `fill_iris_mask`, `canvas_tint` |
| `cues.blood` | Unified timeline sound/timing event emitter & JSON serializer |
| `captions.blood` | `.srt` parser/formatter & styled word-highlighted caption pill renderer |
| `audio_mix.blood` | Procedural SFX synthesis, WAV trim/mix, `-14 LUFS` mastering, QA, & RMS envelope extraction |
| `schema.blood` | `@derive(std.Json)` config, audio track, caption, and layer schema |
| `scene.blood` | Pure scene renderer with camera projection, transitions, `audio_meter`, and burned-in captions |
| `readcheck.blood` | On-screen text & subtitle hold-duration checker |
| `main.blood` | Zero-FFI CLI wrapper |
| `engine_tests.blood` | 13 unit tests (incl. `image.diff`, SRT round-trip, audio synthesis/WAV/QA) |
| `assets/` | Demo emblem (`logo.svg`) and subtle 3D LUT (`look.cube`) |
| `render.sh` | Single FFmpeg boundary streaming RGB24 video and muxing Blood-mastered WAV audio |

## Current Limits

- Built-in bitmap font covers uppercase ASCII, digits, and basic punctuation. Blood `v0.0.25` does not yet ship a pure-Blood TrueType/HarfBuzz shaper; use pre-rendered `svg` or transparent `png` overlays for Hindi/Devanagari and emoji.
- External FFmpeg is still used for H.264/AAC encoding/muxing in `render.sh` until Phase 5 native exporters (GIF → MJPEG AVI → FFV1 → MP4).
