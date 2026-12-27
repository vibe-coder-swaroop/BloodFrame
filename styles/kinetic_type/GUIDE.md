# Kinetic Type

Original bold poster typography style pack for `blood-video-engine`.

- **Family**: Graphic and type (Release Wave 2)
- **Look & Materials**: High-contrast warm newsprint-white Swiss poster grid with bold vermilion blocks and sharp black neo-grotesk headlines.
- **Colour**: `#f5f4f0` paper, `#111111` ink, `#e63024` vermilion signal block.
- **Type**: Oversized `Inter Display` (`88–116 px`), tight rhythmic word-stagger reveals (`stagger_mode: "word"`).
- **Motion & Camera**: Crisp whip/snap deceleration curves; hard typographic beats alternating every 2–3 seconds.
- **Sound**: Tight rhythmic hits synced to word beats.
- **Signature Moves**: Stacked staggered words, sliding vermilion rule bars, big index numeral behind title.
- **Pitfalls**: Keep sentences short (2–5 words per beat) so viewers catch every word cleanly.
- **Engine Pieces**: `grid_mode: "swiss"`, `stagger_mode: "word"`, `shape`, `curtain`.
- **Variations**: Invert to pure black + acid yellow for night-club event posters.

```bash
bash render.sh out/kinetic_type.mp4 styles/kinetic_type/demo.json
```
