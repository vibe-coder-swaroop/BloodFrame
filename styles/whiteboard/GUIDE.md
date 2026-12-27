# Whiteboard

Original hand-drawn marker explainer style pack for `blood-video-engine`.

- **Family**: Sketch and board (Release Wave 2)
- **Look & Materials**: Clean dry-erase dot-grid board with deterministic hand-jittered marker strokes (`stroke_jitter: 2.4`), royal blue and crimson dry-erase inks.
- **Colour**: `#fcfcfa` -> `#f2f4ef` white surface, `#1d4ed8` marker blue, `#dc2626` callout red, `#18181b` charcoal ink.
- **Type**: Friendly `Inter` headings paired with curved red marker underlines and `draw_on` arrows.
- **Motion & Camera**: `animate_on_twos` (`frame_step: 2`) mimics hand-drawn stop-motion sketch cadence; elements draw on sequentially from left to right.
- **Sound**: Subtle marker tap accents and light acoustic bed.
- **Signature Moves**: Hand-drawn boxes + arrows + underlines drawn progressively via `tracks: [{ prop: "draw_on" }]`.
- **Pitfalls**: Keep jitter subtle (`1.6–3.0`); excessive jitter makes diagrams hard to read.
- **Engine Pieces**: `grid_mode: "dots"`, `sketch_stroke` (`jitter`, `draw_on`), `animate_on_twos: true`.
- **Variations**: Flip polarity to deep slate green with chalk dust grain for `chalkboard`.

```bash
bash render.sh out/whiteboard.mp4 styles/whiteboard/demo.json
```
