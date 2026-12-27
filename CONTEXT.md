# Project Context: blood-video-engine

> Concise repository context designed for Context7 indexing and AI coding agents.

- **Repository:** `vibe-coder-swaroop/blood-video-engine`
- **Version:** `0.6.0` (Blood `v0.0.25+`, pure zero-FFI core + standalone `tools/text_bridge.c` + `render.sh` FFmpeg boundary).
- **Dependencies (`package.lock`):** `motion`, `timeline`, `color`, `image`, `svg` (`xml`), `audio`, `audio.sfx`.
- **Typography:** `tools/text_bridge.c` (Pango + HarfBuzz + Cairo + Fontconfig) renders any installed font or `fonts/*.ttf|.otf|.ttc` across Latin, Hindi/Devanagari, Arabic RTL, CJK, and Color Emoji with grayscale AA, weights 100–900, italics, gradients, strokes, and soft Gaussian shadows. Falls back to built-in 5x7 font if unavailable.
- **Visual Style Presets (`styles.blood`):** `keynote`, `glass`, `editorial`, `neon`, `sunset`, `minimal`, `bauhaus`, `festive`.
- **Layers (`scene.blood`):** `aurora_bg`, `wave_ribbon`, `particles`, `badge`, `glass_card`, `rotated_card`, `ring_chart`, `line_chart`, `bar_chart`, `sliding_card`, `lower_third`, `rich_text`, `typewriter`, `text`, `image`, `svg`, `circle_pulse`, `audio_meter`, `iris`, `dissolve`, `flash`, `line_wipe`, `curtain`, `camera`, `rect`.
- **Audio & Captions:** `cues.blood` (0 ms synced cue emitter), `audio_mix.blood` (`-14.0 LUFS` / `-1.0 dBTP` mastering, WAV trim/mix, RMS envelope), `captions.blood` (`.srt` + frosted rich caption pills), `readcheck.blood` (Unicode-aware hold checks).
- **Examples:** `video.json` (`1280x720` `glass` showcase), `examples/editorial.json`, `examples/neon_hindi.json`.
