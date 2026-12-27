# blood-video-engine (`v0.7.0`)

A deterministic, zero-FFI pure **Blood** programmatic video & motion-graphics engine with full customization inspired by modern timeline/code video workflows:

- **24 original style presets + style packs** (`styles/<slug>/style.json`, `--init-style`), code-level fluent builders, and JSON overrides.
- **All-font & multi-script typography** via Pango/HarfBuzz/Cairo/Fontconfig (`tools/text_bridge.c`) plus pure-Blood procedural SVG/Bézier fonts (`vector_text`).
- **Remotion-grade timing & math**: `interpolate_range`, `interpolate_colors`, `spring_custom`, `monotone_sample`, `series` chaining, `trim_before`, `looped`, `freeze_frame`, `playback_rate`, `reverse`, `compositions`, and `--props` `{{token}}` overrides.
- **Cinema post-FX & audio**: halftone, CRT scanlines, chromatic aberration, color grading, duotone, `.cube` 3D LUTs, structural grids, letterbox bars, `animate_on_twos`, parallax camera shake, J-cut/L-cut `lead_ms`, bed ducking, silence windows, BPM `--cuecheck`, and custom caption styling.
- **Multi-format output (`render.sh`)**: H.264, HEVC, VP9, ProRes, GIF, PNG sequence, `--still`, `--poster`, `--sheet`, `--strip`, `--scale`, `--grain`, `--bt709`.

See [`CUSTOMIZATION.md`](CUSTOMIZATION.md) for the complete reference.

See [BUILD_PLAN.md](BUILD_PLAN.md) for the full architecture and roadmap, [CUSTOMIZATION.md](CUSTOMIZATION.md) to create custom fonts, styles & animations (in JSON or Blood code), and [CONTEXT.md](CONTEXT.md) for a concise summary.

## Features (`v0.6.0`)

- **All fonts, all scripts, zero blocky pixels ([tools/text_bridge.c](tools/text_bridge.c), [text_manifest.blood](text_manifest.blood)):**
  - Powered by **Pango + HarfBuzz + Cairo + Fontconfig** as a clean standalone boundary tool (mirroring `render.sh` for FFmpeg, so the Blood engine itself stays 100% pure zero-FFI!).
  - Supports **every installed system font** (`Inter Display`, `Inter`, `Bitstream Charter`, `Noto Sans Devanagari`, `Lohit Devanagari`, `Noto Mono`, `Noto Serif`, `Noto Color Emoji`, etc.) **plus custom `.ttf`/`.otf`/`.ttc` files dropped into `fonts/`**.
  - Shapes complex scripts natively (**Hindi/Devanagari**, Marathi, Tamil, Bengali, Arabic RTL, CJK) and preserves **full-color Emoji**.
  - Supports weights (`100–900`), italics/oblique, letter-spacing, line-height, word-wrap, multi-line alignment, **linear-gradient text**, **outer strokes**, and **soft Gaussian-approximated drop shadows / neon glows** with grayscale alpha antialiasing (zero LCD color fringes).
  - Animation reveals: `slide_up`, `fade`, `pop`/`bounce`, `wipe_left`, `typewriter` (smooth feathered reveal), `none`.
  - Automatically falls back to the built-in 5×7 font if `tools/text_bridge` isn't available.
- **8 curated visual style presets (`"style"` in `video.json`, [styles.blood](styles.blood)):**
  - `glass` — aurora mesh orbs, frosted glassmorphism cards with specular rims, cyan/pink gradients
  - `keynote` — dark obsidian Apple-style minimal gradient, indigo/crimson/sky glow
  - `editorial` — warm cream paper, `Bitstream Charter` italic serif, terracotta accents, tactile paper grain
  - `neon` — deep cyber slate, cyan/magenta halos, glowing wave ribbons, monospace HUD
  - `sunset` — warm plum→coral→amber gradient mesh, layered waves
  - `minimal` — Swiss daylight studio, crisp charcoal typography, cobalt accent
  - `bauhaus` — primary modernist cream/vermilion/ultramarine/mustard palette
  - `festive` — saffron/gold/maroon festive mesh paired with `Noto Sans Devanagari`
- **Anti-boxy organic primitives & FX ([canvas.blood](canvas.blood)):**
  - Drifting radial glow orbs (`aurora_bg`), organic sine wave ribbons (`wave_ribbon`), deterministic bokeh particle fields (`particles`), frosted glass cards (`glass_card`), pill badges with glowing live dots (`badge`), tilted/rotated cards (`rotated_card`), radial arc/donut progress rings (`ring_chart`), glowing spline/area line charts (`line_chart`), soft rounded bars (`bar_chart`), subtle vignette, and frame-seeded film/paper grain.
- **Audio, captions & QA (retained from `v0.5.0`):**
  - Pure-Blood `pkg/audio` & `pkg/audio.sfx` procedural studio bed + calibrated foley, `-14.0 LUFS` / `-1.0 dBTP` mastering, 48 kHz WAV export, BS.1770-4 loudness QA, `.srt` import/export, frosted burned-in caption pills (now with Hindi & emoji support!), audio-reactive equalizer bars (`audio_meter`), unified `world → screen` camera rig, and Unicode-aware `--readcheck`.

## Requirements

- [Blood compiler](https://github.com/anomalyco/blood) `0.0.25+` (with Clang 16+)
- `ffmpeg` (temporary encoder/muxer boundary in `render.sh`)
- Optional (recommended for rich typography): `libpango1.0-dev`, `libcairo2-dev`, `fonts-inter`, `fonts-noto-core`, `fonts-noto-color-emoji`

## Quick Start

```sh
blood check
blood test
blood lint

# Default 1280x720 glassmorphism showcase (English + Hindi + Emoji + -14 LUFS audio)
bash render.sh out/glass.mp4 video.json

# Try other style showcases:
bash render.sh out/editorial.mp4 examples/editorial.json
bash render.sh out/neon_hindi.mp4 examples/neon_hindi.json
bash render.sh out/custom_studio.mp4 examples/custom_studio.json
./engine-bin --config examples/custom_studio.json --list-styles
./engine-bin --config examples/custom_studio.json --list-fonts
./engine-bin --config examples/custom_studio.json --list-anims
```

Drop any custom `.ttf` / `.otf` / `.ttc` font file into `fonts/` and reference its family name in `"font"` inside `video.json` — `tools/text_bridge` loads it automatically!

## CLI Modes

```sh
./engine-bin --config video.json --info
./engine-bin --config video.json --text-manifest out/m.txt --text-cache out/tc
./engine-bin --config video.json --text-cache out/tc --frame 60 > frame.rgb
./engine-bin --config video.json --text-cache out/tc --range 18:264:44 > strip.rgb
./engine-bin --config video.json --events
./engine-bin --config video.json --audio out/mix.wav
./engine-bin --config video.json --audio-qa
./engine-bin --config video.json --srt out/subs.srt
./engine-bin --config video.json --readcheck
```
