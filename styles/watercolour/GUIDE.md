# Watercolour

Original soft pigment-wash painting style pack for `blood-video-engine`.

- **Family**: Painting (Release Wave 4)
- **Look & Materials**: Cold-press paper grain overlaid with drifting procedural watercolor washes (`aurora_bg` + `noise_bg`), desaturated pigment tones, gentle paper-light `bloom`, and soft serif typography.
- **Colour**: Warm rag paper `#f7f3ea`, slate teal `#4b7b8c`, blush clay `#c46d5e`, moss `#c9d4b5`, ink `#283034`.
- **Type**: Italic `Bitstream Charter` with airy margins and gentle `fade` reveals.
- **Motion & Camera**: Slow, unhurried glides and long cross-dissolves.
- **Sound**: Ambient soft harmonic pad (`-27 dB`).
- **Signature Moves**: Soft glowing translucent pigment orbs, blurred watercolor wash noise layer, feather-light jittered brush underlines.
- **Pitfalls**: Avoid sharp neon edges, high contrast, or harsh geometric borders.
- **Engine Pieces**: `aurora_bg`, `bloom: 0.22`, `grain: 0.032`, `saturation: 0.88`, `sketch_stroke`.
- **Variations**: Strip color entirely (`saturation: 0.0`) for sumi-e `ink_wash` landscapes.

```bash
bash render.sh out/watercolour.mp4 styles/watercolour/demo.json
```
