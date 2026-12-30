# Phase 10 Code Audit (`v0.19.0` → Wave 9)

Read-only audit of remaining **Phase 10 ("smoothest video")** items in [`BUILD_PLAN.md`](../BUILD_PLAN.md) against the current implementation. Every `file:line` reference below reflects repository state at Wave 8 start (before concurrent `arch-scout` tier refactoring).

## Summary Matrix

| Step | Area | Status | Key Gaps Found |
| --- | --- | --- | --- |
| 2 | Exact rational time (24/30/60 fps) | **Mostly clean** | No `dt` accumulation in frame timing; `apply_grain` seeds by frame index instead of `t_ns` |
| 3 | Subpixel motion | **Gap (default paths)** | `blit_image_subpixel` exists but is never called; `scene.blood`, `tracks.blood`, `blit_rgba*`, and `draw_text_sprite` round coords to `i64` |
| 4 | Anti-aliasing | **Mixed** | SDF AA on circles/ellipses/rounded rects/lines/arcs/rotated rects; hard edges on `fill_rect`, `blit_rgba_transform`, and `fill_clock_wipe` |
| 6 | Motion blur (`shutter_*`) | **Partial** | Hann kernel + rational sub-frames work, but accumulation runs in **gamma sRGB** and sample count is fixed (not velocity-scaled) |
| 7 | Moving text | **Gap** | `text_bridge.c` disables hinting properly, but renders 1× integer `size_px` sprites placed at integer `(x, y)` via nearest-neighbor `blit_rgba` |
| 8 | Colour & dithering | **Gap** | `linear_blend` defaults `true` only on `blit_rgba*`/`canvas_tint`; gradients, primitives, blur, offscreen blend, and fade ignore it; no auto anti-banding dither; `render.sh` defaults `bt709=false` |
| 9 | Transitions | **Partial** | `dip_to_color`/`light_leak` use symmetric `sin`, but `dissolve` is one-way, `curtain`/`slide_wipe` use integer `fill_rect`, and `composite_offscreen` blends in gamma sRGB |
| 10 | Sound timing | **Mostly clean** | Cue timeline is `tb.frame_to_ns`-based and envelope aligns per frame; WAV `start_ms + lead_ms` quantizes to integer ms; `render.sh` omits `loudnorm` present in `render_parallel.sh` |
| 11 | Final master preset | **Partial** | `render_parallel.sh` enforces BT.709 TV-range `yuv420p`, `libx264`, `-preset fast`, `-crf 18`, `loudnorm`; `render.sh` defaults `bt709=false`, omits `-preset`, `-video_track_timescale`, and `loudnorm` |

---

## Step-by-Step Findings

### Step 2 — Exact Rational Time (24 / 30 / 60 fps)
- **What is clean:**
  - `config_timebase` (`core/schema.blood:365-367`) constructs a canonical rational `timeline.Timebase.new(cfg.fps_num, cfg.fps_den)?`, instantiated once in `core/main.blood:898`.
  - `render_frame` (`core/scene.blood:1126-1127`) computes `total_ns` and `center_ns` directly from frame index via `tb.frame_to_ns(...)` — zero floating-point `dt` accumulation.
  - `sample_camera` (`core/scene.blood:111-152`) and `render_scene_at_ns` (`core/scene.blood:1028-1089`) evaluate purely from integer `t_ns`.
  - `rational_subsample_ns` (`core/scene.blood:1092-1109`) computes symmetric shutter offsets around `tb.frame_to_ns(frame)`.
- **Minor caveats:**
  - `apply_grain` (`core/canvas.blood:1011-1035`) seeds noise using integer **`frame`** (`frame.wrapping_mul(2654435761)` at `:1024`), not `t_ns`. With `grain=0`, 24/30/60 fps are bit-exact at shared timestamps; with default style grain, noise differs when frame indices differ.
  - `remap_layer_time_ns` (`core/scene.blood:90`) multiplies `eff_raw.to_f64() * rate` and rounds back to `u64` (exact for normal durations since `f64` holds 53 bits ≈ 104 days in ns).
  - `draw_layer` (`core/scene.blood:992`) converts `local_ns` to `f64` `local_frame` via `tb.frame_step_ns()`, and captions (`core/scene.blood:1083`) truncate `t_ns / timeline.NS_PER_MS` to integer milliseconds.

