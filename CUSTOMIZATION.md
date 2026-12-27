# Customizing Fonts, Styles & Animations

Every customization in `blood-video-engine` works in **two ways**:
1. **Declarative JSON** (`video.json` or standalone style files — no recompile needed)
2. **Code-level Blood API** ([custom_defs.blood](custom_defs.blood) — full programmable control, pure Blood, zero FFI)

Discover everything registered for a config:
```sh
./engine-bin --config examples/custom_studio.json --list-styles
./engine-bin --config examples/custom_studio.json --list-fonts
./engine-bin --config examples/custom_studio.json --list-anims
./tools/text_bridge --list-fonts fonts   # all installed & fonts/ TTF/OTF families
```

---

## 1. Custom Fonts

### A. Drop-in Font Folder (Zero Config)
Place any `.ttf`, `.otf`, or `.ttc` file inside `fonts/` and set `"font": "Family Name"` on any layer. `tools/text_bridge` loads `fonts/` automatically.

### B. Register Custom Font Files in `video.json`
Load font files from any path on disk:
```json
"custom_fonts": [
  { "name": "MyBrandSans", "src": "/path/to/MyBrandSans-Bold.ttf", "weight": 700, "font_style": "normal" }
]
```
Then use `"font": "MyBrandSans"` on `rich_text`, `lower_third`, `glass_card`, `badge`, `bar_chart`, `line_chart`, or `ring_chart` layers.

### C. Create a Custom Vector Font in Blood Code (`custom_defs.blood`)
Define smooth Bézier/SVG glyphs natively in Blood — rasterized by `pkg/svg` at any resolution with zero external tools:
```blood
pub fn register_user_fonts(mut reg: FontRegistry) {
    let glyphs: Vec<VectorGlyph> = [
        VectorGlyph { ch: 'A', markup: "<path d=\"M6 94 L40 8 L74 94 M19 64 L61 64\"/>", width: 80.0 },
        VectorGlyph { ch: 'O', markup: "<circle cx=\"42\" cy=\"51\" r=\"38\"/>", width: 84.0 },
    ]
    register_vector_font(mut reg, VectorFont { name: "my_font", tracking: 12.0, stroke_width: 9.0, glyphs })
}
```
Render it in `video.json` using `"kind": "vector_text"` and `"font": "my_font"` (supports gradients via `color_hex` + `grad_end_hex` and any custom animation!).

---

## 2. Custom Styles

### A. Reusable Standalone Style File (`style_file`)
See [examples/brand_style.json](examples/brand_style.json):
```json
{
  "style": "brand_emerald",
  "style_file": "examples/brand_style.json"
}
```

### B. Inline `custom_styles` in `video.json`
```json
"custom_styles": [
  {
    "name": "royal_plum",
    "base": "glass",
    "bg_top_hex": "#1e0c2b",
    "bg_bottom_hex": "#0d0919",
    "accent_hex": "#f59e0b",
    "secondary_hex": "#e879f9",
    "font_display": "Bitstream Charter",
    "font_body": "Inter"
  }
]
```

### C. Create a Custom Style in Blood Code (`custom_defs.blood`)
```blood
pub fn register_user_styles(mut reg: StyleRegistry) {
    let s = named_style_from_base("aurora_gold", "glass")
    style_with_palette(mut s, Rgb { r: 8, g: 18, b: 22 }, Rgb { r: 16, g: 12, b: 24 },
        Rgb { r: 245, g: 196, b: 81 }, Rgb { r: 52, g: 211, b: 153 },
        Rgb { r: 254, g: 249, b: 235 }, Rgb { r: 196, g: 210, b: 204 })
    style_with_orbs(mut s, Rgb { r: 16, g: 185, b: 129 }, Rgb { r: 217, g: 119, b: 6 }, Rgb { r: 245, g: 158, b: 11 })
    style_with_glass(mut s, Rgb { r: 255, g: 248, b: 225 }, 22, Rgb { r: 245, g: 196, b: 81 }, 96)
    style_with_fonts(mut s, "Bitstream Charter", "Inter")
    style_with_fx(mut s, 0.30, 0.018, false)
    register_style(mut reg, move s)
}
```
Resolution priority: **code-registered → `style_file` → `custom_styles` → 8 built-in presets → `keynote`**.

---

## 3. Custom Animations

### A. Declarative Keyframe Animations in `video.json`
Supports `linear`, `ease_in`, `ease_out`, `ease_in_out`, `back_out`, `elastic`, `bounce`, `spring`, `whip`, `glide`, `snap`, `crisp`, `exit`, and **`bezier(x1,y1,x2,y2)`**:
```json
"custom_animations": [
  {
    "name": "kinetic_bezier",
    "duration_s": 0.9,
    "repeat": false,
    "yoyo": false,
    "keys": [
      { "t": 0.0, "dx": -60, "dy": 16, "scale": 0.9, "opacity": 0.0, "reveal": 0.0, "ease": "linear" },
      { "t": 0.65, "dx": 8, "dy": -4, "scale": 1.03, "opacity": 1.0, "reveal": 1.0, "ease": "bezier(0.22,1,0.36,1)" },
      { "t": 1.0, "dx": 0, "dy": 0, "scale": 1.0, "opacity": 1.0, "reveal": 1.0, "ease": "ease_out" }
    ]
  }
]
```
Attach `"anim": "kinetic_bezier"` to any `rich_text`, `vector_text`, `glass_card`, `badge`, `svg`, `image`, or `rotated_card` layer.

### B. Pure Blood Function & Builder Animations (`custom_defs.blood`)
```blood
priv fn orbit_bounce_eval(local_s: f64, _dur_s: f64) -> AnimPose {
    let settle = std.f64.clamp(local_s / 0.85, 0.0, 1.0)
    let p = eval_named_ease("back_out", settle)
    let env = 1.0 - settle
    AnimPose {
        dx: std.f64.cos(local_s * 6.5) * 42.0 * env,
        dy: std.f64.sin(local_s * 6.5) * 26.0 * env + std.f64.sin(local_s * 2.6) * 5.0 * settle,
        scale: std.f64.clamp(0.65 + 0.35 * p, 0.3, 1.3),
        angle_deg: std.f64.sin(local_s * 1.4) * 2.5,
        opacity: std.f64.clamp(local_s / 0.28, 0.0, 1.0),
        reveal: 1.0,
    }
}

pub fn register_user_animations(mut reg: AnimRegistry) {
    register_code_anim(mut reg, "orbit_bounce", orbit_bounce_eval)

    let slam = anim_builder("hero_slam", 1.1)
    add_key(mut slam, kf(0.0, 0.0, -70.0, 1.45, -6.0, 0.0, 1.0, "linear"))
    add_key(mut slam, kf(0.42, 0.0, 8.0, 0.94, 1.5, 1.0, 1.0, "ease_in"))
    add_key(mut slam, kf(1.0, 0.0, 0.0, 1.0, 0.0, 1.0, 1.0, "back_out"))
    register_anim(mut reg, move slam)
}
```
Try the full showcase right now:
```sh
bash render.sh out/custom_studio.mp4 examples/custom_studio.json
```
