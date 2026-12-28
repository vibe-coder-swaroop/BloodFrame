# Benchmarks

Measured on **2026-12-28 07:27 UTC** using 5 consecutive uncached runs (`text_manifest` + `text_bridge` + single-worker `engine-bin --range` + `ffmpeg` H.264 encode to temp MP4, no segment or frame cache reused).

## Reproduce

```bash
bash scripts/bench_public.sh --config examples/build_plan_showcase.json --frames 30 --start-frame 0 --scale 0.5 --runs 5
```

## Configuration

- Scene: `examples/build_plan_showcase.json`
- Resolution: `640x360` (`--scale 0.5`)
- Frame range: `0:30` (`30` frames of `180`, `30/1` fps)
- Video encode: `libx264 (preset=fast, crf=19, bt709 tv yuv420p +faststart)`
- Cache bypass: fresh temp text cache per run; engine `--full` flag passed: `false`

## Machine & Toolchain

| Component | Value |
| --- | --- |
| OS | `Linux 6.18.65` (x86_64) |
| CPU | `INTEL(R) XEON(R) PLATINUM 8581C CPU @ 2.10GHz` (4 cores) |
| RAM | `15.6 GiB` |
| Blood | `blood 0.0.25 (store vintage #e480e909)` |
| FFmpeg | `ffmpeg version 6.1.1-3ubuntu5 Copyright (c) 2000-2023 the FFmpeg developers` |

## Summary (5 Uncached Runs)

| Metric | Wall Time | ms / frame | Throughput |
| --- | ---: | ---: | ---: |
| **Fastest** | `3.197 s` | `106.55 ms` | `9.38 fps` |
| **Median** | `3.466 s` | `115.54 ms` | `8.66 fps` |
| Mean | `3.456 s` | `115.19 ms` | `8.68 fps` |
| Slowest | `3.752 s` | `125.08 ms` | `8.00 fps` |

## Per-Run Results

| Run | Wall Time | ms / frame | Throughput | Output Size |
| ---: | ---: | ---: | ---: | ---: |
| 1 | `3.509 s` | `116.98 ms` | `8.55 fps` | `144,341 B` |
| 2 | `3.752 s` | `125.08 ms` | `8.00 fps` | `144,341 B` |
| 3 | `3.354 s` | `111.80 ms` | `8.94 fps` | `144,341 B` |
| 4 | `3.466 s` | `115.54 ms` | `8.65 fps` | `144,341 B` |
| 5 | `3.197 s` | `106.55 ms` | `9.38 fps` | `144,341 B` |

## Stage Breakdown Tool

To inspect where time goes inside a render (manifest, Pango/HarfBuzz text sprites, raw RGB24 rendering, audio mix, and isolated `ffmpeg` encode overhead), run:

```bash
bash scripts/bench_costs.sh --config examples/build_plan_showcase.json --frames 30 --scale 0.5
```

Note: numbers above reflect a single-worker CPU pipeline on this specific VM. Multi-core speedups are available via `scripts/render_parallel.sh --workers N --cache-dir DIR`.
