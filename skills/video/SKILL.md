---
name: bloodframe-video
description: Drive blood-video-engine (BloodFrame) end to end — check readiness, write or generate validated scene JSON, inspect contact-sheet snapshots, render zero-FFmpeg draft MP4s or libx264 masters, generate captions, and verify output determinism and audio quality.
---

# BloodFrame (`blood-video-engine`) Agent Skill

Use this guide to produce, validate, preview, and render deterministic programmatic videos with `blood-video-engine`. All Blood engine modules are pure zero-FFI Blood (`core/`, `codecs/`, `styles_engine/`, `films/`), with 100 MIT-licensed data style packs under `styles/`.

## Recommended Agent Workflow

1. **Check environment readiness**
   ```sh
   ./engine-bin --doctor
   ```
   Confirm `ok: true` and inspect optional tools (`text_bridge`, `ffmpeg`, `ffprobe`) before rendering.

2. **Create or generate scene JSON**
   - Pick from 100 packs in `styles/INDEX.md` or 24 built-in presets (`./engine-bin --config video.json --list-styles`), or start from `templates/{quote,product_promo,lower_third,bar_chart}.json`.
   - Or generate a validated draft with the local deterministic planner (or `--provider openai` with `OPENAI_API_KEY`):
     ```sh
     python3 tools/scene_writer.py --prompt "Blueprint architecture overview" --aspect 16:9 --duration-s 8.0 --fps 30 --out out/scene.json
     ```

3. **Validate keys, schema, timing, cues, and audio**
   ```sh
   python3 tools/check_fields.py out/scene.json
   ./engine-bin --config out/scene.json --check-json
   ```
   Fix errors (exit `2`) and review warnings (exit `1`: unknown layer kinds, missing assets, `--readcheck` hold-duration warnings, cue sync, or audio QA) until clean or explicitly accepted.

4. **Visual review via contact sheet snapshot**
   ```sh
   bash scripts/snapshot.sh --config out/scene.json --out out/snapshot.png --scale 0.5 --cols 3 --json
   ```
   Inspect `out/snapshot.png` directly to verify framing, contrast, typography, transitions (`cut_before` / `cut_after`), and caption clearance before spending time on a full render.

5. **Draft render (zero FFmpeg)**
   ```sh
   ./engine-bin --config out/scene.json --scale 0.5 --pure-mp4 out/draft.mp4 --pure-qp 24
   ./engine-bin --probe-mp4 out/draft.mp4
   ```
   `--pure-mp4` writes a Constrained Baseline H.264 `+faststart` (`moov` before `mdat`) draft MP4 with 48 kHz stereo AAC-LC audio (192 kbps, `-1.0 dBTP` peak limiter) when `audio_enabled` is true and `--muted` is omitted. Add `--muted` for video-only output.

6. **Final master render (`libx264` + `-14 LUFS` AAC)**
   - Multi-core with SHA-256 segment cache:
     ```sh
     bash scripts/render_parallel.sh --config out/scene.json --out out/final.mp4 --workers 4 --cache-dir out/cache --crf 18 --preset fast
     ```
   - Single-command exporter (codecs, CSV batch, multi-aspect, preview HTML, stills, strips):
     ```sh
     bash render.sh out/final.mp4 out/scene.json --bt709 --crf 19
     ```
   Use `render.sh` or `scripts/render_parallel.sh` for final masters because `engine.h264` omits deblocking, CABAC, and B-frames.

7. **Verify output, smoothness, audio, and reproducibility**
   - Header probe (no `ffprobe` needed): `./engine-bin --probe-mp4 out/final.mp4`
   - Frame hashes (FNV-1a JSON): `./engine-bin --config out/scene.json --hashes out/hashes.json`
   - Audio loudness & cues: `./engine-bin --config out/scene.json --audio-qa` and `./engine-bin --config out/scene.json --cuecheck`
   - Optional interactive player: `python3 tools/studio_player.py --config out/scene.json --video out/final.mp4 --out out/studio.html`
   - Performance & determinism checks: `bash scripts/bench_costs.sh --config out/scene.json --frames 15 --scale 0.5 --json` and `bash scripts/test_determinism.sh`

## JSON Report Shapes & Exit Codes

- **`./engine-bin --doctor`** (exit `0` when required checks pass)
  - Keys: `ok` (bool), `version` (str), `checks[]` (`name`, `ok`, `detail`, `hint`, `optional`).