### Step 3 — Subpixel Motion
- **Unused helper:** `sample_rgb_bilinear` (`core/canvas.blood:1207-1239`) and `blit_image_subpixel` (`core/canvas.blood:1243-1293`) exist, but `blit_image_subpixel` is **never called** from `core/scene.blood`, accepts only RGB24 (not RGBA), and always calls gamma-space `blend_pixel_pd` (`core/canvas.blood:1290`).
- **Integer-rounded default draw paths:**
  - `resolve_anchor_xy` (`core/tracks.blood:150-158`) returns `(i64, i64)`, snapping anchored layers (`rect`, `gradient_rect`, `shape`, `video`) to whole pixels before draw.
  - `core/canvas.blood`: `fill_rect` (`:217`), `fill_rounded_rect` (`:252`), `fill_drop_shadow` (`:287`), `draw_text` (`:427`), `blit_rgba` (`:535-543`), `stroke_rounded_rect` (`:662`), `fill_glass_card` (`:746`), `blit_rgba_reveal` (`:916-924`), and `blit_rgba_flip` (`:1069-1077`) all take integer `i64` position/size parameters.
  - `blit_rgba` (`:568, :571`), `blit_rgba_reveal` (`:961, :964`), `blit_rgba_flip` (`:1110, :1114`), and `blit_rgba_transform` (`:1189-1190`) all sample source texels with **nearest-neighbor `std.f64.floor`**. `blit_rgba_transform` also delegates `|angle_deg| < 0.05` straight to integer `blit_rgba_flip` (`:1149-1154`).
  - `core/scene.blood` rounds coordinates to `i64` in: `vector_text` (`:262-273`), `badge` (`:284, :295`), `glass_card` (`:313-314`), progress bar (`:445-448, :456`), `image`/`svg` (`:470-475`), `audio_meter` (`:500-502`), `lower_third` (`:513-522`), `bar_chart` (`:540-543, :567`), `rich_text`/`typewriter`/`text` (`:677-678`), `rect` (`:749-764`, note `fill_rotated_rect` even passes `rx.to_f64() + rw_f * 0.5`), `gradient_rect` (`:771-782`), `counter` (`:857-865`), and `video` (`:915-922`).
  - `core/text_manifest.blood`: `draw_text_sprite` (`:478-520`) takes integer `x, y: i64` and rounds `dw`, `dh`, `draw_x`, `draw_y` (`:507-512`).
- **Already float-positioned primitives:** `fill_circle` (`core/canvas.blood:325`), `fill_ellipse` (`:354`), `stroke_line` (`:384`), `fill_glow_orb` (`:708`), `fill_rotated_rect` (`:769`), `stroke_arc` (`:816`), and `fill_wave_ribbon` (`:881`).

