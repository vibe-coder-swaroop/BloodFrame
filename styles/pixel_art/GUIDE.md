# Pixel Art

Original retro 16-bit inspired pixel style pack for `blood-video-engine`.

- **Family**: Games (Release Wave 1)
- **Look & Materials**: Crisp nearest-neighbor 3 px pixel quantization paired with 4×4 ordered Bayer dithering and subtle scanlines over a twilight indigo sky.
- **Colour**: Indigo base (`#161233` -> `#2a1848`), warm gold `#ffd166`, mint `#00f5d4`, coral `#ff4d6d`. Limited high-contrast palette.
- **Type**: Bold `Noto Mono` sized cleanly so glyphs survive pixelation cleanly.
- **Motion & Camera**: `frame_step: 2` (`animate_on_twos`) for chunky arcade cadence; snappy pop/stepped motion and hard cuts or flashes.
- **Sound**: Percussive blip foley and upbeat square-friendly bass pulse.
- **Signature Moves**: Ordered Bayer dither bands across gradients, pixel-grid stepped spinning 3D coin/cube, crisp rectangular status cards.
- **Pitfalls**: Avoid hairline 1 px strokes or small serif body text below 22 px (quantization merges them).
- **Engine Pieces**: `pixelate: 3`, `dither: 0.55`, `grid_mode: "pixel"`, `scanlines: 0.18`, `animate_on_twos: true`.
- **Variations**: Set `pixelate: 6` with monochrome green for handheld DMG nostalgia, or `pixelate: 2` for hi-bit indie style.

```bash
bash render.sh out/pixel_art.mp4 styles/pixel_art/demo.json
```
