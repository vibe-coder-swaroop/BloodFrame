# Comparison with Remotion (`v0.9.0` — 27 December 2026)

| Area | Remotion | `blood-video-engine` (`v0.9.0`) |
|---|---|---|
| Authoring | React / TSX components | Declarative JSON (`video.json`, `--props`, `--csv`) + pure-Blood SDK (`remotion_sdk.blood`) |
| Timeline | `Sequence`, `Series`, `Loop`, `Freeze`, `TransitionSeries` | `sequence`/`group`/`series`, `series_offset`, `trim_before`, `looped`, `freeze_frame`, `playback_rate`, `reverse`, `z_index` |
| Animation | `interpolate`, `spring`, `Easing`, `interpolateColors` | Universal JSON `PropertyTrack`/`ColorTrack`, `interpolate_range`, `spring_custom`, `monotone_sample`, 14 easings + `bezier(...)`, code-level `CodeAnim` |
| Graphics | Browser CSS/Canvas/SVG, `@remotion/shapes` | Pure-Blood SDF RGBA canvas, `pkg/svg` parametric shapes + inline `svg_path`, blend modes, masks, clips, CSS filters, 24 style presets + style packs |
| Text | Web / Google fonts | All system + custom TTF/OTF fonts via Pango/HarfBuzz/Cairo (English, Hindi/Devanagari, Arabic, CJK, Color Emoji), procedural SVG vector fonts, word-staggered reveal |
| Media | Images, video, audio, GIF, Lottie, Rive | `pkg/image`, `pkg/svg`, pre-decoded `video` clip frames, `pkg/audio` SFX + WAV/MP3/AAC + `-14 LUFS` mastering + DFT spectrum bands, Lottie JSON subset (`lottie.blood`) |
| 3D & Effects | Three.js, Skia, motion blur, transitions | Software 3D triangle renderer (`mesh3d.blood`: cube/pyramid/octahedron), Hann shutter blur, 9 transitions, halftone/scanlines/chromatic/LUT/grade/letterbox |
| Captions | Captions + Whisper | SRT & WebVTT parser/writer, bilingual Hindi-English stacked captions, karaoke active-word highlight |
| Preview | Studio & Player | Self-contained HTML5 frame-scrubber (`--preview`), `--still`, `--sheet`, `--strip`, `--hashes` reproducibility report |
| Batch / Multi-Aspect | Scripts / Lambda | Built-in `--csv` batch rendering, `--multi-aspect` (16:9, 9:16, 1:1), ready templates (`templates/*.json`) |
| Cloud / Live Studio | Lambda, Cloud Run, native Studio/Player | Planned (Phases 5–6 later milestones) |
