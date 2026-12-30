---
name: bloodframe-video
description: Drive blood-video-engine (BloodFrame) end to end — check readiness, write or generate validated scene JSON, inspect contact sheets and occlusion with --pick, render transparent or opaque drafts and libx264 masters, run smoothness/layout/alpha/picture checks, and verify determinism and audio quality.
---

# BloodFrame (`blood-video-engine`) Agent Skill

Use this guide to produce, validate, inspect, and render deterministic programmatic videos with `blood-video-engine`. All Blood engine modules are pure zero-FFI Blood (`core/`, `codecs/`, `styles_engine/`, `films/`), paired with 100 MIT-licensed data style packs under `styles/`.

## Recommended Agent Workflow (Block → Check → Adjust → Render)

1. **Check environment readiness**
   ```sh
   ./engine-bin --doctor
   ```
   Confirm `ok: true` and inspect optional tools (`text_bridge`, `ffmpeg`, `ffprobe`) before rendering.

2. **Block: create or generate scene JSON**
   - Pick from 100 packs in `styles/INDEX.md` or built-in presets (`./engine-bin --config video.json --list-styles`), or start from `templates/{quote,product_promo,lower_third,bar_chart,smooth_showcase}.json`.
   - Browse supported layer kinds and example settings with `python3 tools/catalog.py [KIND | -s WORD]`.
   - Or generate a validated draft with the deterministic local planner (or `--provider openai` with `OPENAI_API_KEY`):
     ```sh
     python3 tools/scene_writer.py --prompt "Blueprint architecture overview" --aspect 16:9 --duration-s 8.0 --fps 30 --out out/scene.json
     ```
   - Make non-destructive variant tweaks with `python3 tools/render_set.py out/scene.json out/variant.mp4 --set style=neon --set layers.2.title=Updated`.

3. **Check: validate fields, layout, text bounds, timing, cues, and audio**
   ```sh
   python3 tools/check_fields.py out/scene.json
   python3 tools/verify_layout.py --text out/scene.json
   ./engine-bin --config out/scene.json --check-json
   ```
   Fix errors (exit `2` from `--check-json`) and review warnings (exit `1`: unknown keys, off-screen/overlapping cards, text overflowing card/screen widths, `--readcheck` hold-duration warnings, cue sync, or audio QA) before rendering video.

4. **Adjust: visual review & pixel/occlusion inspection**
   ```sh
   bash scripts/snapshot.sh --config out/scene.json --out out/snapshot.png --scale 0.5 --cols 3 --json
   ./engine-bin --config out/scene.json --pick 640,360,120
   ```
   Inspect `out/snapshot.png` for framing, contrast, typography, transitions (`cut_before` / `cut_after`), and caption clearance. Use `--pick X,Y,FRAME` whenever an element appears hidden, clipped, or out of z-order to identify the exact topmost layer touching `(X, Y)` at `FRAME`.

5. **Draft render (zero FFmpeg)**
   ```sh
   ./engine-bin --config out/scene.json --quality draft --scale 0.5 --pure-mp4 out/draft.mp4 --pure-qp 24
   ./engine-bin --probe-mp4 out/draft.mp4
   ```
   `--pure-mp4` writes a Constrained Baseline H.264 `+faststart` (`moov` before `mdat`) draft MP4 with 48 kHz stereo AAC-LC audio (192 kbps, `-1.0 dBTP` peak limiter) when `audio_enabled` is true and `--muted` is omitted. Use `--quality draft` (`shutter_samples=1, crf=26`), `standard` (`shutter_samples=3, shutter_deg=180, crf=19`), or `high` (`shutter_samples=5, shutter_deg=180, crf=15`).

6. **Final master render (`libx264` + `-14 LUFS` AAC, or transparent RGBA)**
   - Multi-core with segment & per-frame caching (supports `--resolution`, `--fps`, `--batch-json`, and `--full` parity bypass):
     ```sh
     bash scripts/render_parallel.sh --config out/scene.json --out out/final.mp4 --workers 4 --cache-dir out/cache --frame-cache out/fcache --crf 18 --preset fast
     ```
   - Single-command exporter (codecs, CSV batch, multi-aspect, preview HTML, stills, strips, alpha exports):
     ```sh
     bash render.sh out/final.mp4 out/scene.json --bt709 --crf 19
     bash render.sh out/overlay.webm out/scene.json --codec vp9 --transparent
     bash render.sh out/overlay.mov out/scene.json --codec prores --transparent
     ```
   - Zero-FFmpeg RGBA PNG/QOI sequence:
     ```sh
     ./engine-bin --config out/scene.json --transparent --export-seq out/frames --seq-fmt png
     ```
   Use `render.sh` or `scripts/render_parallel.sh` for final masters because `engine.h264` omits deblocking, CABAC, and B-frames.

