# Build plan

Goal: close the gaps in [the Remotion comparison](docs/COMPARISON.md), then add features of our own.

## Rules

1. A frame depends only on frame number and input data.
2. Reuse Blood's `pkg/` libraries before writing our own. They are listed in the Blood repository but **not yet tried in this project**.
3. FFmpeg handles encoding and decoding for now, behind one exporter interface.
4. Every phase ends with tests and a rendered demo.

## Done

- [x] Rectangle renderer, sequences, one tween, fades
- [x] English bitmap font, typewriter title
- [x] JSON settings, frames piped to FFmpeg

## Phase 0: foundation

| Feature | How to build | Done when |
|---|---|---|
| Split code | Modules: core, timeline, render, text, export | Tests still pass |
| Composition | Struct with width, height, fps, duration, layers | Vertical 1080x1920 renders |
| Input checks | Reject zero sizes, short clips, non-ASCII with a clear error | Bad JSON never traps |
| Scene list in JSON | Typed layers, decoded with `std.json` | New video without code edits |
| CLI | `render`, `still`, `list` commands | One frame exports as PNG |

## Phase 1: animation and timeline

| Feature | How to build |
|---|---|
| Spring | Use `pkg/motion` closed-form springs, so any frame can be computed alone |
| Easing and interpolate | `pkg/motion` curves plus multi-point input/output ranges |
| Colour interpolation | `pkg/color`, or blend in linear RGB |
| Sequence, Series, Loop, Freeze | Map the global frame to a local frame |
| Frame timing | `pkg/timeline` rational frame rates, to avoid drift |

## Phase 2: graphics

| Feature | How to build |
|---|---|
| RGBA layers | Source-over alpha blending on a CPU canvas |
| Circles, rounded boxes, lines | Signed distance functions for smooth edges |
| Paths and SVG | Flatten curves, scanline fill; try `pkg/svg` first |
| Transforms | 2D affine matrix per layer |
| Images | `pkg/image` for PNG, JPEG, WebP and resize |
| Transitions | Fade, wipe, slide: blend two rendered scenes |
| Effects | Blur, shadow, glow as passes over a layer |
| Motion blur | Average several sub-frame renders |
| Noise | `pkg/noise` |

## Phase 3: text

| Feature | How to build |
|---|---|
| TrueType fonts | Parse glyph outlines and rasterize them as paths |
| Layout | Wrapping, alignment, auto-fit |
| Hindi and other scripts | Call HarfBuzz through Blood FFI; do not write our own shaper |
| Emoji | Draw as images |
| Text animation | Per letter or word, with stagger |

## Phase 4: media and captions

| Feature | How to build |
|---|---|
| Audio | `pkg/audio` for WAV, trim, volume, mix; FFmpeg for MP3 and AAC |
| Video clips | FFmpeg decodes raw RGBA frames into a layer |
| GIF | `pkg/image` |
| Captions | SRT and VTT parser, word highlighting |
| Transcription | Run whisper.cpp as an external program, import its SRT |
| Audio visuals | FFT from `pkg/audio` drives bars and waves |

## Phase 5: speed and preview

| Feature | How to build |
|---|---|
| Faster drawing | Fill row slices, skip unchanged layers |
| Parallel render | `std.tasks` `par_map` in small batches, written in order |
| Frame cache | Hash of scene data and asset contents (`pkg/cache`) |
| Preview | Local web page with a frame slider (`pkg/http`), reload on change (`pkg/watch`) |
| Studio | Later: desktop window with `pkg/ui` |
| Player | Later: build the core to WebAssembly and draw to a canvas |

## Phase 6: advanced

| Feature | How to build |
|---|---|
| 3D | Small software triangle renderer first; `pkg/gpu` and `pkg/shader` later |
| Lottie | Support a documented subset of the JSON format |
| Rive | Low priority; only if a user needs it |
| Cloud rendering | Split frame ranges across Linux containers, join with FFmpeg |
| Render API | HTTP service with a job queue |

## Phase 7: our own features

- Batch render: one template plus a CSV gives many videos.
- Ready templates: lower third, bar chart, quote, product promo.
- AI scene writer: a prompt produces scene JSON, validated before render.
- Hindi-English captions.
- One video exported in 16:9, 9:16 and 1:1.
- Reproducibility report: frame hashes to detect visual changes.

## Phase 8: replace FFmpeg

Start with PNG sequence, GIF and MJPEG AVI. Then MP4 muxing and a basic H.264 encoder. AAC last. Check codec patent terms before selling.

## Order and risks

Build phases 0 to 3, then audio and captions, then batch templates. That is the first sellable version.

- Blood is pre-alpha: pin version 0.0.25 and upgrade on purpose.
- FFI use (HarfBuzz) needs a test early.
- Choose a license before inviting others to use the code.
