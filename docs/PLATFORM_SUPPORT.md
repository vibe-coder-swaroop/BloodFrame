# Platform & Toolchain Support (`blood 0.0.25`)

Snapshot of what **Blood `0.0.25`** (store vintage `#e480e909`) ships in `std` / `pkg/` relative to this repository's **zero-C-FFI** Blood core rule and remaining roadmap items.

## Capability Matrix

| Area | Blood Module(s) | C FFI (`extern service`) | Current Support | Repo Status / Alternative |
| :--- | :--- | :---: | :--- | :--- |
| Parallel batch execution | `std.tasks` (`PoolTasks`, `par_map`, `par_for`) | None | Pure Blood; real multi-core pool natively, inline (`width() == 1`) on `wasm32` | Ready for in-process frame batching; multi-process rendering lives in `scripts/render_parallel.sh` today |
| Desktop UI & web wire surface | `pkg/ui`, `pkg/ui.app`, `pkg/ui.web` | **Yes** (`allow_ffi: true`) | Native window/platform hosts + wire-format `Surface<Msg>` backed by `ui.Scene`/`ui.Window` | **Deferred** from zero-FFI core; interactive preview uses `tools/studio_player.py` (self-contained HTML5) |
| GPU acceleration | `pkg/gpu` | None | Host-agnostic types + **`Gpu.Sim()`** simulator (`SimGpuTape`) only; **no Vulkan/Metal/WGPU backend yet** | Not yet usable for hardware-accelerated rendering |
| Shaders | `pkg/shader` | None | WGSL lexer/parser/validator + **CPU** renderers (`Shader.render_cpu`, `Shader.render_frame`) | CPU-only today; `enum shader.Runs { Anywhere, GpuOnly }` |
| WebAssembly | `blood build --target ...` | N/A (depends on deps) | `wasm32-wasip1` and `wasm32-unknown-unknown --emit cdylib`; SIMD128 on by default; `Stdio` only on WASI | Needs a separate pure-bytes/`Stdio` entry (current `core/main.blood` uses `std.sys.Fs`) |
| Image encoding | `pkg/image` | None | Pure-Blood `png`, `bmp`, `ppm`, `qoi`, `jpeg`, `webp`, and **single-frame** `gif` encoders | Can replace FFmpeg for still frames; animated GIF decode-only (`gif_open`/`gif_next`) |
| Lossless media codecs | `pkg/ffv1`, `pkg/flac` | None | Pure-Blood early `ffv1.encode` / `ffv1.Encoder` and `flac.encode` / `flac.Encoder` | Candidate building blocks for future Phase 8 FFmpeg-free exports |

## Details

### 1. Parallelism (`std.tasks`)
Signatures verified in `std.sig` (lines 6420–6461):
- Service and layers: `service std.tasks.Tasks`, `layer std.tasks.PoolTasks: Tasks`, `layer std.tasks.Tasks.Deterministic: Tasks`, `layer std.tasks.SimClock: std.sys.Clock`.
- Helpers:
  - `std.tasks.par_map<T: ?Discard, U>(items: [T], f: T -> U from {}) -> Vec<U> needs { Tasks }`
  - `std.tasks.par_for<T>(items: [T], f: T -> () from {}) needs { Tasks }`
  - `std.tasks.parallel_for(workers: u64, f: u64 -> () from {}) needs { Tasks }`
  - `std.tasks.run_workers<T>(workers: u64, run_one: u64 -> T from {}) -> Vec<T> needs { Tasks }`
  - `std.tasks.par_for_chunks_mut`, `std.tasks.par_map_dynamic`, `std.tasks.for_n_bounded`, `std.tasks.for_n_unordered`
- On `wasm32`, `Tasks.width()` returns `1` and `PoolTasks` executes inline (single-threaded).

