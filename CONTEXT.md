# Project Context: blood-video-engine

> Concise repository context designed for Context7 indexing and AI coding agents.

- **Repository:** `vibe-coder-swaroop/blood-video-engine`
- **Version:** `0.6.0` (Blood `v0.0.25+`, pure zero-FFI core + standalone `tools/text_bridge.c` + `render.sh` FFmpeg boundary).
- **Dependencies (`package.lock`):** `motion`, `timeline`, `color`, `image`, `svg` (`xml`), `audio`, `audio.sfx`.
- **Typography:** `tools/text_bridge.c` (Pango + HarfBuzz + Cairo + Fontconfig) renders any installed font or `fonts/*.ttf|.otf|.ttc` across Latin, Hindi/Devanagari, Arabic RTL, CJK, and Color Emoji with grayscale AA, weights 100–900, italics, gradients, strokes, and soft Gaussian shadows. Falls back to built-in 5x7 font if unavailable.
- **Custom Fonts (`vector_font.blood`, `custom_defs.blood`):** Drop `.ttf`/`.otf`/`.ttc` into `fonts/`, pass `custom_fonts` (`font_file=` in `tools/text_bridge`), OR create pure-Blood code-level SVG/Bezier vector fonts (`VectorFont`, `VectorGlyph`, rendered via `"vector_text"`).
- **Custom Styles (`styles.blood`, `custom_defs.blood`):** 8 built-in presets (`keynote`, `glass`, `editorial`, `neon`, `sunset`, `minimal`, `bauhaus`, `festive`) + reusable `style_file` + inline `custom_styles` + fluent code-level builders (`named_style_from_base`, `style_with_palette`, `style_with_orbs`, `style_with_glass`, `style_with_fonts`, `style_with_fx`, `register_style`). Example code style: `aurora_gold`.
- **Custom Animations (`animations.blood`, `custom_defs.blood`):** 14 built-in presets + JSON `custom_animations` keyframes (`linear`, `ease_in`, `ease_out`, `ease_in_out`, `back_out`, `elastic`, `bounce`, `spring`, `bezier(x1,y1,x2,y2)`, `repeat`, `yoyo`) + code-level `AnimRegistry` supporting stored pure Blood functions (`fn(f64, f64) -> AnimPose`, e.g. `orbit_bounce`) and fluent keyframe builders (`hero_slam`).
- **Examples & Guide:** `video.json`, `examples/editorial.json`, `examples/neon_hindi.json`, `examples/brand_style.json`, `examples/custom_studio.json`, `CUSTOMIZATION.md`.
- **CLI Inspection:** `--list-styles`, `--list-fonts`, `--list-anims`, `--info`, `--events`, `--audio`, `--audio-qa`, `--srt`, `--readcheck`, `--frame`, `--range`.
