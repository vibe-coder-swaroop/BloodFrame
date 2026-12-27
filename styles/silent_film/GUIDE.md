# Silent Film

Original 1920s archival intertitle style pack for `blood-video-engine`.

- **Family**: Film and tape (Release Wave 3)
- **Look & Materials**: Rich warm sepia silver-halide emulsion, heavy optical vignette, lively frame-seeded film grain, and ornate double hairline corner frame.
- **Colour**: Warm charcoal `#120f0c` and cream ivory `#f6ecd4` with aged brass border `#e8d6ae`.
- **Type**: Classic serif (`Bitstream Charter`, italic accents) centered with generous margins.
- **Motion & Camera**: `animate_on_twos` (`frame_step: 2`) mimics early hand-cranked projection; iris open/close transitions frame each act.
- **Sound**: Gentle room tone and restrained vintage piano/chord texture.
- **Signature Moves**: Double-line cinema frame (`grid_mode: "frame"`), `iris` opening/closing wipe, serif intertitle cards.
- **Pitfalls**: Avoid bright neon hues or digital glitch scanlines.
- **Engine Pieces**: `sepia: 0.85`, `grain: 0.068`, `vignette: 0.54`, `grid_mode: "frame"`, `iris`, `animate_on_twos`.
- **Variations**: Set `sepia: 0.0` + `grayscale: 1.0` for crisp silver-gelatin noir.

```bash
bash render.sh out/silent_film.mp4 styles/silent_film/demo.json
```
