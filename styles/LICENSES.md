# Style Pack & Asset Licenses

Every style guide (`styles/<slug>/GUIDE.md`), preset (`styles/<slug>/style.json`), demo scene (`styles/<slug>/demo.json`), and rendering module in this repository is **100% original work** written specifically for `blood-video-engine`.

Per [`STYLES_PLAN.md`](../STYLES_PLAN.md), no guides, prose, demos, or demo names were copied or adapted from `lemomo-ai/lemo-opuscar` (whose documentation is CC BY-NC 4.0).

## Assets & Source Code

| Component | Source / Author | License | Notes |
| :--- | :--- | :--- | :--- |
| `*.blood` engine modules (`style_strokes.blood`, `post_fx.blood`, `mesh3d.blood`, `styles.blood`, etc.) | `blood-video-engine` contributors | MIT | Pure Blood, zero C FFI inside package |
| `styles/<slug>/{style.json,GUIDE.md,demo.json}` (15 style packs) | `blood-video-engine` contributors | MIT | Original guides, palettes & 10s demos |
| `assets/sample_lottie.json` | `blood-video-engine` contributors | MIT | Synthetic demo vector JSON |
| `tools/text_bridge.c` | `blood-video-engine` contributors | MIT | Uses system Pango / HarfBuzz / Cairo / Fontconfig |

## System Fonts Referenced in Demos

Demos reference standard open-licensed system fonts resolved by Fontconfig at render time (no proprietary font files are redistributed in this repo):

| Font Family | Upstream License | Used By |
| :--- | :--- | :--- |
| `Inter`, `Inter Display` | SIL Open Font License 1.1 | `bar_charts`, `whiteboard`, `kinetic_type`, `captioned_news`, `risograph`, `flat_midcentury`, `paper_cut`, `low_poly_island` |
| `Noto Mono` | SIL Open Font License 1.1 | `blueprint`, `pixel_art`, `terminal`, `neon`, `thermal_camera` |
| `Noto Sans Devanagari` | SIL Open Font License 1.1 | `captioned_news` (Hindi caption track) |
| `Bitstream Charter` | Bitstream Charter permissive license | `silent_film`, `paper_cut`, `watercolour` |
