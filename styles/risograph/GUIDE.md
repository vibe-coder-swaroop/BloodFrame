# Risograph

Original soy-ink stencil print style pack for `blood-video-engine`.

- **Family**: Print (Release Wave 3)
- **Look & Materials**: Warm uncoated cotton stock (`#f7f2e7`) with tactile paper grain, halftone dot screens, slight plate misregistration (`chromatic: 1.6`), and subtle ordered dither.
- **Colour**: Three-drum palette — fluorescent coral `#f0445a`, teal `#00918a`, navy key ink `#1a2a4a`.
- **Type**: Heavy `Inter Display` overprinted across translucent teal/coral bands.
- **Motion & Camera**: Tactile playful motion with gentle bounce and subtle offset strokes.
- **Sound**: Warm analog lo-fi chords and paper-flip cues.
- **Signature Moves**: Halftone dot textures, intentional color-plate offset, slightly jittered print borders.
- **Pitfalls**: Keep the palette restricted to 2–3 ink hues so it genuinely reads as stencil overprint.
- **Engine Pieces**: `halftone: 0.58`, `chromatic: 1.6`, `dither: 0.25`, `grain: 0.036`, `sketch_stroke`.
- **Variations**: Swap drums to indigo + marigold for zine covers or monochrome charcoal + red (`halftone`).

```bash
bash render.sh out/risograph.mp4 styles/risograph/demo.json
```