### Step 4 — Anti-Aliasing
- **Coverage AA present:** `aa_coverage` (`core/canvas.blood:165-168`) gives 1-px linear SDF ramp (`clamp(0.5 - dist, 0.0, 1.0)`) for `fill_rounded_rect` (`:278`), `fill_circle` (`:345`), `fill_ellipse` (`:375`), `stroke_line` (`:418`), `fill_iris_mask` (`:600`), `stroke_rounded_rect` (`:699`), `fill_rotated_rect` (`:807`), `stroke_arc` (`:872`), `fill_wave_ribbon` (`:906`), `draw_gradient_rect` (`core/layer_fx.blood:684`), and offscreen `circle`/`rounded` masks (`core/layer_fx.blood:360-371`).
- **Hard / inconsistent edges:**
  - `fill_rect` (`core/canvas.blood:217-238`) has hard integer bounds with zero edge coverage AA (affects `curtain` `:620-626`, `slide_wipe` `:634-656`, and bitmap `draw_text` `:445`).
  - `blit_rgba_transform` (`core/canvas.blood:1184-1186`) hard-clips rotated bounds (`if ru < 0.0 || ru >= 1.0 || rv < 0.0 || rv >= 1.0 { continue }`) and uses nearest-neighbor sampling — causing stair-step crawl on slowly rotating `shape`/`video` layers.
  - `fill_ellipse` (`core/canvas.blood:374`) multiplies normalized distance by `min_r`, slightly over-softening edges along the major axis.
  - `fill_clock_wipe` (`core/canvas.blood:1057-1058`) uses a fixed angular feather (`±0.04 rad`), making the wipe razor-sharp near center and wide/blurry at screen corners.

### Step 6 — Motion Blur (`shutter_samples` / `shutter_deg`)
- **What works:** `render_frame` (`core/scene.blood:1128-1192`) evaluates `timeline.shutter_weight(timeline.ShutterKernel.Hann, k, samples_refined)` (`:1143`) over symmetric sub-frame timestamps from `rational_subsample_ns` (`:1092-1109`). `--quality draft|standard|high` sets `shutter_samples` to `1 / 3 / 5` (`core/main.blood:798-808`).
- **Gaps:**
  - **Gamma-space accumulation:** `render_frame` accumulates raw sRGB `u8` values (`spx[i].to_f64() * w` at `core/scene.blood:1153-1161, :1189`) instead of linear light, even when `cfg.linear_blend` is `true` — causing dark fringes on high-contrast moving edges.
  - **Fixed sample count:** no velocity-scaled adaptive sample count; static frames still render `N` identical sub-frames while very fast camera pans can ghost at `N=3` or `5`.
  - Default `Config.shutter_samples` is `1` (`core/schema.blood:246`).

### Step 7 — Moving Text
- **What is right in `tools/text_bridge.c`:** Lines `:229-231` already configure `CAIRO_ANTIALIAS_GRAY`, `CAIRO_HINT_STYLE_NONE`, and `CAIRO_HINT_METRICS_OFF` — ideal for flicker-free moving glyphs.
- **Gaps:**
  - **No supersampling on zoom/scale:** `TextJobSpec.size_px` (`core/text_manifest.blood:35`) is integer `u64` and `tools/text_bridge.c:247` rasterizes at exact `1×` `j->size * PANGO_SCALE`. Any zoom or `pose.scale` anim stretches/shrinks a 1× bitmap.
  - **Integer placement + nearest-neighbor blit:** `draw_text_sprite` (`core/text_manifest.blood:478-520`) takes `x, y: i64`, rounds `dw`, `dh`, `draw_x`, `draw_y` (`:507-512`), and calls nearest-neighbor `blit_rgba` / `blit_rgba_reveal` (`:515, :517`). This causes stepping and glyph shimmer during slow pans/zooms.

### Step 8 — Colour, Linear-Light Blending & Gradient Dithering
- **Defaults:** `Config.linear_blend` defaults to `true` (`core/schema.blood:250`).
- **Inconsistent `linear_blend` wiring:**
  - Only `blit_rgba*` (`core/canvas.blood:577, 971, 1120, 1196`) and `canvas_tint` (`:621`) check `linear_light` and call `blend_pixel_pd_linear` (`:494-532`).
  - **Gamma-only paths ignoring `cfg.linear_blend`:** `fill_gradient` (`:183-199`), `fill_rect` (`:235`), `fill_rounded_rect` (`:280`), `fill_drop_shadow` (`:318`), `fill_circle` (`:347`), `fill_ellipse` (`:377`), `stroke_line` (`:420`), `canvas_fade` (`:454-469`), `fill_iris_mask` (`:603`), `stroke_rounded_rect` (`:701`), `fill_glow_orb` (`:739`), `fill_rotated_rect` (`:809`), `stroke_arc` (`:874`), `fill_wave_ribbon` (`:908`), `apply_vignette` (`:1002-1004`), `fill_clock_wipe` (`:1061`), `apply_box_blur` (`core/layer_fx.blood:103-147`), `composite_row_band_rgba` (`core/layer_fx.blood:376-435`), and `draw_gradient_rect` (`core/layer_fx.blood:688`, even though `:687` interpolates stops in linear light).