**How pure-Blood batch rendering can adopt it:** keep `render_frame(...)` pure and read-only over preloaded assets/sprites/LUT/envelope, then map frame indices through `par_map` or `par_for_chunks_mut` inside a `provide { std.tasks.PoolTasks }` scope (returning ordered RGB buffers or encoding per-frame bytes before writing sequentially). Until then, `scripts/render_parallel.sh` provides multi-core segment rendering and SHA-256 chunk caching around `./engine-bin` and `ffmpeg`.

### 2. Desktop UI (`pkg/ui` & `pkg/ui.web`) — Deferred
`blood guide ui` requires C FFI capabilities in `package.blood`:
```blood
Dep { name: "ui", source: .Blood, allow_ffi: true, allow_callbacks: ["blood_ui_live_relayout_cb"] }
Dep { name: "ui.app", source: .Blood, allow_ffi: true }
```
`pkg.sig` declares `extern service` host bindings inside `ui`:
- `ui.desktop.KeychainSys` (`pkg.sig:14770`)
- `ui.desktop.DesktopSys` (`pkg.sig:14835`)
- `ui.WindowHost` (`pkg.sig:15379`)
- `ui.MacUnsafeHost` (`pkg.sig:15440`)
- `ui.terminal.KittyTransferSys` (`pkg.sig:16887`)
- `ui.WaylandHost` (`pkg.sig:17949`)

`pkg/ui.web` (`pkg.sig:17573+`) defines wire-format surface buffers (`SurfaceWire`, `FrameHeader`, `Surface<Msg>`, `write_header`, `Surface.step`, `Surface.edit`), but `Surface<Msg>` wraps `ui.Scene<Msg>` and `ui.Window`, pulling in the `pkg/ui` FFI boundary.

**Why deferred:** this repository keeps its Blood package at **zero C FFI** (enforced by keeping `allow_ffi` and `extern service` out of `package.blood` and all `.blood` sources).

**Current alternative:** `tools/studio_player.py` generates a zero-dependency, self-contained HTML5 Studio & Timeline Player (MP4 or `--range` frames, scrubber, playback speed `0.25x`–`2x`, layer/caption inspector, light/dark themes, and style-pack metadata from `styles/*/style.json`).

> Note: `blood guide ui` also mentions `pkg/tui` for retained-frame terminal UIs ("zero C, no `pkg/ui` desktop/GPU dependency").

### 3. GPU (`pkg/gpu`) & Shaders (`pkg/shader`)
Both packages ship with **0 `extern service` declarations** in `pkg.sig`.
- **`pkg/gpu`** (`pkg.sig:3774–3994`): defines host-agnostic cache/resource descriptors (`CacheKey`, `LruIndex`, `CacheHeader`, `BufferUsage`, `TextureUsage`, `BufferDesc`, `TextureDesc`, `RenderPipelineDesc`, `FrameRing`, `LeaseTracker`, `service gpu.Gpu`) and a test simulator (`service gpu.SimGpuTape`, `layer gpu.Gpu.Sim(): Gpu, SimGpuTape`). There is **no real Vulkan, Metal, or WGPU hardware backend** shipped in `0.0.25`.
- **`pkg/shader`** (`pkg.sig:11526–11544`): provides WGSL parsing/validation plus CPU fragment evaluation via:
  - `enum shader.Runs { Anywhere, GpuOnly }`
  - `shader.Shader.render_cpu(sh, vals, w, h, time, mut out)`
  - `shader.Shader.render_frame(sh, vals, frame, mut out)`

### 4. WebAssembly Targets
From `blood build --help` and `blood guide ffi`:
- Build flags:
  - `--target TRIPLE`
  - `--emit exe|dylib|cdylib|staticlib|ir`
  - `--opt 0|1|2|3|s|z`, `--lto off|thin|full`, `-o OUT`
- Supported WebAssembly invocations:
  - WASI executable: `blood build app.main --target wasm32-wasip1 -o app.wasm`
  - Freestanding / host-imported module: `blood build app.main --target wasm32-unknown-unknown --emit cdylib -o app.wasm`
