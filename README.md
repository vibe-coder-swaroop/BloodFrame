# blood-video-engine

Code-to-video engine written in [Blood](https://github.com/anomalyco/blood) (`v0.0.25+`), designed as a deterministic, native, zero-FFI alternative to Remotion.

See [BUILD_PLAN.md](BUILD_PLAN.md) for the complete architecture, reference analysis (Remotion & [lemo-opuscar](https://github.com/lemomo-ai/lemo-opuscar)), Blood standard package roadmap, and FFmpeg-free export strategy. See [CONTEXT.md](CONTEXT.md) for a compact technical summary.

## Features (`v0.4.0`)

- **Pure, deterministic frame graph:** `render_scene_at_ns(cfg, tb, assets, t_ns, mut canvas)` declares no services (`needs {}`) or errors (`fails {}`). Assets and `.cube` LUTs preload once in `main` before rendering begins.
- **Powered by Blood's pure standard packages (`caps: []`, zero FFI):**
  - `pkg/motion` — closed-form designer spring tokens (`pop`, `morph`, `glide`, `snap`, `settle`, `reflow`, `drift`, `swift`, `camera`, etc.) and analytic ease curves (`whip`, `glide`, `crisp`, `exit`, `snap`).
  - `pkg/timeline` — canonical rational frame rates (`24/1`, `30/1`, `60/1`, `24000/1001`, `30000/1001`, `60000/1001`) and Hann-weighted shutter blur (`shutter_samples: 1..=16`).
  - `pkg/image` — decodes & Lanczos3-resizes PNG, JPEG, WebP, GIF, BMP, QOI, and PPM layers (`contain`, `cover`, `stretch`), plus bit-exact `image.diff` regression testing.
  - `pkg/svg` — pure-Blood analytic anti-aliased SVG 1.1 rasterizer (e.g., `assets/logo.svg`, vector icons, pre-rendered multilingual/emoji overlays).
  - `pkg/color` — CSS hex (`#e63946`), `oklch(...)`, `rgb(...)`, and named colors; optional linear-light alpha blending (`linear_blend: true`); tetrahedral Adobe `.cube` 3D LUT grading (`assets/look.cube`).
- **Unified `world -> screen` camera rig (`camera.blood`):** Animate camera `pan`/`zoom`/`push`/`pull` via `"camera"` layers while locking HUD layers (`lower_third`, `typewriter`) via `"screen_space": true`.
- **Full declarative layer timeline (`video.json`):** `camera`, `sliding_card`, `circle_pulse`, `lower_third`, `bar_chart`, `image`, `svg`, `iris`, `dissolve`, `flash`, `line_wipe`, `curtain`, `typewriter`, `text`, and `rect`.
- **CLI inspection & QA:** `--config`, `--info`, `--frame N`, `--range A:B[:STEP]` for contact sheets, and `--readcheck` (`letters / 15 + 1.5s` hold-duration verification).
- **Zero temp file streaming:** Streams raw RGB24 straight to stdout; `render.sh` reads dimensions and rational fps from `--info` and is the single FFmpeg boundary.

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
./engine-bin --range 6:260:44 | ffmpeg -y -loglevel error \
  -f rawvideo -pix_fmt rgb24 -s 960x540 -i - \
  -vf "scale=480:270,tile=3x2" -frames:v 1 out/sheet.png
```

## Module Layout

| File | Responsibility |
| --- | --- |
| `package.blood` / `package.lock` | Package manifest (`engine` `0.4.0`) locking `motion`, `timeline`, `color`, `image`, `svg` (`xml`) |
| `font.blood` | 5×7 ASCII bitmap font (incl. `+`, `&`, `=`, `()`), UTF-8-safe `prefix_chars`, `text_width` |
| `color_util.blood` | CSS hex/OKLCH/rgb/named parsing & tetrahedral `.cube` 3D LUT grading via `pkg/color` |
| `camera.blood` | Unified `world -> screen` `Camera` transform |
| `assets.blood` | Startup preloader for `image`, `svg`, and `.cube` LUT files |
| `canvas.blood` | RGB24/RGBA alpha-blended & linear-light canvas, SDF shapes, `blit_rgba`, `fill_iris_mask`, `canvas_tint` |
| `schema.blood` | `@derive(std.Json)` config & layer schema with CSS color overrides & validation |
| `scene.blood` | Pure scene renderer with camera projection, transitions, Hann shutter blur, and LUT grade |
| `readcheck.blood` | On-screen text readability hold-time checker |
| `main.blood` | Zero-FFI CLI wrapper (`--config`, `--info`, `--frame`, `--range`, `--readcheck`) |
| `engine_tests.blood` | 12 unit tests including bit-exact `image.diff` determinism check |
| `assets/` | Original demo emblem (`logo.svg`) and subtle 3D LUT (`look.cube`) |
| `render.sh` | Single FFmpeg boundary querying `--info` dynamically |

## Current Limits

- Built-in bitmap font covers uppercase ASCII, digits, and basic punctuation. Blood `v0.0.25` does not yet ship a pure-Blood TrueType/HarfBuzz shaper; render Hindi/Devanagari or emoji via transparent `svg` or `png` layers for now.
- Silent video output until Phase 3 (`pkg/audio` synthesis, WAV mixing, `.srt` captions, and LUFS checks).
- External FFmpeg is still used in `render.sh` until Phase 5 native exporters (GIF → MJPEG AVI → FFV1 → MP4).
