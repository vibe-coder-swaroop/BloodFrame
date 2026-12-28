# Third-Party Notices & Attribution

`blood-video-engine` is original work licensed under the **MIT License** (see [`styles/LICENSES.md`](styles/LICENSES.md) for style pack and asset licensing).

## Attributions for Adapted Code & Design Patterns

### `bikinmotion/bloodmotion` (Apache License, Version 2.0)

Copyright 2026 Ginanjar Noviawan. Licensed under the [Apache License, Version 2.0](https://www.apache.org/licenses/LICENSE-2.0).

Selected pure-Blood modules, formulas, and CLI/tooling design patterns in `blood-video-engine` were adapted from or modeled on `bikinmotion/bloodmotion` (all zero-FFI inside the Blood package):

| Area in `blood-video-engine` | Reference in `bikinmotion/bloodmotion` | Scope |
| :--- | :--- | :--- |
| `codecs/h264/{bits,cavlc,coder,film,guess,head,tables,turn}.blood` | `h264/{bits,cavlc,coder,film,guess,head,tables,turn}.blood` | Pure-Blood H.264 Constrained Baseline encoder & `+faststart` MP4 muxer (ported verbatim with `kilat.h264` → `engine.h264` namespace adaptation; zero C FFI, `caps: []`, `h264/package.blood` not copied) |
| `core/yuv.blood` | `gfx/yuv.blood` | BT.709 limited-range RGB24 → planar I420 conversion (adapted for `Canvas`) |
| `core/layer_fx.blood` (extended CSS blend modes) | `gfx/blend.blood` | Formulas/concepts for `hard_light`, `soft_light`, `color_dodge`, `color_burn`, `difference`, `exclusion`, `hue`, `saturation`, `color`, `luminosity` |
| `core/doctor.blood` & `core/main.blood` (`--doctor`, `--check-json`, `--review-frames`) | `app/doctor.blood`, `app/check.blood`, `app/snapshot.blood` | Structured JSON readiness, validation exit codes, and review-frame selection CLI design |
| `scripts/test_determinism.sh` | `tools/twice`, `tools/steady` | Worker-count invariance and cache-vs-fresh determinism verification patterns |
| `scripts/bench_costs.sh` | `tools/costs` | Stage-by-stage wall-clock cost breakdown pattern |
| `.github/workflows/ci.yml` | `.github/workflows/ci.yml`, `.github/actions/engine/action.yml`, `.github/blood.sha256` | Pinned `actions/checkout` SHA and Blood `0.0.25` release SHA-256 verification |

Modified or derived source files retain inline attribution headers noting the Apache-2.0 origin (and the `kilat.h264` → `engine.h264` namespace change for `codecs/h264/`).

## Explicit Exclusions & License Boundaries

- **100% original style packs (`styles/`):** Every pack under `styles/<slug>/{style.json,GUIDE.md,demo.json}`, plus `styles/INDEX.md` and `styles/hashes.json`, is original MIT-licensed work written for `blood-video-engine` (see [`styles/LICENSES.md`](styles/LICENSES.md)).
- **No CC BY-NC documentation or assets:** Zero guides, prose, demos, or assets from `lemomo-ai/lemo-opuscar` (CC BY-NC 4.0) are included in this repository.
- **No GPL or LGPL vendor binaries:** Zero GPL (`busybox.exe`) or LGPL (`jsc` / JavaScriptCore) vendor binaries or libraries are bundled in this repository.
- **External system programs (not bundled):** `ffmpeg`, `ffprobe`, Pango / HarfBuzz / Cairo / Fontconfig (invoked via standalone `tools/text_bridge.c`), and optional `whisper-cli` / `whisper-cpp` (invoked via `scripts/transcribe.sh`) are external programs run outside the pure-Blood package.
- **No C FFI inside the Blood package:** `package.blood` and all `*.blood` source files (including `codecs/h264/*.blood`) remain zero-FFI pure Blood (enforced by `scripts/check_architecture.sh`).