- Notes from `blood guide ffi`:
  - Single-threaded (`Tasks.width() == 1`; `PoolTasks` runs inline).
  - **WASI provides `std.sys.Stdio` only** (no `std.sys.Fs`).
  - SIMD128 is enabled by default (`BLOOD_CPU=-mno-simd128` disables it).
  - Linker flags supported for WASM: `--allow-undefined`, `--export-memory`, `-L<dir>` (or override linker via `BLOOD_WASM_LD`). `-pthread` and `-Wl,-rpath,<dir>` are native-only.
  - Modules using `extern service` + `ffi.symbols` with `--allow-undefined` require their own package.
  - Calling `__wasm_call_ctors()` once if exported and using `e.blood_alloc(n, 16) >>> 0` / `e.blood_free(p, n)` manages host scratch memory.

**Constraint for this engine:** `core/main.blood` currently requires `std.sys.Fs` to load scene JSON, external SRTs, `style_file`, `styles/<slug>/style.json` packs, and CSV rows (see `load_captions`, `build_style_registry`, and config loading in `core/main.blood`). Compiling to `wasm32-wasip1` or `wasm32-unknown-unknown` requires a separate entry point reading config/assets from `Stdio` or an in-memory byte buffer.

### 5. Pure-Blood Image & Early Media Encoders
All verified with **0 `extern service` declarations** in `pkg.sig`:

- **`pkg/image` encoders**:
  - `image.png_encode(source: Image) -> Vec<u8>` (`:6758`) and `image.png.encode(source: view image.Image)` (`:6920`)
  - `image.bmp_encode(source: view Image) -> Vec<u8>` (`:6754`)
  - `image.ppm_encode(source: view Image) -> Vec<u8>` (`:7012`)
  - `image.qoi_encode(source: view Image) -> Vec<u8>` (`:7032`)
  - `image.jpeg_encode(source: Image, quality: u32)` / `image.jpeg_encode_420` (`:6793–6794`, `:6805–6806`)
  - `image.gif_encode(source: view Image) -> Vec<u8>` (`:6792`) — **single-frame only** (`gif_open` / `gif_next` at `:6790–6791` are decode-only)
  - `image.webp_encode(source: view Image) -> Vec<u8>` (`:7134`)
- **Early `pkg/ffv1` (lossless video)** (`:3397–3420`):
  - `ffv1.Encoder.new`, `ffv1.Encoder.encode_into`, `ffv1.Encoder.encode`, and `ffv1.encode(size, yuv420p)`
  - Pixel formats include `Gray8`, `Yuv420p`, `Yuv422p`, `Yuv444p`, `Rgb8`, `Rgba8`, and 10/12/16-bit variants.
- **Early `pkg/flac` (lossless audio)** (`:3423–3433`):
  - `flac.Encoder.new`, `flac.Encoder.encode_frame_into`, `flac.Encoder.encode_frame`, and `flac.encode(format, pcm_le)`.

FFmpeg remains required today for H.264/AAC MP4 muxing, animated GIF export, and MP3/AAC input decoding.

## Verification Commands

Run these read-only checks locally with Blood on `PATH`:

```bash
export PATH="$HOME/.blood/bin:$PATH"

# Toolchain version and build flags (incl. --target TRIPLE)
blood --version
blood build --help

# Guides documenting pkg/ui allow_ffi requirements and wasm32 constraints
blood guide ui
blood guide ffi

# Confirm signatures directly in installed std.sig / pkg.sig
STD_SIG="$(dirname "$(command -v blood)")/share/skill/std.sig"
PKG_SIG="$(dirname "$(command -v blood)")/share/skill/pkg.sig"
sed -n '6454,6461p' "$STD_SIG"
grep -n 'extern service ui\.' "$PKG_SIG"
grep -n -E 'extern service (gpu|shader|image|ffv1|flac)\.' "$PKG_SIG" || echo "0 extern services"
grep -n -E 'image\.(png|bmp|ppm|qoi|jpeg|gif|webp)[._].*encode|ffv1\.encode|flac\.encode' "$PKG_SIG"
```
