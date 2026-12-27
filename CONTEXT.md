# `blood-video-engine` — Project Context (`v0.11.0`)

Pure-Blood (`v0.0.25`) deterministic programmatic video engine with zero C FFI inside the Blood package.

## Modules
- `tilt_shift_film.blood`: pure-Blood 3D/isometric Tilt-Shift Miniature coastal town film renderer (`draw_tilt_shift_city`: 6 camera shots, depth-sorted buildings, twilight windows, cast shadows, ferries with wakes, 5-car viaduct train, traffic lights, cars/buses, park fountain, trees, cloud shadows).
- `style_strokes.blood`: deterministic hand-drawn stroke engine (`draw_styled_polyline`, `draw_sketch_line`, `draw_sketch_rect`, `draw_sketch_circle`, `draw_sketch_arrow`, `draw_sketch_underline` with `wrapping_mul` jitter, dash/gap, and `draw_on`).
- `mesh3d.blood`: pure-Blood software 3D triangle renderer (`draw_mesh_3d`: `cube`, `pyramid`, `octahedron`, XYZ rotation, back-face culling, Lambertian shading, painter's depth sort, wireframe).
- `lottie.blood`: Lottie JSON subset parser & vector renderer (`LottieDoc`, `LottieShape`, `LottieKeyframe`, `draw_lottie_doc` supporting `el`/`rc` + animated `p`/`s`/`r`/`o` keyframes).
- `batch.blood`: `parse_csv_rows`, `prop_row_to_json`, `canvas_fnv1a_hash`, `hash_hex16`, `compute_spectrum_bands` (10-band DFT spectral magnitude).
- `tracks.blood`: `PropertyTrack`, `ColorTrack`, `LayerTrackState` (incl. `draw_on`), `eval_layer_tracks`, `resolve_anchor_xy`, `format_counter_value`.
- `layer_fx.blood`: `random_seeded`, `noise_2d`, `apply_box_blur`, `apply_layer_filters`, `composite_offscreen` (blend modes/clip/mask), `build_shape_svg`, `draw_noise_bg`, `draw_gradient_rect`.
- `remotion_sdk.blood`: `CodeComposition`, `CompositionRegistry`, `sdk_sequence`, `sdk_series`, `sdk_loop`, `sdk_freeze`, `sdk_shape`, `sdk_counter`, `sdk_gradient_rect`, `sdk_prop_track`, `sdk_color_track`, `engine_schema_json` (`"0.11.0"`).
- `interpolation.blood`: `interpolate_range`, `interp`, `interpolate_colors`, `lerp_rgb_linear`, `spring_custom`, `monotone_sample`, `beat_to_s`, `bar_beat_to_ns`, `nearest_beat_error_ms`, `check_cue_sync`.
- `post_fx.blood`: `apply_color_grade`, `apply_duotone`, `apply_pixelate`, `apply_bloom`, `apply_chromatic_aberration`, `apply_halftone`, `apply_dither` (Bayer 4×4), `apply_scanlines`, `apply_tilt_shift` (2-pass optical DoF blur), `apply_grid_overlay` (`blueprint`, `swiss`, `ruled`, `dots`, `frame`, `brackets`, `terminal`, `pixel`, `circuit`, `transit`, `spreadsheet`, `hatch`, `radar`, `comic`), `apply_letterbox`.
- `props.blood`: `PropEntry`, `parse_props_json`, `apply_template`, `merge_props`, `apply_props_to_config`.
- `styles.blood`: 24 original built-in style presets + `StyleRegistry` + `CustomStyleDef` (`surface`, `transition_default`, `dither`, `bloom`, `pixelate`, `stroke_jitter`, `stroke_dash`, `frame_step`), `--init-style` generating `style.json` + `GUIDE.md` + `demo.json`.
- `styles/`: **100** original MIT-licensed style packs across 15 visual categories (`styles/INDEX.md`), `styles/LICENSES.md`, and `styles/hashes.json` verified dynamically by `scripts/verify_styles.sh`.
- `vector_font.blood`, `animations.blood`, `custom_defs.blood`, `camera.blood`, `canvas.blood`, `schema.blood`, `captions.blood`, `audio_mix.blood`, `cues.blood`, `scene.blood`, `text_manifest.blood`, `readcheck.blood`, `assets.blood`, `color_util.blood`, `font.blood`, `main.blood` (incl. recursive `scale_layer`).
- Ready-to-use templates in `templates/` (`quote.json`, `product_promo.json`, `lower_third.json`, `bar_chart.json`), `assets/sample_lottie.json`, `examples/build_plan_showcase.json`, `examples/batch_demo.csv`.
- External boundaries: `tools/text_bridge.c` (Pango/HarfBuzz/Cairo/Fontconfig) and `render.sh` (sole `ffmpeg` invocation, `--csv`, `--multi-aspect`, `--hashes`, `--preview`).
