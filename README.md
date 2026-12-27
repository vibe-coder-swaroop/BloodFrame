# blood-video-engine

Code-to-video engine written in [Blood](https://github.com/anomalyco/blood) (`v0.0.25+`), designed as a deterministic, native alternative to Remotion.

See [BUILD_PLAN.md](BUILD_PLAN.md) for the complete architecture, reference analysis (Remotion & [lemo-opuscar](https://github.com/lemomo-ai/lemo-opuscar)), Blood standard package roadmap, and FFmpeg-free export strategy. See [CONTEXT.md](CONTEXT.md) for a compact technical summary.

## Features (`v0.2.0`)

- **Pure, deterministic frame graph:** `scene(config, frame)` declares no services (`needs {}`) or errors (`fails {}`), so any frame can be rendered independently in any order.
- **Closed-form spring animation:** `spring_unit` / `spring_value` handle underdamped, critically damped, and overdamped springs with zero carried frame state, alongside Remotion-style `tween()` and smoothstep `ease()`.
- **Timeline & overlapping sequences:** Clips (`SlidingSquare`, `LowerThird`, `BarChart`, `Curtain`) receive their own local frame `n` and can overlap on the timeline.
- **JSON template engine:** Edit `video.json` without recompiling to change titles, lower-third labels/subtitles, durations, accent colors, and bar chart data.
- **Built-in UTF-8-safe bitmap text:** 5×7 uppercase ASCII font with colored text (`text_color`), typewriter reveal (`prefix_chars`), and safe skipping of non-ASCII codepoints (no byte-boundary crashes).
- **Zero temp file streaming:** Blood streams one raw RGB24 frame at a time to stdout; `render.sh` is the single FFmpeg boundary and pipes frames straight to MP4.

## Requirements

- [Blood compiler](https://github.com/anomalyco/blood) `0.0.25+` (with Clang 16+)
- `ffmpeg` (temporary encoder boundary in `render.sh`)

## Quick Start

```sh
blood check
blood test
blood lint
bash render.sh            # writes out.mp4
bash render.sh demo.mp4   # custom output path
```

## `video.json` Schema

```json
{
  "title": "Make videos with code!",
  "label": "BLOOD ENGINE",
  "subtitle": "Pure frame rendering v0.2",
  "intro_frames": 75,
  "chart_frames": 90,
  "outro_frames": 30,
  "accent_r": 230,
  "accent_g": 57,
  "accent_b": 70,
  "bars": [
    { "label": "V1", "value": 30 },
    { "label": "V2", "value": 55 },
    { "label": "V3", "value": 72 },
    { "label": "V4", "value": 96 }
  ]
}
```

## Architecture

```text
video.json
  -> std.json.decode (Config)
  -> timeline(config) -> Vec<Sequence>
  -> scene(config, frame)  [pure: no Fs/Clock/Net]
  -> draw() + fade()       [1 frame in memory]
  -> stdout (raw RGB24)
  -> render.sh -> ffmpeg -> out.mp4 (yuv420p, 640x360, 30 fps)
```

## Current Limits

- Fixed `640x360` at `30 fps` (configurable canvas planned in Phase 1).
- Built-in bitmap font covers ASCII uppercase, digits, and basic punctuation; non-ASCII scripts (e.g., Hindi) and emoji are safely skipped rather than rendered until font shaping lands in Phase 2.
- Silent video output until audio mixing lands in Phase 3.