- **No automatic gradient dithering:** `fill_gradient` (`core/canvas.blood:183-199`) and `draw_gradient_rect` (`core/layer_fx.blood:687`) quantize straight to `u8` with zero ±0.5 LSB TPDF/Bayer dither. `apply_dither` (`core/post_fx.blood:554-575`) is a stylized posterizer (`levels` clamped to `2..32`), not an anti-banding final dither pass.
- **BT.709 tagging default mismatch:** `OutputConfig.bt709` defaults to `false` (`core/schema.blood:239`). `scripts/render_parallel.sh:485-489` always applies BT.709 TV-range tagging; `render.sh:303-310` only applies it when `--bt709` or `cfg.output.bt709` is enabled.

### Step 9 — Transitions & Offscreen Alpha Compositing
- **Symmetric vs one-way:** `dip_to_color` (`core/scene.blood:658-664`) uses `sin²(πu)` and `light_leak` (`:665-673`) uses `sin(πu)` (smooth symmetric entry/exit). `dissolve` (`:600-606`) is a one-way `glide` color wash (not a true dual-clip crossfade), and `flash` (`:607-612`) peaks immediately at `u=0` with `(1-u)²`.
- **Hard-edge wipes:** `curtain` (`:620-627`) and `slide_wipe` (`:634-657`) step integer pixel widths via hard-edged `fill_rect`; `clock_wipe` (`:628-633`) uses fixed angular feather.
- **Offscreen alpha:** `blend_pixel_pd` (`core/canvas.blood:127-162`), `blend_pixel_pd_linear` (`:494-532`), and `composite_row_band_rgba` (`core/layer_fx.blood:379-415`) properly handle straight-alpha Porter-Duff `source-over` when `has_alpha` is true. However:
  - `composite_row_band_rgba` ignores `cfg.linear_blend` (gamma-space blend) and uses an opaque sentinel `(r==0 && g==0 && b==0)` skip (`core/layer_fx.blood:354-357`) when `has_src_alpha` is false, which drops pure-black pixels in opaque offscreen layers.
  - `composite_offscreen` clips to integer `clip_x/y/w/h` (`core/layer_fx.blood:448-452`).
  - `render_frame`'s Hann blur handles alpha weighting properly (`core/scene.blood:1147-1186`) when `has_alpha` is true, though still in gamma sRGB.

### Step 10 — Sound Timing
- **What is clean:**
  - `build_mix` (`core/audio_mix.blood:144-147`) derives buffer length from `tb.frame_to_ns(total_frames(cfg))` at `48_000 Hz`.
  - `collect_cues` (`core/cues.blood:21-22`) places foley cues directly from `tb.frame_to_ns(...)`, and `compute_envelope` (`core/audio_mix.blood:202-238`) integrates RMS/DFT per video frame using `tb.frame_to_ns(n)..tb.frame_to_ns(n+1)`.
- **Minor precision / parity gaps:**
  - `build_mix` (`core/audio_mix.blood:186-190`) sums `start_ms + lead_ms` as integer milliseconds (up to ±0.5 ms = ±24 samples @ 48 kHz; still well within 1 frame = 16.67 ms @ 60 fps).
  - `riser`/`impact` (`core/audio_mix.blood:176-177`) convert `t_ns` to `f64` seconds via `ns_to_s`.
  - `core/audio_mix.blood:145` clamps ultra-short mixes to `>= 100 ms`.
  - `render.sh:368-372` muxes AAC without `loudnorm` (unlike `scripts/render_parallel.sh:617-619`, which applies single-pass `loudnorm=I=-14.0:TP=-1.5:LRA=11` and `-shortest`).