7. **Verify smoothness, flashes, alpha, pictures, audio, and reproducibility**
   - Smoothness (dup runs, sudden jumps, flicker): `bash scripts/check_smooth.sh --video out/final.mp4 --json`
   - Whole-frame flash & loop seam check: `python3 tools/check_video.py --loop out/final.mp4`
   - Header probe (no `ffprobe` needed): `./engine-bin --probe-mp4 out/final.mp4`
   - Frame hashes (FNV-1a JSON): `./engine-bin --config out/scene.json --hashes out/hashes.json`
   - Audio loudness & cues: `./engine-bin --config out/scene.json --audio-qa` and `./engine-bin --config out/scene.json --cuecheck`
   - Architecture, layering, golden pictures & alpha regressions:
     ```sh
     bash scripts/check_architecture.sh
     bash scripts/check_layers.sh --report
     bash scripts/test_pictures.sh
     bash scripts/test_alpha_exports.sh
     bash scripts/verify_styles.sh
     ```
   - Optional interactive player: `python3 tools/studio_player.py --config out/scene.json --video out/final.mp4 --out out/studio.html`

## Lessons Learned (Block → Check → Adjust → Render)

- **Always regenerate `--text-cache` after reordering `layers[]`:** text sprites are keyed by layer index (`l{i}_title`, `l{i}_sub`). Reusing a stale `--text-cache` silently paints the wrong text onto layers. Always clear and rebuild via `--text-manifest` + `tools/text_bridge`, or let `render.sh` / `scripts/render_parallel.sh` manage a clean cache directory per run.
- **Avoid discontinuous `t * speed_mul` travel:** multiplying elapsed time by a changing speed causes instant position jumps (teleports) at keyframe boundaries. Use continuous C∞ integrated distance or `interpolate_hermite` (`core/interpolation.blood`) so velocity stays continuous across every frame.
- **Use symmetric `sin²(πu)` `dip_to_color` centered on cuts:** a one-way `dissolve` leaves frozen dark frames right before a hard scene snap. Place `dip_to_color` centered across the cut boundary so brightness dips down and rises smoothly back out.
- **Run full automated checks before final masters:** combine `tools/check_fields.py` (typos), `tools/verify_layout.py --text` (off-screen/overlap/text width overflows), `scripts/check_smooth.sh` (frozen runs, pops, strobe flicker), and `tools/check_video.py --loop` (flash density & loop seam jump) so defects are caught before expensive high-quality renders.
- **Diagnose occlusion with `--pick` and verify caches with `--full`:** when a layer disappears behind another, run `./engine-bin --config out/scene.json --pick X,Y,FRAME` instead of guessing z-order. After editing a scene with `--frame-cache` or `--cache-dir`, confirm cached output matches a clean `--full` render byte-for-byte.

## JSON Report Shapes & Exit Codes

- **`./engine-bin --doctor`** (exit `0` when required checks pass): `ok`, `version`, `checks[]` (`name`, `ok`, `detail`, `hint`, `optional`).
- **`./engine-bin --config PATH --check-json`**: exit `0` clean (`ok: true`), `1` warnings/findings (`ok: false`), `2` missing file/malformed JSON/invalid invocation. Keys: `ok`, `exit_code`, `errors[]`, `warnings[]`, `unsupported[]`, `config_summary` (`style`, `width`, `height`, `fps_num`, `fps_den`, `total_frames`, `duration_s`, `layers`, `audio_enabled`, `captions`), `readcheck`, `cuecheck`, `audio_qa` (`{status, checked, warnings}`).
- **`./engine-bin --config PATH --pick X,Y,FRAME`**: prints JSON `PickResult` (`x`, `y`, `frame`, `layer_index` with `-1` for background, `kind`, `title`, `shape`, `rgb_hex`). Rejects out-of-bounds `(X, Y)` or invalid format cleanly.
- **`./engine-bin --config PATH --review-frames`**: `total_frames`, `width`, `height`, `fps_num`, `fps_den`, `frames[]` (`frame`, `time_s`, `reason` such as `start`, `mid_shot:<kind>`, `cut_before:<tx>`, `transition:<tx>`, `cut_after:<tx>`, `end`).
- **`./engine-bin --probe-mp4 PATH`**: `ok`, `path`, `codec_name`, `width`, `height`, `sample_aspect_ratio`, `pix_fmt`, `color_range`, `color_space`, `avg_frame_rate`, `start_time`, `duration`, `format_name`, `keyframes[]`.
- **`bash scripts/snapshot.sh --config PATH --json`**: `ok`, `config`, `out`, `sheet_width`, `sheet_height`, `tile_width`, `tile_height`, `cols`, `rows`, `labeled`, `total_frames`, `count`, `frames[]`.
- **`bash scripts/check_smooth.sh --video PATH --json`**: exit `0` clean, `1` defect(s), `2` invalid args. Keys: `frames`, `transitions`, `dup_runs`, `jumps`, `flicker_events`, `pass`.
- **`python3 tools/check_fields.py CONFIG.json [...]`**: scans `pub` field names across `core/`, `styles_engine/`, `films/` (not per-struct). Exit `0` clean, `1` unknown keys.
- **`python3 tools/verify_layout.py [--text] SCENE.json [...]`**: checks declared boxes (`x`, `y`, `w`, `h`; chart `y` is baseline) and, with `--text`, real `text_bridge` sprite widths. Exit `0` no errors, `1` errors found.
- **`python3 tools/check_video.py [--loop] VIDEO [...]`**: checks >3 whole-frame flashes in 1s and, with `--loop`, last-to-first jump. Exit `0` clean, `1` findings.

