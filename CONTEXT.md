# `blood-video-engine` — Project Context (`v0.9.0`)

Pure-Blood (`v0.0.25`) deterministic programmatic video engine with zero C FFI inside the Blood package.

## Modules
- `mesh3d.blood`: pure-Blood software 3D triangle renderer (`draw_mesh_3d`: `cube`, `pyramid`, `octahedron`, XYZ rotation, back-face culling, Lambertian shading, painter's depth sort, wireframe).
- `lottie.blood`: Lottie JSON subset parser & vector renderer (`LottieDoc`, `LottieShape`, `LottieKeyframe`, `draw_lottie_doc` supporting `el`/`rc` + animated `p`/`s`/`r`/`o` keyframes).
- `batch.blood`: `parse_csv_rows`, `prop_row_to_json`, `canvas_fnv1a_hash`, `hash_hex16`, `compute_spectrum_bands` (10-band DFT spectral magnitude).
- `tracks.blood`: `PropertyTrack`, `ColorTrack`, `LayerTrackState`, `eval_layer_tracks`, `resolve_anchor_xy`, `format_counter_value`.
- `layer_fx.blood`: `random_seeded`, `noise_2d`, `apply_box_blur`, `apply_layer_filters`, `composite_offscreen` (blend modes/clip/mask), `build_shape_svg`, `draw_noise_bg`, `draw_gradient_rect`.
- `remotion_sdk.blood`: `CodeComposition`, `CompositionRegistry`, `sdk_sequence`, `sdk_series`, `sdk_loop`, `sdk_freeze`, `sdk_shape`, `sdk_counter`, `sdk_gradient_rect`, `sdk_prop_track`, `sdk_color_track`, `engine_schema_json` (`"0.9.0"`).
- `interpolation.blood`: `interpolate_range`, `interp`, `interpolate_colors`, `lerp_rgb_linear`, `spring_custom`, `monotone_sample`, `beat_to_s`, `bar_beat_to_ns`, `nearest_beat_error_ms`, `check_cue_sync`.
- `post_fx.blood`: `apply_color_grade`, `apply_duotone`, `apply_chromatic_aberration`, `apply_halftone`, `apply_scanlines`, `apply_grid_overlay`, `apply_letterbox`.
- `props.blood`: `PropEntry`, `parse_props_json` (flat JSON object or `PropEntry[]`), `apply_template`, `merge_props`, `apply_props_to_config`.
- `styles.blood`: 24 original built-in style presets across 7 categories (`modern`, `graphic`, `diagram`, `board`, `print`, `craft`, `retro`), `StyleRegistry`, `CustomStyleDef`, fluent builders, and `styles/<slug>/style.json` pack templates.
- `vector_font.blood`: pure-Blood procedural SVG/Bézier vector fonts (`pkg/svg`).
- `animations.blood`: `AnimPose`, `Keyframe`, `CustomAnimDef`, `CodeAnim`, `AnimRegistry`, `eval_named_ease` (`bezier(...)`, `elastic`, `bounce`, `back_out`, etc.), repeat/yoyo.
- `custom_defs.blood`: code-level user style (`aurora_gold`), vector font (`geo_brand`), code animations (`orbit_bounce`, `remotion_curve`), keyframe animation (`hero_slam`).
- `camera.blood`: unified `world -> screen` camera with parallax depth and deterministic impact shake.
- `canvas.blood`: anti-aliased SDF RGB24/RGBA primitives, `fill_clock_wipe`, `blit_rgba_flip`, `blit_rgba_transform`, vignette, grain.
- `schema.blood`: declarative `Config`, `Layer` (series, trim_before, looped, freeze_frame, playback_rate, reverse, parallax, custom spring, color ramp, flip, `rx_deg`/`ry_deg`/`rz_deg`, `wireframe`, `edge_hex`, `stagger_mode`/`stagger_ms`, `spectrum`, `video_frames`), `CaptionItem.text_alt`, `CompositionPreset`, `OutputConfig`, `CaptionStyle`, `SilenceWindow`, `VideoMeta`.
- `captions.blood`: `.srt` & WebVTT (`.vtt`) parse/format, `parse_subtitles`, styled burned-in pills (`top|middle|bottom`, letterbox-aware, karaoke `word_highlight`, stacked bilingual `text_alt`).
- `audio_mix.blood` & `cues.blood`: 0 ms cue emitter, WAV trim/speed/loop/fade/J-L-cut `lead_ms`, bed ducking, silence windows, `-14.0 LUFS` mastering, RMS envelope + per-frame 10-band DFT `spectrum_at`.
- `scene.blood`, `text_manifest.blood` (word-stagger + bilingual `cap_*_alt`), `readcheck.blood`, `assets.blood` (`LottieStore`, `append_video_frames`), `color_util.blood`, `font.blood`, `main.blood` (`render`/`still`/`list`, `--csv-rows`, `--hashes`, `--vtt`, `--list-videos`, `--video-cache`).
- Ready-to-use templates in `templates/` (`quote.json`, `product_promo.json`, `lower_third.json`, `bar_chart.json`), `assets/sample_lottie.json`, `examples/build_plan_showcase.json`, `examples/batch_demo.csv`.
- External boundaries: `tools/text_bridge.c` (Pango/HarfBuzz/Cairo/Fontconfig) and `render.sh` (sole `ffmpeg` invocation, `--csv`, `--multi-aspect`, `--hashes`, `--preview`).