### Step 11 — Final Master Preset
- `scripts/render_parallel.sh:19-20, 485-489, 535-539, 617-619`: enforces `libx264`, `-preset fast`, `-crf 18`, `yuv420p`, TV-range BT.709 `setparams`, `-video_track_timescale 90000`, `-movflags +faststart`, and `loudnorm` AAC 192 kbps.
- `render.sh:302-310, 329-333, 368-372`: defaults `bt709=false` (`core/schema.blood:239`), `crf=19`, omits explicit `-preset` and `-video_track_timescale 90000`, omits `loudnorm`, and defaults `encode_grain=0` (leaving smooth dark gradients exposed to H.264 banding unless grain/dither is requested).
- Note: `core/main.blood:798-808` `--quality draft|standard|high` sets `crf` (`26/19/15`) and `shutter_samples` (`1/3/5`), while `render.sh` reads `cfg_crf` from `--info` and `scripts/render_parallel.sh` uses its own `--crf` default (`18`).

---

## Top-5 Minimal Fixes for Wave 9 (Prioritized)

1. **Bilinear RGBA subpixel + rotated edge AA in `core/canvas.blood` (`blit_rgba`, `blit_rgba_flip`, `blit_rgba_reveal`, `blit_rgba_transform`)**
   - Unlocks both **Step 3** (subpixel motion) and **Step 4/7** (rotated image/card AA + smoother scaled text) in one small module.
   - Change `blit_rgba_transform` (`:1131-1203`) to bilinearly sample straight/premultiplied RGBA with 1-px edge coverage AA instead of `floor` + hard `continue`, and remove the `< 0.05°` snap to integer `blit_rgba_flip`. Change `draw_text_sprite` (`core/text_manifest.blood:478-520`) to accept `f64` coords and call the bilinear RGBA blit.
2. **Linear-light Hann shutter blur & `composite_row_band_rgba` (`core/scene.blood:1135-1190`, `core/layer_fx.blood:376-435`)**
   - Eliminates dark motion-blur halos and dark blend fringes (**Steps 6 & 8/9**) using existing `color.from_srgb_u8` / `color.to_srgb_u8` already imported by `core/canvas.blood:485-490`.
   - Gate on `cfg.linear_blend` (and keep `styles/hashes.json` intact if opting in via a default or updating baselines deliberately).
3. **2× optional supersampling for scaled text sprites (`core/text_manifest.blood:35`, `tools/text_bridge.c:247`)**
   - Stops shimmer on slowly zooming titles/captions (**Step 7**) by rasterizing animated/scaled text jobs at `2×` size and downsampling bilinearly via fix #1 (keep unscaled sprites at `1×` for zero perf cost).
4. **Subtle ±0.5 LSB TPDF/Bayer anti-banding dither + BT.709 default parity (`core/canvas.blood:171-214`, `render.sh:303-333`, `core/schema.blood:239`)**
   - Fixes gradient banding (**Steps 8 & 11**) directly in `fill_gradient` / `draw_gradient_rect` (or a final 1-pass pre-quantization dither), and aligns `render.sh` with `scripts/render_parallel.sh` (BT.709 TV-range tagging, `-preset`, `-video_track_timescale 90000`, `loudnorm`).
5. **Time-based grain seed & velocity-adaptive shutter hint (`core/canvas.blood:1024`, `core/scene.blood:1128-1144`)**
   - Seeding `apply_grain` from quantized `t_ns` makes 24/30/60 fps grain consistent at shared timestamps (**Step 2**), and skipping multi-sample shutter accumulation when `sample_camera` + active layer pose deltas between `sub_ns` endpoints are near zero gives a large 60 fps speedup without losing blur (**Step 6**).
