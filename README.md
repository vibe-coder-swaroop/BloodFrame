# blood-video-engine (`v0.11.0`)

A deterministic, zero-FFI pure **Blood** programmatic video & motion-graphics engine with **100 original style packs across 15 categories (`styles/INDEX.md`)**, **complete Remotion-level customization**, software 3D, Lottie, bilingual captions, spectral audio reactivity, and cinema post-FX:

- **100 Original Style Packs (`v0.11.0`, [`styles/INDEX.md`](styles/INDEX.md))**: `styles/<slug>/{style.json,GUIDE.md,demo.json}` covering Screens & UI, Data & Maps, Line Diagrams, Games, Light & Lines, Graphic & Type, Sketch & Board, Print, Film & Tape, Edit & Documentary, Cartoons, Traditional Crafts, Painting, Instruments, and 3D & Miniature — 100% original MIT-licensed guides and 10s demos (zero CC BY-NC text copied). Verified by `scripts/verify_styles.sh` + `styles/hashes.json`.
- **Optical Tilt-Shift Miniature Film (`tilt_shift_film.blood`, `examples/harbor_morning.json`)**: real 2-pass separable optical DoF blur (`apply_tilt_shift`, `tilt_shift_blur`/`tilt_shift_focus`/`tilt_shift_band`) and a 6-shot pure-Blood 3D miniature harbor town renderer (`tilt_shift_city`: buildings, shadows, glowing twilight windows, ferries with V-wakes, 5-car viaduct train, traffic lights, cars/buses, park fountain, lollipop trees, rotating overhead drone).
- **15 Procedural Overlays & Post-FX (`v0.10.0`–`v0.11.0`)**: deterministic hand-drawn `sketch_stroke` (`style_strokes.blood`: jitter, dashes, `draw_on`), ordered 4×4 Bayer `apply_dither`, bright-pass `apply_bloom`, `apply_pixelate`, `frame_step`, and `grid_mode` overlays (`blueprint`, `swiss`, `ruled`, `dots`, `frame`, `brackets`, `terminal`, `pixel`, `circuit`, `transit`, `spreadsheet`, `hatch`, `radar`, `comic`).
- **3D Meshes, Lottie, Video Layers & Spectral Audio (`v0.9.0`)**: pure-Blood `mesh_3d` renderer (`cube`, `pyramid`, `octahedron`, back-face culling, Lambertian shading, wireframe), Lottie JSON subset animation (`lottie`), `ffmpeg` pre-decoded `video` clip layers, 10-band DFT spectral `audio_meter`, word-staggered text reveals (`stagger_mode: "word"`), **WebVTT** (`.vtt`) + **SRT** subtitles with stacked bilingual Hindi/English pill rendering (`text_alt`).
- **Batch, Multi-Aspect, Hashes, Preview & Templates (`v0.9.0`)**: `render`/`still`/`list` subcommands, `--csv` batch rendering, `--multi-aspect` (`16:9` + `9:16` + `1:1`), `--hashes` FNV-1a determinism reports, `--preview` self-contained HTML5 frame-scrubber, and ready-to-use `templates/` (`quote`, `product_promo`, `lower_third`, `bar_chart`).
- **Universal JSON `tracks` & `color_tracks`**: inline `interpolate()` / `interpolateColors()` on any layer property, custom springs, monotone splines, `z_index`, `anchor`, and nested `sequence`/`group`/`series` `children`.
- **Blend Modes, Masks, Clips & CSS Filters**: `normal`/`multiply`/`screen`/`overlay`/`add`/`darken`/`lighten`, `rect`/`rounded`/`circle` masks, `clip_x/y/w/h`, `filter_blur`, `filter_hue_deg`, `filter_brightness`/`contrast`/`saturate`/`grayscale`/`sepia`/`invert`.
- **Code-Level Remotion SDK & Components**: `CompositionRegistry` (`--code-comp remotion_sdk_demo`), parametric SVG `shape`s, `gradient_rect`, `noise_bg`, rolling Pango `counter`, and karaoke `word_highlight` captions.
- **24 built-in presets + 100 style packs** (`styles/<slug>/style.json`, `--init-style`), all-font/multi-script typography (Pango/HarfBuzz/Cairo), vector fonts (`vector_text`), and audio mastering (`-14 LUFS`, ducking, silence windows, J/L-cut `lead_ms`, BPM `--cuecheck`).
- **Full CLI (`render.sh` & `engine-bin`)**: `render|still|list`, `--schema`, `--code-comp`, `--env-file`, `--props`, `--csv`, `--multi-aspect`, `--hashes`, `--preview`, `--frames`, `--no-overwrite`, `--codec h264|hevc|vp9|prores|gif|png_seq|wav|mp3|aac`, `--still`, `--poster`, `--sheet`, `--strip`.

See [`styles/INDEX.md`](styles/INDEX.md), [`styles/LICENSES.md`](styles/LICENSES.md), [`STYLES_PLAN.md`](STYLES_PLAN.md), [`BUILD_PLAN.md`](BUILD_PLAN.md), [`docs/COMPARISON.md`](docs/COMPARISON.md), [`docs/GUIDE.md`](docs/GUIDE.md), [`CUSTOMIZATION.md`](CUSTOMIZATION.md), and [`CONTEXT.md`](CONTEXT.md).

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
