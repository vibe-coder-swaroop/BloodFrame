# Third-Party Notices & Attribution

`blood-video-engine` is original work licensed under the **MIT License** (see [`styles/LICENSES.md`](styles/LICENSES.md) for style pack and asset licensing).

## Attributions for Adapted Code & Design Patterns

### `bikinmotion/bloodmotion` (Apache License, Version 2.0)

Copyright 2026 Ginanjar Noviawan. Licensed under the [Apache License, Version 2.0](https://www.apache.org/licenses/LICENSE-2.0).

Selected pure-Blood modules, formulas, and CLI/tooling design patterns in `blood-video-engine` were adapted from or modeled on `bikinmotion/bloodmotion` (all zero-FFI inside the Blood package):

| Area in `blood-video-engine` | Reference in `bikinmotion/bloodmotion` | Scope |
| :--- | :--- | :--- |
| `codecs/h264/{bits,cavlc,coder,film,guess,head,tables,turn}.blood` | `h264/{bits,cavlc,coder,film,guess,head,tables,turn}.blood` | Pure-Blood H.264 Constrained Baseline encoder & `+faststart` MP4 muxer (ported verbatim with `kilat.h264` → `engine.h264` namespace adaptation; zero C FFI, `caps: []`, `h264/package.blood` not copied) |
| `codecs/sound/` | `sound/` | Pure-Blood audio codecs (`aac.blood`, `mp3.blood`, `tables.blood`, and minimal supporting modules; `kilat.sound` → `engine.sound` namespace adaptation, all `kilat.media.Pipe`/FFI coupling stripped, no nested `package.blood`) |
| `codecs/mp4_probe.blood` | `media/mp4.blood` | Pure-Blood MP4 header probe (`kilat.media` → `engine.mp4_probe` namespace adaptation, `Pipe`-using test block removed, zero C FFI) |
| `core/yuv.blood` | `gfx/yuv.blood` | BT.709 limited-range RGB24 → planar I420 conversion (adapted for `Canvas`) |
| `core/layer_fx.blood` (extended CSS blend modes) | `gfx/blend.blood` | Formulas/concepts for `hard_light`, `soft_light`, `color_dodge`, `color_burn`, `difference`, `exclusion`, `hue`, `saturation`, `color`, `luminosity` |
| `core/doctor.blood` & `core/main.blood` (`--doctor`, `--check-json`, `--review-frames`) | `app/doctor.blood`, `app/check.blood`, `app/snapshot.blood` | Structured JSON readiness, validation exit codes, and review-frame selection CLI design |
| `scripts/test_determinism.sh` | `tools/twice`, `tools/steady` | Worker-count invariance and cache-vs-fresh determinism verification patterns |
| `scripts/bench_costs.sh` | `tools/costs` | Stage-by-stage wall-clock cost breakdown pattern |
| `.github/workflows/ci.yml` | `.github/workflows/ci.yml`, `.github/actions/engine/action.yml`, `.github/blood.sha256` | Pinned `actions/checkout` SHA and Blood `0.0.25` release SHA-256 verification |

Modified or derived source files retain inline attribution headers noting the Apache-2.0 origin (and namespace adaptations: `kilat.h264` → `engine.h264`, `kilat.sound` → `engine.sound`, `kilat.media` → `engine.mp4_probe`).

### Upstream Audio Codec Notices Preserved

- **MP3 decoding (`codecs/sound/mp3.blood`):** follows `minimp3` by lieff (**CC0 1.0** public domain dedication).
- **Audio code tables (`codecs/sound/tables.blood`):** contains **ISO/IEC 11172-3** and **ISO/IEC 14496-3** code tables (originally read from `minimp3` and FFmpeg sources). The AAC-LC encoder (`codecs/sound/aac.blood`) is written from scratch in pure Blood.

## Explicit Exclusions & License Boundaries

- **100% original style packs (`styles/`):** Every pack under `styles/<slug>/{style.json,GUIDE.md,demo.json}`, plus `styles/INDEX.md` and `styles/hashes.json`, is original MIT-licensed work written for `blood-video-engine` (see [`styles/LICENSES.md`](styles/LICENSES.md)).
- **No CC BY-NC documentation or assets:** Zero guides, prose, demos, or assets from `lemomo-ai/lemo-opuscar` (CC BY-NC 4.0) are included in this repository.
- **No GPL or LGPL vendor binaries:** Zero GPL (`busybox.exe`) or LGPL (`jsc` / JavaScriptCore) vendor binaries or libraries are bundled in this repository.
- **External system programs (not bundled):** `ffmpeg`, `ffprobe`, Pango / HarfBuzz / Cairo / Fontconfig (invoked via standalone `tools/text_bridge.c`), and optional `whisper-cli` / `whisper-cpp` (invoked via `scripts/transcribe.sh`) are external programs run outside the pure-Blood package.
- **No C FFI inside the Blood package:** `package.blood` and all `*.blood` source files (including `codecs/h264/*.blood`, `codecs/sound/*.blood`, and `codecs/mp4_probe.blood`) remain zero-FFI pure Blood (enforced by `scripts/check_architecture.sh`).