## Verified Tool Reference

| Command | Purpose / Key Flags |
| :--- | :--- |
| `./engine-bin --config PATH --export-seq DIR --seq-fmt png\|bmp\|ppm\|qoi` | Pure-Blood zero-FFmpeg sequence export (`--transparent`, `--range A:B[:STEP]`, `--frame N`, `--scale F`, `--resolution`, `--fps`). |
| `./engine-bin --config PATH --pure-mp4 OUT.mp4 --pure-qp 12..51` | Pure-Blood draft H.264 + AAC-LC `+faststart` MP4 (`--muted`, `--quality draft\|standard\|high`; cannot combine with `--export-seq`). |
| `./engine-bin --config PATH --json-rows FILE [--output-pattern PAT]` | Batch JSON row rendering alongside `--csv-rows FILE`; also `--transparent`, `--rgba`, `--frame-cache DIR`, `--full`, `--resolution WxH\|720p\|1080p\|4k`, `--fps N`, `--pick X,Y,FRAME`. |
| `./engine-bin --config PATH --srt OUT.srt` / `--vtt OUT.vtt` | Export sidecar subtitles; `--readcheck`, `--events`, `--schema`, `--info`, `--list-styles`, `--list-fonts`, `--list-anims`, `--list-compositions`, `--list-videos`, `--credits`. |
| `bash render.sh OUT CONFIG [opts]` | Primary FFmpeg wrapper: `--transparent` (VP9 `yuva420p` WebM / ProRes 4444 `yuva444p10le` MOV / RGBA `png_seq`), `--style`, `--composition`, `--props`, `--env-file`, `--csv`, `--multi-aspect`, `--hashes`, `--preview`, `--codec`, `--crf`, `--scale`, `--frames`, `--every-nth`, `--no-overwrite`, `--muted`, `--grain`, `--bt709`, `--still`, `--poster`, `--sheet [COLS]`, `--strip A:B:STEP`. |
| `bash scripts/render_parallel.sh --config PATH --out PATH` | Multi-core chunked renderer: `--workers N`, `--cache-dir DIR`, `--frame-cache DIR`, `--full`, `--resolution SPEC`, `--fps N`, `--batch-json FILE`, `--out-pattern PATTERN`, `--crf N`, `--preset P`, `--scale F`, `--muted`. |
| `bash scripts/snapshot.sh --config PATH` | Contact-sheet PNG of `--review-frames`: `--out PATH`, `--scale F`, `--cols N`, `--json`. |
| `bash scripts/check_smooth.sh --video PATH` | Frame-to-frame smoothness check: `--max-jump FLOAT`, `--max-dup-run N`, `--max-flicker FLOAT`, `--ignore-fade-frames N`, `--json`. |
| `bash scripts/check_layers.sh [--report] [--strict]` | Phase 11 downward-only tier checker across `core/`, `styles_engine/`, `films/`, and `codecs/`. |
| `bash scripts/test_pictures.sh` / `bash scripts/test_alpha_exports.sh` | SSIM golden-picture regression (`tests/pictures/*.png`) and end-to-end RGBA alpha checks (PNG/WebM/ProRes 4444). |
| `bash scripts/check_architecture.sh` / `bash scripts/verify_styles.sh` | Enforce zero-FFI module boundaries and verify 100/100 `styles/hashes.json` baselines. |
| `bash scripts/transcribe.sh` | Optional Whisper.cpp wrapper: `--input MEDIA`, `--out PATH`, `--format srt\|vtt\|json`, `--model PATH`, `--language CODE`, `--from-whisper-json FILE` (alias `--mock-json`), `--dry-run`. |
| `python3 tools/catalog.py [KIND \| -s WORD]` | List layer kinds from `--schema` with example settings from bundled scenes. |
| `python3 tools/render_set.py SCENE.json OUT.mp4 --set PATH=VALUE` | Non-destructive override render failing loudly on missing paths. |
| `python3 tools/check_fields.py` / `tools/verify_layout.py --text` / `tools/check_video.py --loop` | Pre-render typo, box/text overflow, flash, and loop-seam checks. |
| `python3 tools/scene_writer.py --prompt TEXT` | Prompt to validated scene JSON: `--out PATH`, `--style SLUG`, `--aspect 16:9\|9:16\|1:1`, `--duration-s F`, `--fps N`, `--provider auto\|local\|openai`, `--validate-bin PATH`. |
| `python3 tools/studio_player.py --config PATH --out PATH` | Self-contained HTML5 Studio player: `--video MP4`, `--engine PATH`, `--styles-dir DIR`, `--scale F`, `--max-frames N`, `--title TEXT`, `--external-video`. |
| `python3 tools/render_api.py` | Stdlib HTTP job queue API: `--host 127.0.0.1`, `--port 8787`, `--workers 2`, `--work-dir ./out/api_jobs`, `--engine ./engine-bin`. |
