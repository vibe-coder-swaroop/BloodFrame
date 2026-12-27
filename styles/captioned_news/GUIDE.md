# Captioned News

Original broadcast documentary & bilingual news style pack for `blood-video-engine`.

- **Family**: Edit and documentary (Release Wave 2)
- **Look & Materials**: Clean slate broadcast frame with crimson live badge, lower-third banner, slim letterbox bars, and high-legibility stacked English + Devanagari Hindi captions.
- **Colour**: Deep slate `#0f172a`, broadcast crimson `#ef4444`, sky accent `#38bdf8`, crisp white text.
- **Type**: `Inter Display` headlines + `Inter` English captions + `Noto Sans Devanagari` Hindi sub-captions.
- **Motion & Camera**: Disciplined newsroom slides (`slide_wipe`) and gentle slow push zoom on B-roll backgrounds.
- **Sound**: Balanced voiceover-ready bed ducked cleanly (`-24 dB`).
- **Signature Moves**: Top-left live indicator badge, broadcast lower third, stacked bilingual burned-in captions with progress bar.
- **Pitfalls**: Keep lower thirds clear of the bottom caption safe zone.
- **Engine Pieces**: `lower_third`, `captions` (`text_alt`), `letterbox`, `badge`, `audio_meter`.
- **Variations**: Export directly to `9:16` vertical social news clips using `--multi-aspect`.

```bash
bash render.sh out/captioned_news.mp4 styles/captioned_news/demo.json
```
