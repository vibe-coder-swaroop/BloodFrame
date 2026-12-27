# blood-video-engine

Code-to-video engine written in [Blood](https://github.com/anomalyco/blood) (`v0.0.25+`), designed as a deterministic, native, zero-FFI alternative to Remotion.

See [BUILD_PLAN.md](BUILD_PLAN.md) for the complete architecture, reference analysis (Remotion & [lemo-opuscar](https://github.com/lemomo-ai/lemo-opuscar)), Blood standard package roadmap, and FFmpeg-free export strategy. See [CONTEXT.md](CONTEXT.md) for a compact technical summary.

## Features (`v0.3.0`)

- **Pure, deterministic frame graph:** `render_scene_at_ns(cfg, tb, t_ns, mut canvas)` declares no services (`needs {}`) or errors (`fails {}`), so any frame or sub-frame timestamp can render independently in any order.
- **Powered by Blood's `pkg/motion` & `pkg/timeline`:**
  - Closed-form designer spring tokens (`pop`, `morph`, `glide`, `snap`, `settle`, `reflow`, `drift`, `swift`, `camera`, `instant`, `lead`, `trail`) and analytic ease curves (`whip`, `glide`, `crisp`, `exit`, `snap`).
  - Canonical rational frame rates (`30/1`, `24/1`, `60/1`, `24000/1001`, `30000/1001`, `60000/1001`) via `timeline.Timebase`.
  - Optional Hann-weighted temporal motion blur (`shutter_samples: 1..=16`, `shutter_deg: 0..=360`). Keep `shutter_samples: 1` for razor-sharp UI/text graphics; use `4..16` for smooth motion blur.
- **Full declarative layer timeline (`video.json`):** Compose `sliding_card`, `circle_pulse`, `lower_third`, `bar_chart`, `line_wipe`, `curtain`, `typewriter`, `text`, and `rect` layers with arbitrary timings, colors, and dimensions without editing `.blood` code.
- **SDF anti-aliased canvas:** Straight RGBA-over-RGB24 alpha blending, vertical/horizontal linear gradients, rounded rectangles, soft drop shadows, circles, ellipses, and capsule lines.
- **UTF-8-safe bitmap text:** 5×7 uppercase ASCII font with safe codepoint prefix slicing (`prefix_chars`) and non-ASCII skipping.
- **CLI inspection & QA tools:** `--info`, `--frame N`, `--range START:END[:STEP]` for fast contact sheets, and `--readcheck` (`letters / 15 + 1.5s` hold-duration verification).
- **Zero temp file streaming:** Blood streams raw RGB24 frames to stdout; `render.sh` reads dimensions and rational fps from `--info` and is the single FFmpeg boundary.

## Requirements

- [Blood compiler](https://github.com/anomalyco/blood) `0.0.25+` (with Clang 16+)
- `ffmpeg` (temporary encoder boundary in `render.sh`)

## Quick Start

```sh
blood check
blood test
blood lint
bash render.sh                       # renders video.json -> out.mp4
bash render.sh out/demo.mp4          # custom output path
bash render.sh out/alt.mp4 alt.json  # custom output + config

# CLI inspection & QA
./engine-bin --info
./engine-bin --readcheck
./engine-bin --range 15:260:48 | ffmpeg -y -loglevel error \
  -f rawvideo -pix_fmt rgb24 -s 960x540 -i - \
  -vf "scale=480:270,tile=3x2" -frames:v 1 out/sheet.png
```

## Module Layout

| File | Responsibility |
| --- | --- |
| `package.blood` / `package.lock` | Package manifest (`engine` `0.3.0`) locking `motion` and `timeline` |
| `font.blood` | 5×7 bitmap font, UTF-8-safe `prefix_chars`, `text_width` |
| `canvas.blood` | RGB24/RGBA alpha-blended canvas, gradients, SDF rounded rects/shadows/circles/ellipses/lines |
| `schema.blood` | `@derive(std.Json)` config & layer schema, `timeline.Timebase` validation |
| `scene.blood` | Pure `pkg/motion` + `pkg/timeline` scene renderer and Hann shutter blur |
| `readcheck.blood` | On-screen text readability hold-time checker |
| `main.blood` | Thin zero-FFI CLI wrapper (`--config`, `--info`, `--frame`, `--range`, `--readcheck`) |
| `engine_tests.blood` | Unit tests covering springs, easing, SDF primitives, NTSC timebase, blur, and readcheck |
| `render.sh` | Single FFmpeg boundary querying `--info` dynamically |

## Current Limits

- Built-in bitmap font covers uppercase ASCII, digits, and basic punctuation; non-ASCII scripts (e.g., Hindi) and emoji are safely skipped until Phase 2 font shaping.
- Silent video output until Phase 3 (`pkg/audio` mixing & `.srt` captions).
- External FFmpeg is still used in `render.sh` until Phase 5 native exporters (GIF → MJPEG AVI → FFV1 → MP4).
