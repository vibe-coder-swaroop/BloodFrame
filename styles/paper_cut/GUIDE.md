# Paper Cut

Original tactile layered paper-craft style pack for `blood-video-engine`.

- **Family**: Traditional crafts (Release Wave 4)
- **Look & Materials**: Stacked matte construction-paper cutouts with tactile fiber grain, warm kraft shadows, slightly organic edges, and stop-motion `frame_step: 3` (10 fps effective!).
- **Colour**: Warm parchment `#efe5d5`, terracotta `#b8553a`, sage forest `#3d5e50`, ochre `#d9a959`, espresso ink `#2b211a`.
- **Type**: Classic `Bitstream Charter` display serif over crisp layered cards.
- **Motion & Camera**: Charming stop-motion stepping (`frame_step: 3`) with tilted paper cards gently settling into place.
- **Sound**: Soft organic acoustic pluck and paper rustle accents.
- **Signature Moves**: Stacked `rotated_card` paper planes in Z-order, jittered cutout borders, tactile grain.
- **Pitfalls**: Don't use high-speed 30 fps silky motion — `frame_step: 3` is what sells the physical diorama feel.
- **Engine Pieces**: `frame_step: 3`, `grain: 0.036`, `rotated_card`, `sketch_stroke`, `z_index`.
- **Variations**: Cool indigo + ice-white cutouts for winter diorama stories.

```bash
bash render.sh out/paper_cut.mp4 styles/paper_cut/demo.json
```
