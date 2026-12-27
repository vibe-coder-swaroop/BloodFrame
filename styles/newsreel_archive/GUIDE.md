# Newsreel Archive

Original style pack for `blood-video-engine` (MIT license — written from scratch, zero CC BY-NC text copied).

- **Category**: Film & Tape
- **Summary**: Mid-century monochrome newsreel aesthetic with brisk grain and bold lower titles.
- **Surface & Grid**: `surface: "paper_grain"`, `grid_mode: "frame"`
- **Palette**: `#26231e` -> `#151310`, accent `#e5e0d5`, secondary `#a8a29e`, text `#f5f5f4`
- **Typography**: display `Liberation Serif`, mono `Noto Mono`
- **Post-FX & Cadence**: `{"frame_step": 2, "grain": 0.072, "grayscale": 0.92, "vignette": 0.48}`
- **Layout Archetype**: `broadcast`

## Render Command
```bash
bash render.sh out/newsreel_archive.mp4 styles/newsreel_archive/demo.json
```
