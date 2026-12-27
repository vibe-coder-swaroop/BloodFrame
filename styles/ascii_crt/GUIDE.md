# ASCII CRT

Original style pack for `blood-video-engine` (MIT license — written from scratch, zero CC BY-NC text copied).

- **Category**: Screens & UI
- **Summary**: High-contrast green phosphor CRT terminal with scanline grille and chromatic fringing.
- **Surface & Grid**: `surface: "glow"`, `grid_mode: "terminal"`
- **Palette**: `#030e07` -> `#010804`, accent `#22c55e`, secondary `#eab308`, text `#bbf7d0`
- **Typography**: display `Noto Mono`, mono `Noto Mono`
- **Post-FX & Cadence**: `{"bloom": 0.28, "chromatic": 1.4, "dither": 0.18, "scanlines": 0.62}`
- **Layout Archetype**: `screen`

## Render Command
```bash
bash render.sh out/ascii_crt.mp4 styles/ascii_crt/demo.json
```
