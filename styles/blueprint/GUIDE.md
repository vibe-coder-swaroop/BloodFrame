# Blueprint

Original engineering cyanotype style pack for `blood-video-engine`.

- **Family**: Line diagrams (Release Wave 1)
- **Look & Materials**: Deep Prussian cyanotype surface with subtle dual-scale drafting grid, crisp white-blue technical ink, yellow dimension callouts, and light vignette.
- **Colour**: `#0b3060` -> `#072046` field, `#7dd3fc` drafting ink, `#facc15` callout accent, `#eff6ff` text.
- **Type**: `Noto Mono` throughout for consistent technical alignment; sharp `wipe_left` or `typewriter` reveals.
- **Motion & Camera**: Linear/crisp easing (`frame_step: 1`), progressive `sketch_stroke` `draw_on` reveals for schematic boxes, arrows, and measurement rings. Slow steady pan or locked tripod framing.
- **Sound**: Subtle mechanical clicks and restrained studio synth bed (`-24 dB`).
- **Signature Moves**: Double-bordered drafting margin, dashed projection lines, wireframe rotating `mesh_3d` assembly beside dimension arrows.
- **Pitfalls**: Avoid heavy blur, warm sepia grades, or bouncy cartoon overshoot.
- **Engine Pieces**: `grid_mode: "blueprint"`, `sketch_stroke`, `mesh_3d` (wireframe), `typewriter`, `line_wipe`.
- **Variations**: Invert to white paper + cobalt ink (`pen_plotter`), or add cyan `bloom` for holographic CAD (`hologram`).

```bash
bash render.sh out/blueprint.mp4 styles/blueprint/demo.json
```
