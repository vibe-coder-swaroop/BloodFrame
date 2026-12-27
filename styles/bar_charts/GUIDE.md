# Bar Charts

Original editorial data-visualization style pack for `blood-video-engine`.

- **Family**: Data and maps (Release Wave 1)
- **Look & Materials**: Daylight studio canvas with crisp 12-column Swiss alignment rules, generous whitespace, high-contrast slate typography, and flat rounded bars.
- **Colour**: `#f8fafc` -> `#eef2f6` light ground, cobalt `#2563eb` primary series, emerald `#10b981` delta highlight, `#0f172a` ink.
- **Type**: `Inter Display` headers + `Inter` labels + `Noto Mono` tabular KPI readouts.
- **Motion & Camera**: Smooth `ease_out` / `glide` bar growth and staggered rolling KPI counters; locked static camera so readers scan numbers effortlessly.
- **Sound**: Clean marimba/glass pulse on chart peak.
- **Signature Moves**: Swiss grid baseline, animated bars alongside big rolling KPI delta counter, clean subtitle callouts.
- **Pitfalls**: Never add heavy scanlines, vignette, or jitter to precision numeric charts.
- **Engine Pieces**: `grid_mode: "swiss"`, `bar_chart`, `counter`, `ring_chart`, `rich_text`.
- **Variations**: Pair with dark obsidian background for keynote earnings decks, or add `--csv` batch rendering for per-region reports.

```bash
bash render.sh out/bar_charts.mp4 styles/bar_charts/demo.json
```
