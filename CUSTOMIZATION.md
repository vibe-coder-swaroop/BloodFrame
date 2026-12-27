# Customization Guide (`blood-video-engine` v0.8.0)

Every customization feature is implemented in **100% original zero-FFI Blood** (with Pango/HarfBuzz/Cairo isolated in `tools/text_bridge.c` and `ffmpeg` isolated in `render.sh`).

---

## 0. Complete Remotion-Level Additions (`v0.8.0`)

- **Universal `tracks` & `color_tracks` on ANY JSON layer** ([`tracks.blood`](tracks.blood)): inline `interpolate()` and `interpolateColors()` over frame numbers with `extrap_left`/`extrap_right` (`clamp`|`extend`|`identity`), easing, and `posterize` for `x`, `y`, `w`, `h`, `scale`, `scale_x`, `scale_y`, `angle_deg`, `opacity`, `radius`, `value`, `thickness`, `stroke_width`, `reveal`, `zoom`, `blur`, `brightness`, `contrast`, `saturate`, `hue_deg`, `color`, `bg`, `border`, and `stroke`.
- **Nested `<Sequence>` / `<Series>` Groups & `z_index`:** recursive `children: [...]` sharing local clock, transform, opacity, clip rectangle (`clip_x`/`clip_y`/`clip_w`/`clip_h`), `mask_shape` (`rect`|`rounded`|`circle`), `blend_mode` (`normal`|`multiply`|`screen`|`overlay`|`add`|`darken`|`lighten`), and CSS filter chain (`filter_blur`, `filter_brightness`, `filter_contrast`, `filter_saturate`, `filter_grayscale`, `filter_sepia`, `filter_invert`, `filter_hue_deg`).
- **Parametric Shapes (`@remotion/shapes` style):** `kind: "shape"` with `circle`, `ellipse`, `triangle`, `diamond`, `star` (`points`, `inner_ratio`), `polygon`, `arrow`, `heart`, `callout`, `rect`, or arbitrary inline `svg_path`!
- **Animated Components:** `gradient_rect`, procedural `noise_bg` (`noise_2d` + `random_seeded`), crisp Pango-rendered rolling `counter` (`from_val`, `to_val`, `prefix`, `suffix`, `decimals`), and karaoke word-by-word highlight captions (`caption_style.word_highlight: true`, `active_color_hex`).
- **Pure-Blood Remotion SDK ([`remotion_sdk.blood`](remotion_sdk.blood)):** `sdk_sequence`, `sdk_series`, `sdk_loop`, `sdk_freeze`, `sdk_shape`, `sdk_counter`, `sdk_gradient_rect`, `sdk_prop_track`, `sdk_color_track`, and `CompositionRegistry` (`--code-comp remotion_sdk_demo`).
- **CLI Parity:** `--schema`, `--code-comp ID`, `--env-file FILE`, `--frames 30-90` or `--frames 0,30,60`, `--no-overwrite`, and audio-only `--codec wav | mp3 | aac`.

---

## 1. Style System — 24 Built-In Presets + Custom Style Packs

List all presets (grouped by category) and custom styles:
```bash
./engine-bin --list-styles
```

| Category | Built-in Presets |
|---|---|
| `modern` | `keynote`, `glass`, `minimal`, `sunset`, `festive` |
| `graphic` | `editorial`, `swiss_motion`, `bauhaus`, `art_deco`, `spy_titles` |
| `diagram` | `blueprint`, `pen_plotter`, `hologram` |
| `board` | `whiteboard`, `chalkboard` |
| `print` | `risograph`, `halftone`, `woodcut` |
| `craft` | `ink_wash`, `ukiyoe`, `stained_glass` |
| `retro` | `neon`, `ascii_crt`, `silent_film` |

**Scaffold a reusable style pack** (`styles/<slug>/style.json` + `STYLE.md`):
```bash
./engine-bin --init-style my_brand
bash render.sh out/brand.mp4 video.json --style my_brand
```

Override colors, fonts, grid overlays, or FX inline via `custom_styles`, `style_file`, or `styles/<slug>/style.json`. In Blood code, edit `register_user_styles` in [`custom_defs.blood`](custom_defs.blood) using `named_style_from_base`, `style_with_palette`, `style_with_orbs`, `style_with_glass`, `style_with_fonts`, `style_with_mono_font`, `style_with_grid`, `style_with_fx`, and `style_with_post_fx`.

---

## 2. Custom Fonts (TTF/OTF Files + Code-Level Vector Fonts)

- **System & `fonts/` directory:** Any installed font (Inter, Bitstream Charter, Noto Sans Devanagari, Arabic, CJK, Color Emoji) or `.ttf/.otf/.ttc` dropped in `fonts/`.
- **JSON `custom_fonts`:** Point directly at any `.ttf`/`.otf` path:
  ```json
  "custom_fonts": [{ "name": "BrandDisplay", "src": "fonts/BrandDisplay.ttf", "weight": 700 }]
  ```
- **Code-level procedural SVG/Bézier fonts:** Define glyph paths in `register_user_fonts` (`custom_defs.blood`) and render via `{ "kind": "vector_text", "font": "geo_brand", "title": "BLOOD V0.7" }`.

---

## 3. Interpolation, Springs & Custom Animations

