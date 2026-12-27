# Thermal Camera

Original infrared false-color instrument style pack for `blood-video-engine`.

- **Family**: Instruments and evidence (Release Wave 4)
- **Look & Materials**: Ironbow false-color luminance mapping (`#0d042e` -> `#fef08a`), slight 2 px sensor pixelation, bright-pass thermal bloom, HUD corner reticles, and center crosshair.
- **Colour**: Indigo cold floor `#0c0424`, violet midtone `#9333ea`, blazing orange `#fb923c`, white-hot `#fef08a`.
- **Type**: Crisp `Noto Mono` telemetry readouts inside safe HUD corners.
- **Motion & Camera**: Steady handheld/gimbal drift; live rotating thermal target readout and temperature counter.
- **Sound**: Subtle low-frequency hum and soft telemetry beep.
- **Signature Moves**: Corner brackets + crosshair (`grid_mode: "brackets"`), ironbow `duotone` pass, hot-spot `bloom`.
- **Pitfalls**: Keep dark shadows clean so thermal hot-spots immediately pop above threshold.
- **Engine Pieces**: `duotone`, `grid_mode: "brackets"`, `bloom: 0.48`, `pixelate: 2`, `scanlines: 0.24`, `mesh_3d`.
- **Variations**: Switch duotone light endpoint to `#4ade80` for night-vision optics.

```bash
bash render.sh out/thermal_camera.mp4 styles/thermal_camera/demo.json
```
