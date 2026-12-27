# Style Pack & Asset Licenses

Every style guide (`styles/<slug>/GUIDE.md`), preset (`styles/<slug>/style.json`), demo scene (`styles/<slug>/demo.json`), index (`styles/INDEX.md`), and rendering module in this repository is **100% original work** written specifically for `blood-video-engine`.

Per [`STYLES_PLAN.md`](../STYLES_PLAN.md), no guides, prose, demos, or demo film names were copied or adapted from `lemomo-ai/lemo-opuscar` (whose documentation is CC BY-NC 4.0). Only broad, uncopyrightable visual style categories and public art/design archetypes (blueprint, pixel art, halftone print, watercolor, silent film, art deco, etc.) were used as inspiration for our own independent implementations.

## Assets & Source Code

| Component | Source / Author | License | Notes |
| :--- | :--- | :--- | :--- |
| `*.blood` engine modules (`style_strokes.blood`, `post_fx.blood`, `mesh3d.blood`, `styles.blood`, etc.) | `blood-video-engine` contributors | MIT | Pure Blood, zero C FFI inside package |
| `styles/<slug>/{style.json,GUIDE.md,demo.json}` (100 style packs) | `blood-video-engine` contributors | MIT | Original guides, palettes & 10s demos |
| `styles/INDEX.md`, `styles/hashes.json` | `blood-video-engine` contributors | MIT | Catalog & FNV-1a regression baselines |
| `assets/sample_lottie.json` | `blood-video-engine` contributors | MIT | Synthetic demo vector JSON |
| `tools/text_bridge.c` | `blood-video-engine` contributors | MIT | Uses system Pango / HarfBuzz / Cairo / Fontconfig |

## System Fonts Referenced in Demos

Demos reference standard open-licensed system fonts resolved by Fontconfig at render time (no proprietary font files are redistributed in this repo):

| Font Family | Upstream License | Used By |
| :--- | :--- | :--- |
| `Inter`, `Inter Display` | SIL Open Font License 1.1 | Modern UI, data, graphic, board & cartoon packs |
| `Noto Mono` | SIL Open Font License 1.1 | Terminal, diagram, HUD, instrument & pixel packs |
| `Noto Sans Devanagari` | SIL Open Font License 1.1 | Bilingual Hindi caption tracks |
| `Bitstream Charter` | Bitstream Charter permissive license | Editorial, film, print, craft & painting packs |
| `Liberation Serif` | SIL Open Font License 1.1 | Art deco, spy titles, engraving & archival packs |