- **`./engine-bin --config PATH --check-json`**
  - Exit `0`: clean (`ok: true`, `exit_code: 0`).
  - Exit `1`: warnings/findings present (`ok: false`, `exit_code: 1`).
  - Exit `2`: missing file, malformed JSON, or invalid invocation (`exit_code: 2`).
  - Keys: `ok`, `exit_code`, `errors[]`, `warnings[]`, `unsupported[]`, `config_summary` (`style`, `width`, `height`, `fps_num`, `fps_den`, `total_frames`, `duration_s`, `layers`, `audio_enabled`, `captions`), `readcheck`, `cuecheck`, `audio_qa` (each `{status, checked, warnings}`).
- **`python3 tools/check_fields.py CONFIG.json [...]`**
  - Scans all `pub` field names across `core/`, `styles_engine/`, and `films/` to catch typos (skips flat string-only `--props` files). Exit `0` clean, `1` if unknown keys are found.
- **`./engine-bin --config PATH --review-frames`**
  - Keys: `total_frames`, `width`, `height`, `fps_num`, `fps_den`, `frames[]` (`frame`, `time_s`, `reason` such as `start`, `mid_shot:<kind>`, `cut_before:<tx>`, `transition:<tx>`, `cut_after:<tx>`, `end`).
- **`./engine-bin --probe-mp4 PATH`**
  - Keys: `ok`, `path`, `codec_name`, `width`, `height`, `sample_aspect_ratio`, `pix_fmt`, `color_range`, `color_space`, `avg_frame_rate`, `start_time`, `duration`, `format_name`, `keyframes[]`. Exits non-zero on missing/corrupt MP4.
- **`bash scripts/snapshot.sh --config PATH --json`**
  - Keys: `ok`, `config`, `out`, `sheet_width`, `sheet_height`, `tile_width`, `tile_height`, `cols`, `rows`, `labeled`, `total_frames`, `count`, `frames[]`.

## Verified Tool Reference

| Command | Purpose / Key Flags |
| :--- | :--- |
| `./engine-bin --config PATH --export-seq DIR --seq-fmt png\|bmp\|ppm\|qoi` | Pure-Blood zero-FFmpeg frame sequence export (`--range A:B[:STEP]`, `--frame N`, `--scale F`). |
| `./engine-bin --config PATH --pure-mp4 OUT.mp4 --pure-qp 12..51` | Pure-Blood draft H.264 + AAC-LC `+faststart` MP4 (`--muted` for video-only; cannot combine with `--export-seq`). |
| `./engine-bin --config PATH --srt OUT.srt` / `--vtt OUT.vtt` | Export sidecar subtitles; `--readcheck`, `--events`, `--schema`, `--info`, `--list-fonts`, `--list-anims`. |
| `bash render.sh OUT CONFIG [opts]` | Primary FFmpeg wrapper: `--style`, `--composition`, `--props`, `--env-file`, `--csv`, `--multi-aspect`, `--hashes`, `--preview`, `--codec`, `--crf`, `--scale`, `--frames`, `--every-nth`, `--no-overwrite`, `--muted`, `--grain`, `--bt709`, `--still`, `--poster`, `--sheet [COLS]`, `--strip A:B:STEP`. |
| `bash scripts/render_parallel.sh --config PATH --out PATH` | Multi-core chunked renderer: `--workers N`, `--cache-dir DIR`, `--crf N`, `--preset P`, `--scale F`, `--muted`. |
| `bash scripts/snapshot.sh --config PATH` | Contact-sheet PNG of `--review-frames`: `--out PATH`, `--scale F`, `--cols N`, `--json`. |
| `bash scripts/transcribe.sh` | Optional Whisper.cpp wrapper: `--input MEDIA`, `--out PATH`, `--format srt\|vtt\|json`, `--model PATH`, `--language CODE`, `--from-whisper-json FILE` (alias `--mock-json`), `--dry-run`. |
| `python3 tools/scene_writer.py --prompt TEXT` | Prompt to validated scene JSON: `--out PATH`, `--style SLUG`, `--aspect 16:9\|9:16\|1:1`, `--duration-s F`, `--fps N`, `--provider auto\|local\|openai`, `--validate-bin PATH`. |
| `python3 tools/studio_player.py --config PATH --out PATH` | Self-contained HTML5 Studio player: `--video MP4`, `--engine PATH`, `--styles-dir DIR`, `--scale F`, `--max-frames N`, `--title TEXT`, `--external-video`. |
| `python3 tools/render_api.py` | Stdlib HTTP job queue API: `--host 127.0.0.1`, `--port 8787`, `--workers 2`, `--work-dir ./out/api_jobs`, `--engine ./engine-bin`. |
| `bash scripts/check_architecture.sh` / `bash scripts/verify_styles.sh` | Enforce zero-FFI module boundaries and verify 100/100 `styles/hashes.json` baselines. |
