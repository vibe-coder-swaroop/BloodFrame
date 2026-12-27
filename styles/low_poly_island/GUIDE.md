# Low-Poly Island

Original pure-Blood software 3D miniature diorama style pack for `blood-video-engine`.

- **Family**: 3D and miniature (Release Wave 4)
- **Look & Materials**: Faceted Lambertian-shaded software 3D primitives (`mesh_3d`: pyramid peaks, floating octahedron clouds, flat sea wave ribbons) against a golden-hour sky with subtle bloom.
- **Colour**: Twilight sky `#16355c` -> sunset peach `#f2a365`, sand/gold `#fde68a`, ocean teal `#0ea5e9`, crisp cream highlights.
- **Type**: Clean `Inter Display` floating softly above the horizon line.
- **Motion & Camera**: Slow turntable rotation (`mesh_3d` XYZ rotation), gently rolling ocean waves, glowing sun orb.
- **Sound**: Airy warm atmospheric bed (`-24 dB`).
- **Signature Moves**: Composed multi-mesh 3D silhouette (peak + rock + crystal) floating over layered sine waves.
- **Pitfalls**: Keep polygon/mesh counts light and silhouettes crisp against high-contrast sky gradients.
- **Engine Pieces**: `mesh_3d` (software triangle renderer with painter's depth sort & Lambertian shading), `wave_ribbon`, `bloom: 0.28`.
- **Variations**: Swap to GPU shaders once `pkg/gpu` lands in a future milestone.

```bash
bash render.sh out/low_poly_island.mp4 styles/low_poly_island/demo.json
```
