# Terminal

Original phosphor CLI interface style pack for `blood-video-engine`.

- **Family**: Screens and interfaces (Release Wave 1)
- **Look & Materials**: Dark obsidian phosphor window framed by a minimal header bar, crisp green scanlines, subtle RGB fringing, and soft bright-pass bloom.
- **Colour**: `#04110b` screen bed, `#4ade80` phosphor primary, `#facc15` warning/highlight accent, `#d1fae5` bright text.
- **Type**: `Noto Mono` with left-aligned prompts and `typewriter` reveals.
- **Motion & Camera**: Locked screen or ultra-subtle zoom; commands stream sequentially with live progress counters and spectral output bars.
- **Sound**: Soft keystroke ticks and low hum bed.
- **Signature Moves**: Framed titlebar chrome (`grid_mode: "terminal"`), blinking status badge, typed CLI commands plus live DFT equalizer readout.
- **Pitfalls**: Over-blooming washes out thin monospaced characters; keep `bloom` around `0.25–0.40`.
- **Engine Pieces**: `grid_mode: "terminal"`, `scanlines`, `bloom`, `chromatic`, `typewriter`, `audio_meter` (`spectrum: true`).
- **Variations**: Swap accent to `#ffb000` for amber VT220 terminals or `#38bdf8` for modern dev consoles.

```bash
bash render.sh out/terminal.mp4 styles/terminal/demo.json
```
