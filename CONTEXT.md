# `blood-video-engine` — Project Context (`v0.8.0`)

Pure-Blood (`v0.0.25`) deterministic programmatic video engine with zero C FFI inside the Blood package.

## Modules
- `tracks.blood`: `PropertyTrack`, `ColorTrack`, `LayerTrackState`, `eval_layer_tracks`, `resolve_anchor_xy`, `format_counter_value`.
- `layer_fx.blood`: `random_seeded`, `noise_2d`, `apply_box_blur`, `apply_layer_filters`, `composite_offscreen` (blend modes/clip/mask), `build_shape_svg`, `draw_noise_bg`, `draw_gradient_rect`.
- `remotion_sdk.blood`: `CodeComposition`, `CompositionRegistry`, `sdk_sequence`, `sdk_series`, `sdk_loop`, `sdk_freeze`, `sdk_shape`, `sdk_counter`, `sdk_gradient_rect`, `sdk_prop_track`, `sdk_color_track`, `engine_schema_json`.
- `interpolation.blood`: `interpolate_range`, `interp`, `interpolate_colors`, `lerp_rgb_linear`, `spring_custom`, `monotone_sample`, `beat_to_s`, `bar_beat_to_ns`, `nearest_beat_error_ms`, `check_cue_sync`.
- `post_fx.blood`: `apply_color_grade`, `apply_duotone`, `apply_chromatic_aberration`, `apply_halftone`, `apply_scanlines`, `apply_grid_overlay`, `apply_letterbox`.
- `props.blood`: `PropEntry`, `parse_props_json` (flat JSON object or `PropEntry[]`), `apply_template`, `merge_props`, `apply_props_to_config`.
- `styles.blood`: 24 original built-in style presets across 7 categories (`modern`, `graphic`, `diagram`, `board`, `print`, `craft`, `retro`), `StyleRegistry`, `CustomStyleDef`, fluent builders, and `styles/<slug>/style.json` pack templates.
- `vector_font.blood`: pure-Blood procedural SVG/Bézier vector fonts (`pkg/svg`).
- `animations.blood`: `AnimPose`, `Keyframe`, `CustomAnimDef`, `CodeAnim`, `AnimRegistry`, `eval_named_ease` (`bezier(...)`, `elastic`, `bounce`, `back_out`, etc.), repeat/yoyo.
- `custom_defs.blood`: code-level user style (`aurora_gold`), vector font (`geo_brand`), code animations (`orbit_bounce`, `remotion_curve`), keyframe animation (`hero_slam`).
- `camera.blood`: unified `world -> screen` camera with parallax depth and deterministic impact shake.
- `canvas.blood`: anti-aliased SDF RGB24/RGBA primitives, `fill_clock_wipe`, `blit_rgba_flip`, vignette, grain.
- `schema.blood`: declarative `Config`, `Layer` (series, trim_before, looped, freeze_frame, playback_rate, reverse, parallax, custom spring, color ramp, flip), `CompositionPreset`, `OutputConfig`, `CaptionStyle`, `SilenceWindow`, `VideoMeta`.
- `captions.blood`: `.srt` parse/format, styled burned-in pills (`top|middle|bottom`, letterbox-aware), `subtitles_<lang>.srt`.
- `audio_mix.blood` & `cues.blood`: 0 ms cue emitter, WAV trim/speed/loop/fade/J-L-cut `lead_ms`, bed ducking, silence windows, `-14.0 LUFS` mastering, RMS envelope.
- `scene.blood`, `text_manifest.blood`, `readcheck.blood`, `assets.blood`, `color_util.blood`, `font.blood`, `main.blood`.
- External boundaries: `tools/text_bridge.c` (Pango/HarfBuzz/Cairo/Fontconfig) and `render.sh` (sole `ffmpeg` invocation).
