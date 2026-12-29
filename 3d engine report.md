# 3D Engine Report: What Bloodshot Teaches BloodFrame

**Subject:** [anomalyco/bloodshot](https://github.com/anomalyco/bloodshot) (analyzed at commit `611ffff`, PR #822)
**Compared with:** `blood-video-engine` / BloodFrame (`v0.17.0`, commit `52c9556`)
**Goal:** Understand how Bloodshot is built and how it works, then decide what BloodFrame needs to add to compete with Blender for code-driven 3D graphics.
**Date:** 2026-12-29

---

## 1. Executive summary

- **Bloodshot is a code-first "film studio" written in the Blood language.** One Blood program describes a film. It compiles to a native binary (about 5 MB) that verifies, previews, and renders every frame deterministically. It combines 3D modeling, path tracing, simulation, 2D motion graphics, compositing, editing, and sound in one codebase. It is version `0.1.0` and explicitly says it will change a lot before `1.0`.
- **It is large and disciplined.** About 468k lines of Blood across 1,399 `.blood` files, about 39k lines of Objective-C for Metal, about 21k lines of C for Linux, and about 4k lines of C for Windows. It enforces a five-layer compile-time DAG, file-size budgets, zero Python, and a single `check` gate.
- **Its 3D strength is a real physically based renderer.** It has OpenPBR materials, a MetalRT path tracer on Apple Silicon, a CPU path tracer on Linux, procedural and sculpted meshes (lathe, sweep, loft, subdivision, sparse SDF booleans), glTF/GLB import and export, and a shutter-accurate motion blur pipeline.
- **BloodFrame is a 2D-first engine with a toy 3D module.** Its `core/mesh3d.blood` is 235 lines. It draws three primitives (cube, pyramid, octahedron) with painter's-algorithm sorting, one directional light, and optional wireframe. It has no z-buffer, no textures, no scene graph, no mesh import, and no path tracing.
- **Do not try to out-Blender Blender.** Blender has decades of UI, tools, and asset formats. BloodFrame should compete where code wins: **deterministic, parametric, batch-rendered, agent-friendly 3D for motion graphics and video**, with glTF interop so Blender users can round-trip.
- **Recommended path:** replace the painter's sort with a z-buffer rasterizer, add a real mesh type with OBJ and then glTF import, add a scene graph driven by the existing keyframe system, add PBR shading and shadow maps, then add a pure-Blood CPU path tracer as the quality tier. Simulation and a 3D studio UI come after that.

---

## 2. Scope of the analysis and how it was checked

| Item | Result |
|---|---|
| Clone | `git clone --depth 1` of `anomalyco/bloodshot` to a scratch folder outside the BloodFrame repo |
| Static gate | `./scripts/bloodshot static` **passed (exit 0)** in this sandbox. It checks layout, batch docs, file-size budgets, Obj-C/C hygiene, `.inc` and `.sh` budgets, and the hygiene rules |
| Toolchain install | `./scripts/bloodshot setup` **failed** here. The Blood 0.0.23 release asset redirects to `release-assets.githubusercontent.com`, which is outside this sandbox's allowlist. Also `clang` and `ffmpeg` are not installed. **So the compiler, the tests, and the renders were not run in this sandbox.** |
| Docs read | `README.md`, `ARCHITECTURE.md`, `AGENTS.md`, `docs/setup.md`, `skills/bloodshot/references/engine.md`, `sim-limits.md`, `scripts/performance/README.md` |
| CI read | `.github/workflows/check.yml` (static, Linux blood gate, macOS Obj-C, Windows gate) |
| Perf data read | `perf/results.jsonl` (10 recorded runs, Dec 2026) |

Treat the performance numbers in §5 as **Bloodshot's own recorded numbers**, not as numbers measured here. The hardware for those runs is not recorded in the file.

---

## 3. Build architecture

### 3.1 Layers at a glance

```
            +--------------------------------------------------+
  Films     |  src/examples/* (Blood programs, one binary each) |  leaf
            +--------------------------------------------------+
  Tools     |  src/cli/* (bloodshot, qa, sheet, probe, project) |  leaf
            +--------------------------------------------------+
  Host      |  src/host/* (capture, encode, viewer, FFI, QA)     |  host
            +--------------------------------------------------+
  Verify    |  src/verify/* (CPU frame checks, audio QA, gates)  |  verify
            +--------------------------------------------------+
  Scene     |  src/scene/*, src/sim/*, src/stage/*, src/audio/   |  scene
            +--------------------------------------------------+
  Core      |  src/core/*, src/geometry/*, src/shading/*,        |  core
            |  src/character/*, src/stage/layer/*                |
            +--------------------------------------------------+
  Upstream  |  pkg/ui, pkg/audio, pkg/materials (read-only)      |  pinned
  Native    |  src/mac (Obj-C + Metal), src/linux (C23 + wgpu),  |  FFI
            |  src/win (C23 + D3D12/DirectWrite)                 |
  Compiler  |  Blood 0.0.23 (pinned in scripts/BLOOD_SHA)        |  toolchain
            +--------------------------------------------------+
```

Key points:

- **Five-batch DAG enforced by tooling.** `src/package.blood` loads `src/` as `core < scene < verify < host < leaf`. Each batch may import only itself and earlier batches. `./scripts/bloodshot dag` proves it: it checks every cross-folder edge and loads every batch prefix alone in a scratch checkout.
- **Pinned toolchain with checksums.** `scripts/install-toolchain.sh` downloads the Blood compiler and the `pkg/` source archive. It checks SHA-256 before extraction and caches them under `.toolchain/blood-0.0.23-<sha9>/`. Nothing floats.
- **Read-only upstream packages.** `pkg/` is a copy of upstream Blood packages. The rule is "library changes go upstream."
- **Native code is isolated.** Metal, Linux, and Windows hosts are C23 or Obj-C files behind `extern service` FFI. Exported symbols are prefixed `bloodshot_*`. Each `.m` file compiles with `-std=c23 -fobjc-arc -Wall -Wextra -Werror`.
- **Scenes work on values.** Evaluating a frame never opens a file. Only `host` touches the disk, and only `TextHost` is native below it (for font metrics).

### 3.2 The launcher: `scripts/bloodshot`

`scripts/bloodshot` (427 lines) is the one entry point. Its subcommands include `setup`, `build`, `render`, `verify`, `check`, `static`, `dag`, `test`, `golden`, `qa`, `sheet`, `probe`, `daylight`, `performance`, `project`, `measure`, `lint`, `sync`, and others.

Build behavior (`scripts/lib/build.sh`):

- **Incremental rebuild by timestamps.** `needs_rebuild` compares mtimes and status-change times of `src/`, `pkg/`, and `workspace.blood` against the binary. Edits to one film only rebuild that film, because films do not import each other.
- **Atomic publish.** A build writes to a temp file. `publish_build` re-checks inputs, and if they changed during the build it keeps the last good binary and asks you to rerun.
- **Locking.** Builds and proofs share one lock.
- **Delay-loaded native libraries.** `wgpu-native` and FFmpeg load lazily, so pure test workers and `--help` run with nothing but system libraries.

### 3.3 Three-platform native hosts

| Platform | Host | GPU path | Status in docs |
|---|---|---|---|
| macOS arm64 | `src/mac/` (~39k lines Obj-C + Metal) | MetalRT path tracer, Metal post-passes, AVFoundation encode | Primary target, release CLI |
| Linux x86_64 | `src/linux/` (~21k lines C23) | wgpu-native (Vulkan) for WGSL passes, CPU reference path tracer, FFmpeg encode | Headless; needs x86-64-v3 CPU |
| Windows x64 | `src/win/` (~4k lines C) | DirectWrite, WIC, D3D12 via wgpu | Experimental |

The Linux and Windows hosts share "CPU reference passes" with the Mac host, so the same frame math runs everywhere. Only the fast GPU versions differ.

### 3.4 Native size budgets

`AGENTS.md` sets hard limits:

- Engine and tool `.blood` files: under 750 lines outside tests, under 800 total.
- Native `.c`, `.m`, `.h`, and `.inc` files: 750 lines each.
- Shell scripts: 750 lines each.

The static gate reported the largest `.inc` at 697 lines (budget 750) and the largest `.sh` at 500 lines. This forces splitting by capability instead of growing a god file, which is a good habit.

### 3.5 CI and release

From `.github/workflows/check.yml`:

1. **`changes`** classifies changed files, so Mac, Windows, and Blood jobs run only when relevant (fail-open to running everything).
2. **`static`** runs the static gate and checks C23 headers.
3. **`blood-gate-linux`** installs clang 20, FFmpeg, and fonts, then runs the Blood gate (load, check, dag, lint, tests).
4. **macOS Obj-C syntax** job on a macOS 15 runner.
5. **Windows gate** job on Windows Server 2025 (C23, tools, CLI, smoke).

Release (`.github/release/`) publishes signed artifacts. Linux uses an ed25519 signature, macOS uses code signing, and the release is pushed to GitHub Releases, Homebrew, and AUR. The install script verifies the signature before installing.

**Takeaway:** the build system is a serious piece of engineering. Its most valuable habits for BloodFrame are the DAG check, the size budgets, the single gate command, and the "fail closed" asset policy.

---

## 4. How it works

### 4.1 The core idea: a film is a pure function of time

A film's `Scene` is a pure function from a `u64` nanosecond timestamp to one frame. That is the single most important design choice. It gives:

- **Determinism.** Any frame can be rendered alone, in any order, on any machine, and produces the same pixels and audio.
- **Parallel rendering across machines.** Frames are independent, so a render splits by frame range.
- **Cheap verification.** The CPU can check every frame for clipping, overlaps, and flicker before any GPU work starts.
- **Honest iteration.** `--still --at f57` renders one frame. `--set glaze=0.4` changes a parameter without recompiling.

BloodFrame already does this for 2D (its `render`, `still`, and `--pure-mp4` paths are frame-pure). The same rule should carry into 3D.

### 4.2 The per-frame pipeline

```
Scene.draw(Stage, Sample)              pure function of t_ns
  -> eval_scene_frame_into             layout -> camera -> overlays    (CPU, zero warm allocations)
  -> pkg/ui Metal/wgpu host            quads, tris, strokes, glyphs, images
  -> GPU canvas post-pass chain:
       0  Scene3D        path-traced 3D plate (MetalRT or CPU reference)
       1  ShaderStamp    surfaces, beams, caustics, custom shaders
       2  LayerComp      pre-comp layers: transforms, blur, opacity
       3  MacroLens      3D camera tilt, bokeh
       4  Shutter        multi-tap motion blur in linear RGBA32F, TPDF dither
       5  CinemaGrade    bloom, halation, vignette, grain, AgX/OCIO
  -> Encoder                           AVAssetWriter (H.264/HEVC/ProRes) or FFmpeg
```

Notable design choices:

- **Linear light throughout.** Layers, blur, and bloom add in linear light and encode to sRGB once at the end.
- **Deep float canvas option.** `CanvasSpec.deep` keeps RGBA16F through the chain and rounds once at output. That prevents banding in grades.
- **Shutter as separate taps.** Motion blur is several sub-frame renders blended with a Hann window, not a smear filter. This is more accurate and reuses the same pure frame function.
- **Hard budgets.** `src/scene/budget.blood` caps draws at 4,096 triangles, quads, and strokes per pass. These caps keep frame cost predictable.

### 4.3 The 3D path

`Scene3D` is the 3D world. Its main capabilities, per `ARCHITECTURE.md` and `README.md`:

- **Geometry.** Primitives, `Mesh3D.obj(text)`, lathes, sweeps, lofts, splines, subdivision, sparse SDF sculpting and booleans up to `1024^3`, procedural 16-bit PBR textures, and HDR environments.
- **Import and export.** GLB/glTF with a large set of extensions: `KHR_materials_clearcoat`, `transmission`, `ior`, `dispersion`, `volume`, `sheen`, `specular`, `unlit`, and more. Each one is mapped onto a native material model.
- **Materials.** OpenPBR. Dielectric coat, thin-film interference, anisotropic GGX, subsurface, wetness, hair fibers.
- **Lighting.** Area lights, sun from HDR "daylight" metering (`./scripts/bloodshot daylight`), IES profiles, ReSTIR direct lighting, and probe grids for diffuse bounce.
- **Path tracing.** MetalRT on Apple Silicon with ray reordering (SER) and adaptive sampling. A CPU reference tracer on Linux and Windows uses the same BSDF math (`src/linux/trace/bsdf.c`, `bvh.c`, and related files). Optional OIDN denoising on macOS.
- **Camera.** Thin lens depth of field, shutter motion blur, and a physical lens model.
- **Simulation.** Cloth (XPBD and AVBD), rigid bodies, MPM for sand, snow, and mud, APIC liquids, fluid surfaces, fire and smoke plumes, hair, fracture, and soft bodies. Each solver emits a report struct that a verifier checks before rendering.

Important nuance: **"Path tracing" is a Metal feature first.** The Linux path tracer exists but is a reference implementation, and the docs point users to the Mac for real renders.

### 4.4 Audio and verification

- **Audio** is a sample-accurate offline pipeline: procedural `audio.sfx.Track` synthesis, mixing with ducking, reverb, and room tone, then BS.1770-4 loudness mastering with a true-peak limiter. The same beat grid drives picture and sound.
- **Verification** catches defects at the cheapest layer that sees them: compile-time types (`EvenPx`, `Fps`, `ShutterDeg`), CPU frame checks (`bloodshot.verify`), solver reports (`sim-limits.md` defines pass conditions for each solver), and audio gates (`-24..-12 LUFS`, `-1 dBTP` peak, zero clipped samples).

This verification layer is the feature Blender does not have. Blender reports nothing unless you look.

---

## 5. Recorded performance (from `perf/results.jsonl`)

These are Bloodshot's own runs. Hardware is not recorded. Numbers are the "final" entry and the earliest "baseline" entry.

| Benchmark | Baseline (fps) | Final (fps) | Final median time |
|---|---|---|---|
| 1080p60, 1x, 564 frames | 208 | 412 | 1.37 s |
| 1080p60, 4x Hann shutter, 180 frames | 29 | 273 | 0.66 s |
| 1080p60, 4x Hann shutter, 564 frames | 37 | 392 | 1.44 s |
| 4K60, 1x, 120 frames | 111 | 113 | 1.06 s |
| Lint, 564 frames | — | — | 31 ms |

Reading the numbers:

- The big gain came from **zero-copy BGRA, GPU-side blur, and frame dedup** across the experiments. Each named experiment (`exp1`–`exp6`) is recorded in the file, which is good practice.
- Shutter cost dropped about **10x**, because the multi-tap blur moved to the GPU.
- These are **2D-plus-film** numbers for the render pipeline. Path-traced 3D frames are much slower and are not in this benchmark set. The file has no path-trace benchmark, so **don't treat these as a 3D speed claim**.

---

## 6. Strengths to learn from

1. **Determinism as a product feature.** Same pixels from any frame in any order. This is the strongest selling point for a code-first tool.
2. **Verification before render.** CPU checks, solver receipts, and audio gates catch broken output in milliseconds.
3. **One gate command.** `./scripts/bloodshot check` runs everything. A new contributor knows exactly what "done" means.
4. **Clean layering with enforced rules.** The DAG check and size budgets keep a large codebase from rotting.
5. **Agent-friendly tooling.** `catalog` (API search), `probe` (live limits), `--set` (parameters without rebuilds), `--pick` (inspect pixels), and `measure` / `qa` / `sheet` (measure results). This matches BloodFrame's "agent DX" goal.
6. **Honest docs.** The docs say what is experimental, what is Mac-only, and what the limits are (`sim-limits.md`).
7. **Interop by standard formats.** glTF/GLB import and export with many extensions means assets flow in and out.
8. **Native code is small and fenced.** Native hosts export only `bloodshot_*` symbols and are checked for warnings-as-errors on every platform.

---

## 7. Weaknesses and gaps versus Blender

| Area | Bloodshot today | Blender | Notes |
|---|---|---|---|
| Interactive authoring | Code only; preview is a scrubber window | Full GUI viewport, gizmos, outliner, property panels | Biggest gap for artists. Accept it; compete on code workflows |
| Modeling | Code-defined: lathe, sweep, loft, subdivision, SDF booleans | Sculpt, box modeling, modifiers, geometry nodes | Good primitives; no interactive tools |
| Rigging and animation | Character rigs, performance capture, keyframes | Armatures, shape keys, NLA, graph editor, IK | Bloodshot's character work is specialized |
| Materials | OpenPBR in code, GLB extensions | Principled BSDF with node editor and library | No visual node editor |
| Rendering | MetalRT (Mac); CPU reference (Linux/Windows) | Cycles (CPU/GPU on all platforms), EEVEE (real-time) | Linux/Windows path tracing is a reference, not production speed |
| Real-time viewport | Preview is a rendered scrubber | EEVEE real-time viewport | Missing |
| Simulation | Rich solver set with verification | Fluids, cloth, rigid, particles, hair | Bloodshot's verification is a plus; breadth is smaller |
| File formats | GLB/glTF, OBJ, EXR, WAV, MP4/MOV, ProRes | Huge: FBX, USD, Alembic, OBJ, STL, and many more | Add USD and FBX via interop, not native parsers |
| Ecosystem | Blood language, small community, pre-1.0 | Python API, add-ons, huge asset market | Blood is a niche dependency |
| Stability | `0.1.0`, "will change a lot" | Mature | Expect breaking changes |
| Platforms | macOS arm64 primary; Linux x86_64 headless; Windows experimental | All major desktop platforms | Linux GPU path depends on wgpu and Vulkan |
| Install | Build toolchain, or install via Homebrew/AUR/script | Installer | Acceptable |

---

## 8. Where BloodFrame stands today

| Area | BloodFrame now (`v0.17.0`) | Evidence |
|---|---|---|
| Language | Pure Blood, zero C FFI in the package | `README.md`, `CONTEXT.md` |
| Architecture | Enforced folders (`core/`, `codecs/`, `styles_engine/`, `films/`) checked by `scripts/check_architecture.sh` | `BUILD_PLAN.md` |
| Frame model | Deterministic per frame; `--still`, `--sheet`, `--strip`, `--hashes` | `docs/COMPARISON.md` |
| Output | Pure-Blood MP4 (draft H.264 + AAC), PNG/BMP/PPM/QOI sequences; FFmpeg for final masters | `README.md`, `core/encoders.blood` |
| Shading | Blend modes, masks, CSS-style filters, post FX (bloom, grade, LUT, halftone, chromatic) | `core/layer_fx.blood`, `core/post_fx.blood` |
| Typography | Pango/HarfBuzz/Cairo fonts; Hindi, Arabic, CJK; vector fonts | `docs/COMPARISON.md` |
| Animation | Springs, easings, `PropertyTrack`, `ColorTrack`, `Sequence`, `Series` | `BUILD_PLAN.md` |
| Audio | WAV/MP3/AAC, SFX, `-14 LUFS` mastering, spectrum bands | `docs/COMPARISON.md` |
| **3D** | `core/mesh3d.blood` (235 lines): cube, pyramid, octahedron; perspective; Euler rotation; back-face culling; Lambertian shade; painter's sort; wireframe | `core/mesh3d.blood` header and `draw_mesh_3d` |
| **3D camera** | `core/camera.blood` (53 lines): one fixed camera with world-to-screen helpers | `core/camera.blood` |
| Tests | Engine tests plus shell tests (`test_dx.sh`, `test_pure_mp4.sh`, `test_determinism.sh`, etc.) | `scripts/` |
| CI | GitHub Actions on `main` (Linux, Blood 0.0.25 pinned by SHA-256) | `.github/workflows/ci.yml` |

### 8.1 Honest gap analysis for 3D

1. **No real depth buffer.** Painter's sort breaks on intersecting or large triangles and cannot do shadows or correct occlusion.
2. **No mesh type beyond three primitives.** No indexed mesh, no normals per vertex, no UVs, no materials.
3. **No file import.** No OBJ, glTF, or GLB reader.
4. **No scene graph.** Objects are not parented or animated as a hierarchy.
5. **Lighting is one directional light.** No point or spot lights, no shadow maps, no environment map, no PBR.
6. **Camera is fixed.** No orbit, no keyframed FOV or lens, no depth of field.
7. **No path tracing or global illumination.**
8. **No simulation.**

### 8.2 Compatibility warning

Bloodshot pins **Blood 0.0.23**. BloodFrame's CI pins **Blood 0.0.25**. Any code copied or ported from Bloodshot must be checked against the newer language version. Its `pkg/` packages (`pkg/ui`, `pkg/audio`, `pkg/materials`) are also pinned to a specific snapshot, so reuse should go through the upstream Blood repo, not a copy.

Also: Bloodshot's license is **MIT** (`LICENSE`). Copying code is allowed, but keep the copyright notice and attribution. BloodFrame already has `NOTICE.md` for this purpose.

---

## 9. What BloodFrame should add

### 9.1 Positioning

Blender wins on interactive tools and breadth. BloodFrame should not chase that. It should win on:

1. **Deterministic, parametric 3D for video.** Same output from any frame, any machine.
2. **Batch and template rendering.** CSV/JSON in, many videos out (BloodFrame already has `--csv` and `--multi-aspect`).
3. **Agent and CLI control.** JSON modes, `--check`, `--review-frames`, and typed parameters.
4. **Motion-graphics 3D.** Logos, product shots, data-driven 3D charts, and 2D-plus-3D compositing, which is where Blender is slow to set up.
5. **Round-trip interop.** Export glTF so Blender can refine a model, and import glTF so Blender assets can be used in a BloodFrame scene.

### 9.2 Phased roadmap

Each phase should end with tests, a rendered demo, and a `check` step, as `BUILD_PLAN.md` already requires.

**Phase 3D-0: fix the foundation (small, high impact)**

- [ ] Replace painter's sort with a **z-buffer rasterizer** in `core/mesh3d.blood`. Keep wireframe as an overlay.
- [ ] Add a real **`Mesh3D` type**: indexed vertices, triangles, per-vertex normals, UVs, and a material slot.
- [ ] Add **perspective-correct texture sampling** and **per-pixel Lambertian + Blinn-Phong** shading.
- [ ] Add **OBJ import** (pure Blood, text parser). It is simple and gives the team test assets fast.
- [ ] Add a **3D camera** with position, look-at, FOV, and near/far planes, all keyframable through the existing `PropertyTrack`.
- [ ] Tests: triangle coverage, depth ordering, and a golden still per primitive.

**Phase 3D-1: scene and assets**

- [ ] **Scene graph** with parent-child transforms, using the existing `Sequence`/`Series` timing.
- [ ] **glTF 2.0 / GLB import**: meshes, node transforms, and base-color/metallic-roughness materials. PNG and JPEG decoding can use `pkg/image`.
- [ ] **glTF export** of the scene, for Blender, Three.js, or Godot. This is the single best "compete with Blender" move because it makes BloodFrame part of a Blender pipeline instead of a rival.
- [ ] **Procedural modeling** in code: lathe, extrude, sweep along a path, and simple subdivision (Catmull-Clark or loop). Use `src/geometry` in Bloodshot as the reference design, not as copied code.
- [ ] Tests: round-trip GLB export and re-import with identical vertex count and transforms.

**Phase 3D-2: real lighting**

- [ ] **PBR metallic-roughness** shading (GGX specular, Lambert diffuse) with the glTF material model.
- [ ] **Multiple light types**: directional, point, and spot, with falloff.
- [ ] **Shadow maps** (depth-only pass from the light, PCF filtering).
- [ ] **Environment lighting**: equirectangular HDR image as an ambient light source. The Bloodshot daylight metering idea (split HDR by solid angle) is worth copying as a design.
- [ ] **SSAO** as an optional pass, to reuse the existing post-FX chain.
- [ ] Tests: energy sanity (a white diffuse plane under a known light), shadow edge test, golden stills.

**Phase 3D-3: quality tier, path tracing**

- [ ] **CPU path tracer in pure Blood**: BVH over triangles, Lambert and GGX BSDFs, next-event estimation for area lights, Russian roulette.
- [ ] **Parallel by rows** with `std.tasks.par_for_chunks_mut`, which BloodFrame already uses in `core/layer_fx.blood`.
- [ ] **Deterministic sampling**: seed each pixel and frame from a hash of (x, y, frame, sample index). This keeps the "same pixels every time" rule. Use a low-discrepancy sequence (Sobol or Owen-scrambled, as Bloodshot does).
- [ ] **Denoising**: a pure-Blood bilateral or edge-aware filter first. Do not add OIDN via FFI, because it breaks the zero-FFI rule.
- [ ] **Preview versus final**: rasterizer for interactive preview, path tracer for `--final`. Document the difference clearly.
- [ ] Tests: furnace test (a closed white sphere converges to a known radiance), determinism test across worker counts (BloodFrame already has `test_determinism.sh`).

**Phase 3D-4: simulation and motion (later)**

- [ ] Rigid bodies and simple cloth, as a separate `core/sim/` module with a verification report per step (copy the Bloodshot idea of solver receipts).
- [ ] Particles and instancing (many copies of one mesh with per-instance transforms).
- [ ] Fluids and fire are out of scope until Phases 3D-0 to 3D-3 are solid.

**Phase 3D-5: tooling and studio**

- [ ] Extend the HTML Studio (`tools/studio_player.py`) with an orbit camera preview of the 3D scene, so users can inspect models without rendering a video.
- [ ] `--check` for 3D scenes: missing assets, out-of-frame objects, degenerate triangles, and budget overruns, returned as JSON.
- [ ] A `--pick` equivalent that returns the object under a pixel.

### 9.3 What not to build

- **A full DCC GUI.** Too big, and Blender already does it well.
- **Native FFI for heavy libraries** (for example OIDN, Embree, or Assimp) unless the zero-FFI rule is relaxed by a deliberate decision. Doing so would weaken the project's main selling point.
- **FBX and USD parsers.** Use glTF as the interchange format and rely on Blender to convert.
- **Metal-only features.** Every 3D feature should work on the pure-Blood CPU path, even if slower.

### 9.4 Priority matrix

| Feature | Impact on "competes with Blender" | Effort | Priority |
|---|---|---|---|
| z-buffer rasterizer + indexed mesh | High | Medium | **P0** |
| OBJ import | Medium | Low | **P0** |
| 3D camera with keyframes | High | Low | **P0** |
| glTF/GLB import and export | Very high | High | **P1** |
| Scene graph | High | Medium | **P1** |
| PBR + point/spot lights + shadow maps | High | Medium | **P1** |
| Procedural modeling (lathe, sweep, subdivision) | Medium | Medium | **P2** |
| CPU path tracer | High (quality) | High | **P2** |
| Denoiser (pure Blood) | Medium | Medium | **P2** |
| Rigid body and cloth | Medium | High | **P3** |
| Fluids and fire | Low for motion graphics | Very high | **P4** |
| 3D orbit studio preview | Medium | Medium | **P3** |

---

## 10. Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Pure-Blood CPU renders are too slow for long videos | Limits 3D to short clips | Parallel rows, caching by frame hash (BloodFrame already has `frame_cache.blood`), and a preview tier |
| Blood language and compiler are young | Breaking changes | Pin the version by SHA-256, as Bloodshot does, and test on the pinned version |
| Version drift between Bloodshot (0.0.23) and BloodFrame (0.0.25) | Copied code may not compile | Port with tests; do not copy blindly |
| Scope creep toward a full Blender clone | Never ships | Hold to the §9.1 positioning |
| Determinism breaks under parallel rendering | Silent output drift | Keep the worker-count determinism test in CI |
| Assets from outside (glTF textures, HDRs) add I/O | Breaks "pure frame" rule | Load assets once into an immutable bank before frames render, as Bloodshot's `Geometry3D` does |
| BloodFrame CI does not exercise 3D correctness | Regressions go unnoticed | Golden stills for each 3D primitive, with a tolerance |

---

## 11. Open questions for the team

1. Is the **zero-FFI rule** a hard requirement for BloodFrame, or can it allow optional native hosts (like Bloodshot's Metal path) for speed?
2. Is the **primary user** a motion designer, a developer generating videos in batch, or an AI agent? The answer decides whether the GUI or the CLI gets priority.
3. Which **target output** matters most: 1080p social video, 4K product shots, or data-driven charts?
4. Should BloodFrame **track Bloodshot's Blood version** (0.0.23) or stay on 0.0.25, and who owns that decision?
5. Do we want to be **compatible with Bloodshot's `.blood` films**, or keep the two projects separate?

---

## 12. Sources (repository files)

All claims in this report come from these files:

- Bloodshot: `README.md`, `ARCHITECTURE.md`, `AGENTS.md`, `docs/setup.md`, `scripts/bloodshot`, `scripts/install-toolchain.sh`, `scripts/lib/build.sh`, `scripts/BLOOD_SHA`, `.github/workflows/check.yml`, `skills/bloodshot/references/engine.md`, `skills/bloodshot/references/sim-limits.md`, `perf/results.jsonl`, `blood-lint.json`, `LICENSE`.
- BloodFrame: `README.md`, `BUILD_PLAN.md`, `CONTEXT.md`, `docs/COMPARISON.md`, `core/mesh3d.blood`, `core/camera.blood`, `core/canvas.blood`, `core/post_fx.blood`, `core/layer_fx.blood`, `core/encoders.blood`, `.github/workflows/ci.yml`, `NOTICE.md`.

Commands run in the analysis sandbox:

- `git clone --depth 1 https://github.com/anomalyco/bloodshot.git` (succeeded)
- `./scripts/bloodshot static` (passed, exit 0)
- `./scripts/bloodshot setup --no-oidn` (failed: toolchain download blocked by sandbox network allowlist)