- **Multi-point `interpolate_range(x, in_range, out_range, extrap_left, extrap_right, ease, posterize)`** (`clamp` | `extend` | `identity` + frame posterization).
- **`interpolate_colors(x, in_range, colors, ease, posterize)`** (linear-light RGB ramps). Also available declaratively on layers via `color_hex` + `color_to_hex`.
- **`spring_custom(t_s, mass, stiffness, damping, overshoot_clamping, duration_s, reverse, delay_s)`**. Override on any JSON layer via `spring_mass`, `spring_stiffness`, `spring_damping`, `spring_clamp`, `delay_frames`.
- **`monotone_sample(t, xs, ys)`** (Fritsch–Carlson monotone cubic spline with zero unwanted overshoot).
- **Easing curves:** `linear`, `ease_in`, `ease_out`, `ease_in_out`, `back_out`, `elastic`, `bounce`, `spring`, `whip`, `glide`, `snap`, `crisp`, `exit`, `bezier(x1,y1,x2,y2)`.
- **Code-level animations:** Register `fn(f64, f64) -> AnimPose` functions (`orbit_bounce`, `remotion_curve`) or keyframe builders (`hero_slam`) in `custom_defs.blood`.
- **JSON `custom_animations`:** Define reusable `keys` arrays with `duration_s`, `repeat`, and `yoyo`.

---

## 4. Sequencing, Time Remapping & Transitions

Per-layer timeline controls:
- `series: true` + `series_offset` (auto-chains right after previous layer; negative offset creates overlapping transitions).
- `trim_before`, `looped` + `loop_frames`, `freeze_frame`, `playback_rate`, `reverse`, `delay_frames`, `hidden`.
- `animate_on_twos: true` or `posterize_frames: N` (stepped hand-drawn cadence while keeping camera smooth every frame).
- `parallax: 0.25..1.5` (depth multiplier on camera pan/zoom/shake).
- `flip_x`, `flip_y` on `image` and `svg` layers.
- Camera `shake_amp` and `shake_freq` on `"camera"` layers.

Built-in transitions: `iris`, `dissolve`, `flash`, `line_wipe`, `curtain`, `clock_wipe`, `slide_wipe` (`direction`: `left|right|up|down`), `dip_to_color`, `light_leak`.

---

## 5. Compositions, Template Props & Content Overrides

Define multiple output presets inside one config:
```bash
./engine-bin --config examples/customization_showcase.json --list-compositions
bash render.sh out/bp.mp4 examples/customization_showcase.json --composition blueprint_hd
```

Replace `{{key}}` tokens across titles, subtitles, sources, styles, colors, bar labels, and captions from either inline `props` or an external flat JSON file:
```bash
bash render.sh out/alt.mp4 examples/customization_showcase.json --props examples/content_alt.json
```

---

## 6. Post-FX Stack & Structural Overlays

Global `Config` or per-style defaults:
- Color grading: `exposure`, `contrast`, `saturation`, `temperature`, `sepia`, `grayscale`, `invert_colors`, `duotone_dark_hex`/`duotone_light_hex`/`duotone_strength`, plus 3D `.cube` LUT (`lut_path`, `lut_strength`).
- Textures & optical effects: `halftone`, `halftone_cell`, `scanlines`, `chromatic`, `vignette`, `grain`, `letterbox`.
- Grid overlays: `grid_mode` (`blueprint`, `swiss`, `ruled`, `dots`, `frame`).

---

## 7. Audio, BPM Sync, Captions & Credits

- `AudioTrack` controls: `start_ms`, `lead_ms` (J-cut/L-cut), `gain_db`, `trim_start_ms`, `trim_end_ms`, `fade_in_ms`, `fade_out_ms`, `playback_rate`, `looped`, `muted`.
- `audio_duck_db`: ducks the procedural studio bed when external WAV/narration tracks are active.
- `audio_silences`: explicit dramatic silence spans (`start_ms`, `end_ms`) with smooth 25 ms ramps.
- `bpm`, `beats_per_bar`, `hit_points` + `./engine-bin --cuecheck` verifies beat/hit alignment within 65 ms.
- `caption_style`: `font`, `size`, `color_hex`, `accent_hex`, `bg_hex`, `bg_alpha`, `position` (`top`/`middle`/`bottom`), `radius`, `show_progress`, `lang` (emits `subtitles_<lang>.srt` when burned in).
- `meta`: `title`, `author`, `license`, `lang`, `credits` (printed by `--credits`).

---

## 8. Multi-Format Render & Inspection CLI (`render.sh`)

```bash
bash render.sh out/final.mp4 examples/customization_showcase.json --bt709 --poster
bash render.sh out/draft.mp4 examples/customization_showcase.json --scale 0.5 --crf 26 --muted
bash render.sh out/clip.webm examples/customization_showcase.json --codec vp9 --crf 30
bash render.sh out/anim.gif examples/customization_showcase.json --codec gif --scale 0.5
bash render.sh out/frames examples/customization_showcase.json --codec png_seq
bash render.sh out/hero.png examples/customization_showcase.json --still 65
bash render.sh out/sheet.png examples/customization_showcase.json --sheet 4
bash render.sh out/strip.png examples/customization_showcase.json --strip 48:80:4
```
