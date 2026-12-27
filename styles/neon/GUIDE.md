# Neon

Original electric light-trail style pack for `blood-video-engine`.

- **Family**: Light and lines (Release Wave 2)
- **Look & Materials**: Midnight slate background energized by bright-pass bloom (`0.58`), cyan/magenta halos, chromatic fringing, and luminous vector strokes.
- **Colour**: `#060818` -> `#120624` dark sky, `#00f5d4` cyan neon, `#ff2e97` hot magenta.
- **Type**: Crisp geometric sans/mono with soft glow halos and slide/pop reveals.
- **Motion & Camera**: Energetic spring overshoot, pulsing audio-reactive ribbons and rings, subtle impact shake.
- **Sound**: Wide synth arpeggio bed with punchy beat hits.
- **Signature Moves**: `sketch_stroke` rings drawing on around glowing titles, `wave_ribbon` baselines, strong bright-pass bloom.
- **Pitfalls**: Keep background luminance very low so bloom isolates strictly onto foreground light tubes.
- **Engine Pieces**: `bloom: 0.58`, `chromatic: 1.2`, `wave_ribbon`, `sketch_stroke`, `audio_meter`.
- **Variations**: Add `grid_mode: "blueprint"` for vaporwave perspective grids or lower bloom for clean dark UI.

```bash
bash render.sh out/neon.mp4 styles/neon/demo.json
```
