#!/usr/bin/env python3
"""Zero-dependency HTML5 Studio & Timeline Player generator for blood-video-engine.

Builds a single self-contained HTML file from any scene JSON config plus either a
rendered MP4 (--video) or freshly rendered preview frames via engine-bin --range.
Includes semantic light/dark CSS tokens (prefers-color-scheme), responsive layout,
timeline scrubber with multi-track layer/caption bars, play/pause, speed control
(0.25x-2x), layer/caption inspector, and live style-pack switcher metadata pulled
read-only from styles/*/style.json.
"""

import argparse
import base64
import glob
import html
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple


DEFAULT_MAX_EMBED_BYTES = 25 * 1024 * 1024
DEFAULT_PREVIEW_FRAMES = 24


def safe_json_for_script(obj: Any) -> str:
    """Serialize JSON safely for inline <script> blocks."""
    raw = json.dumps(obj, ensure_ascii=False, separators=(",", ":"))
    return (
        raw.replace("</", "<\\/")
        .replace("\u2028", "\\u2028")
        .replace("\u2029", "\\u2029")
    )


def resolve_repo_root() -> Path:
    return Path(__file__).resolve().parent.parent


def resolve_binary(explicit: Optional[str], name: str, repo_root: Path) -> Optional[str]:
    if explicit:
        p = Path(explicit)
        return str(p.resolve()) if p.is_file() and os.access(p, os.X_OK) else None
    local = Path(name)
    if local.is_file() and os.access(local, os.X_OK):
        return str(local.resolve())
    sibling = repo_root / name
    if sibling.is_file() and os.access(sibling, os.X_OK):
        return str(sibling.resolve())
    return None


def resolve_dir(explicit: Optional[str], rel: str, repo_root: Path) -> Optional[Path]:
    if explicit:
        p = Path(explicit)
        return p.resolve() if p.is_dir() else None
    local = Path(rel)
    if local.is_dir():
        return local.resolve()
    sibling = repo_root / rel
    if sibling.is_dir():
        return sibling.resolve()
    return None


def load_styles(styles_dir: Optional[Path]) -> List[Dict[str, Any]]:
    """Read-only scan of styles/*/style.json metadata."""
    if not styles_dir or not styles_dir.is_dir():
        return []
    packs: List[Dict[str, Any]] = []
    pattern = str(styles_dir / "*" / "style.json")
    for path in sorted(glob.glob(pattern)):
        try:
            with open(path, "r", encoding="utf-8") as f:
                raw = json.load(f)
        except Exception:
            continue
        if not isinstance(raw, dict):
            continue
        slug = str(raw.get("slug") or Path(path).parent.name)
        packs.append(
            {
                "slug": slug,
                "name": str(raw.get("name") or slug),
                "category": str(raw.get("category") or "other"),
                "base": str(raw.get("base") or ""),
                "surface": str(raw.get("surface") or ""),
                "transition_default": str(raw.get("transition_default") or ""),
                "bg_top_hex": str(raw.get("bg_top_hex") or "#0f172a"),
                "bg_bottom_hex": str(raw.get("bg_bottom_hex") or "#1e293b"),
                "orb1_hex": str(raw.get("orb1_hex") or ""),
                "orb2_hex": str(raw.get("orb2_hex") or ""),
                "accent_hex": str(raw.get("accent_hex") or "#38bdf8"),
                "secondary_hex": str(raw.get("secondary_hex") or "#a78bfa"),
                "text_hex": str(raw.get("text_hex") or "#f8fafc"),
                "muted_text_hex": str(raw.get("muted_text_hex") or "#94a3b8"),
                "font_display": str(raw.get("font_display") or ""),
                "font_body": str(raw.get("font_body") or ""),
                "is_light": bool(raw.get("is_light", False)),
            }
        )
    return packs


def parse_scene_timing(scene: Dict[str, Any]) -> Tuple[int, int, int, int, int]:
    width = int(scene.get("width", 1280))
    height = int(scene.get("height", 720))
    fps_num = int(scene.get("fps_num", 30))
    fps_den = int(scene.get("fps_den", 1))
    if fps_den <= 0:
        fps_den = 1
    if fps_num <= 0:
        fps_num = 30

    total = 0
    explicit_dur = scene.get("duration_frames")
    if isinstance(explicit_dur, int) and explicit_dur > 0:
        total = explicit_dur
    for layer in scene.get("layers", []) if isinstance(scene.get("layers"), list) else []:
        if not isinstance(layer, dict):
            continue
        start = int(layer.get("from", 0) or 0)
        dur = int(layer.get("duration", 0) or 0)
        if start + dur > total:
            total = start + dur
    for cap in scene.get("captions", []) if isinstance(scene.get("captions"), list) else []:
        if not isinstance(cap, dict):
            continue
        end_ms = int(cap.get("end_ms", 0) or 0)
        end_frame = int((end_ms * fps_num + (1000 * fps_den - 1)) // (1000 * fps_den))
        if end_frame > total:
            total = end_frame
    if total <= 0:
        total = fps_num // fps_den
    return width, height, fps_num, fps_den, total


def probe_engine_info(engine_bin: str, config_path: str, scale: Optional[float]) -> Tuple[int, int, int, int, int]:
    cmd = [engine_bin, "--config", config_path]
    if scale is not None:
        cmd.extend(["--scale", str(scale)])
    cmd.append("--info")
    proc = subprocess.run(cmd, check=True, capture_output=True, text=True)
    parts = proc.stdout.strip().split()
    if len(parts) < 5:
        raise RuntimeError(f"Unexpected engine-bin --info output: {proc.stdout!r}")
    return int(parts[0]), int(parts[1]), int(parts[2]), int(parts[3]), int(parts[4])


def render_preview_frames(
    engine_bin: str,
    config_path: str,
    repo_root: Path,
    scale: Optional[float],
    max_frames: int,
) -> Tuple[List[Dict[str, Any]], int, int, int, int, int]:
    ffmpeg_bin = shutil.which("ffmpeg")
    if not ffmpeg_bin:
        raise RuntimeError("ffmpeg is required on PATH to encode preview frames")

    width, height, fps_num, fps_den, total = probe_engine_info(engine_bin, config_path, scale)
    step = max(1, total // max(1, max_frames))
    frame_indices = list(range(0, total, step))

    with tempfile.TemporaryDirectory(prefix="studio_prev_") as tmp:
        tmp_path = Path(tmp)
        text_args: List[str] = []
        text_bridge = resolve_binary(None, "tools/text_bridge", repo_root)
        fonts_dir = resolve_dir(None, "fonts", repo_root)
        if text_bridge:
            tc_dir = tmp_path / "text_cache"
            if tc_dir.exists():
                shutil.rmtree(tc_dir)
            tc_dir.mkdir(parents=True, exist_ok=True)
            mf_path = tmp_path / "manifest.txt"
            mf_cmd = [engine_bin, "--config", config_path]
            if scale is not None:
                mf_cmd.extend(["--scale", str(scale)])
            mf_cmd.extend(["--text-manifest", str(mf_path), "--text-cache", str(tc_dir)])
            subprocess.run(mf_cmd, check=True, stdout=subprocess.DEVNULL)
            subprocess.run(
                [text_bridge, str(mf_path), str(tc_dir), str(fonts_dir) if fonts_dir else "fonts"],
                check=True,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            text_args = ["--text-cache", str(tc_dir)]

        video_args: List[str] = []
        lv_cmd = [engine_bin, "--config", config_path]
        if scale is not None:
            lv_cmd.extend(["--scale", str(scale)])
        lv_cmd.append("--list-videos")
        lv_proc = subprocess.run(lv_cmd, check=False, capture_output=True, text=True)
        if lv_proc.returncode == 0 and lv_proc.stdout.strip():
            vc_dir = tmp_path / "video_cache"
            vc_dir.mkdir(parents=True, exist_ok=True)
            for line in lv_proc.stdout.splitlines():
                parts = line.split()
                if len(parts) < 3:
                    continue
                v_idx, v_src, v_nf = parts[0], parts[1], parts[2]
                sub = vc_dir / f"v{v_idx}"
                sub.mkdir(parents=True, exist_ok=True)
                subprocess.run(
                    [ffmpeg_bin, "-y", "-loglevel", "error", "-i", v_src, "-frames:v", v_nf, str(sub / "frame_%05d.png")],
                    check=True,
                )
            video_args = ["--video-cache", str(vc_dir)]

        eng_cmd = [engine_bin, "--config", config_path]
        if scale is not None:
            eng_cmd.extend(["--scale", str(scale)])
        eng_cmd.extend(text_args)
        eng_cmd.extend(video_args)
        eng_cmd.extend(["--range", f"0:{total}:{step}"])

        preview_w = min(640, width)
        ff_cmd = [
            ffmpeg_bin,
            "-y",
            "-loglevel",
            "error",
            "-f",
            "rawvideo",
            "-pix_fmt",
            "rgb24",
            "-s",
            f"{width}x{height}",
            "-i",
            "-",
            "-vf",
            f"scale={preview_w}:-2",
            "-q:v",
            "4",
            str(tmp_path / "f_%04d.jpg"),
        ]

        eng_proc = subprocess.Popen(eng_cmd, stdout=subprocess.PIPE)
        assert eng_proc.stdout is not None
        ff_proc = subprocess.Popen(ff_cmd, stdin=eng_proc.stdout)
        eng_proc.stdout.close()
        ff_rc = ff_proc.wait()
        eng_rc = eng_proc.wait()
        if eng_rc != 0:
            raise RuntimeError(f"engine-bin --range exited with status {eng_rc}")
        if ff_rc != 0:
            raise RuntimeError(f"ffmpeg preview encoding exited with status {ff_rc}")

        frames: List[Dict[str, Any]] = []
        jpegs = sorted(tmp_path.glob("f_*.jpg"))
        for idx, jp in enumerate(jpegs):
            b64 = base64.b64encode(jp.read_bytes()).decode("ascii")
            frame_no = frame_indices[idx] if idx < len(frame_indices) else idx * step
            frames.append({"frame": frame_no, "src": f"data:image/jpeg;base64,{b64}"})

    return frames, width, height, fps_num, fps_den, total


def normalize_layers(scene: Dict[str, Any], total: int) -> List[Dict[str, Any]]:
    raw_layers = scene.get("layers", [])
    if not isinstance(raw_layers, list):
        return []
    out: List[Dict[str, Any]] = []
    for i, layer in enumerate(raw_layers):
        if not isinstance(layer, dict):
            continue
        start = int(layer.get("from", 0) or 0)
        dur = int(layer.get("duration", max(1, total - start)) or 0)
        if dur < 0:
            dur = 0
        out.append(
            {
                "index": i,
                "kind": str(layer.get("kind") or "layer"),
                "from": start,
                "duration": dur,
                "end": start + dur,
                "title": str(layer.get("title") or ""),
                "subtitle": str(layer.get("subtitle") or ""),
                "text": str(layer.get("text") or ""),
                "anim": str(layer.get("anim") or ""),
                "spring": str(layer.get("spring") or ""),
                "color_hex": str(layer.get("color_hex") or ""),
                "screen_space": bool(layer.get("screen_space", False)),
                "raw": layer,
            }
        )
    return out


def normalize_captions(scene: Dict[str, Any]) -> List[Dict[str, Any]]:
    raw_caps = scene.get("captions", [])
    if not isinstance(raw_caps, list):
        return []
    out: List[Dict[str, Any]] = []
    for i, cap in enumerate(raw_caps):
        if not isinstance(cap, dict):
            continue
        out.append(
            {
                "index": i,
                "start_ms": int(cap.get("start_ms", 0) or 0),
                "end_ms": int(cap.get("end_ms", 0) or 0),
                "text": str(cap.get("text") or ""),
                "text_alt": str(cap.get("text_alt") or ""),
            }
        )
    return out


def build_html(payload: Dict[str, Any], title: str) -> str:
    esc_title = html.escape(title, quote=True)
    data_json = safe_json_for_script(payload)
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{esc_title} — Blood Studio Player</title>
<style>
  :root {{
    color-scheme: light dark;
    --bg: #f4f6fb;
    --surface: #ffffff;
    --surface-2: #eef2f8;
    --surface-3: #e2e8f0;
    --border: #d5dde9;
    --text: #0f172a;
    --text-muted: #526177;
    --accent: #0284c7;
    --accent-contrast: #ffffff;
    --accent-soft: rgba(2, 132, 199, 0.14);
    --playhead: #e11d48;
    --ok: #059669;
    --stage-bg: #0b1120;
    --shadow: 0 10px 30px rgba(15, 23, 42, 0.08);
    --radius: 12px;
    --mono: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
    --sans: ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
  }}
  @media (prefers-color-scheme: dark) {{
    :root:not([data-theme="light"]) {{
      --bg: #090d16;
      --surface: #111827;
      --surface-2: #172033;
      --surface-3: #222e47;
      --border: #28354f;
      --text: #f1f5f9;
      --text-muted: #94a3b8;
      --accent: #38bdf8;
      --accent-contrast: #082f49;
      --accent-soft: rgba(56, 189, 248, 0.16);
      --playhead: #fb7185;
      --ok: #34d399;
      --stage-bg: #050811;
      --shadow: 0 18px 46px rgba(0, 0, 0, 0.48);
    }}
  }}
  :root[data-theme="dark"] {{
    --bg: #090d16;
    --surface: #111827;
    --surface-2: #172033;
    --surface-3: #222e47;
    --border: #28354f;
    --text: #f1f5f9;
    --text-muted: #94a3b8;
    --accent: #38bdf8;
    --accent-contrast: #082f49;
    --accent-soft: rgba(56, 189, 248, 0.16);
    --playhead: #fb7185;
    --ok: #34d399;
    --stage-bg: #050811;
    --shadow: 0 18px 46px rgba(0, 0, 0, 0.48);
  }}
  * {{ box-sizing: border-box; }}
  html, body {{
    margin: 0;
    padding: 0;
    min-height: 100%;
    background: var(--bg);
    color: var(--text);
    font-family: var(--sans);
    font-size: 13px;
    line-height: 1.4;
  }}
  .app {{
    display: grid;
    grid-template-rows: auto 1fr auto;
    min-height: 100vh;
    max-width: 1600px;
    margin: 0 auto;
    padding: 12px;
    gap: 12px;
  }}
  .topbar {{
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: 10px;
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: var(--radius);
    padding: 10px 14px;
    box-shadow: var(--shadow);
  }}
  .brand {{
    display: flex;
    align-items: center;
    gap: 10px;
    min-width: 0;
  }}
  .brand-dot {{
    width: 12px;
    height: 12px;
    border-radius: 999px;
    background: var(--accent);
    box-shadow: 0 0 0 4px var(--accent-soft);
    flex-shrink: 0;
  }}
  .brand h1 {{
    margin: 0;
    font-size: 15px;
    font-weight: 700;
    letter-spacing: -0.01em;
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
  }}
  .meta-pills {{
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 6px;
  }}
  .pill {{
    display: inline-flex;
    align-items: center;
    gap: 5px;
    padding: 3px 9px;
    border-radius: 999px;
    background: var(--surface-2);
    border: 1px solid var(--border);
    color: var(--text-muted);
    font-family: var(--mono);
    font-size: 11px;
  }}
  .pill.active-style {{
    color: var(--text);
    border-color: var(--accent);
    background: var(--accent-soft);
  }}
  .workspace {{
    display: grid;
    grid-template-columns: minmax(0, 1fr) 370px;
    gap: 12px;
    min-height: 400px;
  }}
  .stage-card, .inspector-card, .timeline-card {{
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: var(--radius);
    box-shadow: var(--shadow);
    overflow: hidden;
  }}
  .stage-card {{
    display: flex;
    flex-direction: column;
  }}
  .stage-viewport {{
    position: relative;
    flex: 1;
    min-height: 280px;
    display: flex;
    align-items: center;
    justify-content: center;
    padding: 18px;
    background: radial-gradient(circle at 20% 15%, var(--preview-top, #111827), var(--preview-bottom, var(--stage-bg)));
    transition: background 0.25s ease;
  }}
  .media-frame {{
    position: relative;
    display: inline-flex;
    max-width: 100%;
    max-height: 60vh;
    border-radius: 10px;
    overflow: hidden;
    border: 1px solid rgba(255, 255, 255, 0.14);
    box-shadow: 0 22px 60px rgba(0, 0, 0, 0.45);
    background: #000;
  }}
  .media-frame video, .media-frame img {{
    display: block;
    max-width: 100%;
    max-height: 58vh;
    width: auto;
    height: auto;
  }}
  .caption-overlay {{
    position: absolute;
    left: 50%;
    bottom: 14px;
    transform: translateX(-50%);
    max-width: 88%;
    padding: 6px 12px;
    border-radius: 8px;
    background: rgba(9, 13, 22, 0.78);
    color: #f8fafc;
    border: 1px solid var(--preview-accent, rgba(56, 189, 248, 0.65));
    font-size: 13px;
    font-weight: 600;
    text-align: center;
    pointer-events: none;
    backdrop-filter: blur(6px);
  }}
  .caption-overlay .alt {{
    display: block;
    font-size: 11px;
    font-weight: 500;
    opacity: 0.86;
    margin-top: 2px;
  }}
  .caption-overlay:empty {{ display: none; }}
  .transport {{
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
    padding: 10px 14px;
    border-top: 1px solid var(--border);
    background: var(--surface-2);
  }}
  .btn-group {{
    display: flex;
    align-items: center;
    gap: 6px;
  }}
  button, select, input[type="search"] {{
    font-family: var(--sans);
    font-size: 12px;
    color: var(--text);
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: 8px;
    padding: 6px 10px;
  }}
  button {{
    cursor: pointer;
    font-weight: 600;
    transition: background 0.12s ease, border-color 0.12s ease;
  }}
  button:hover {{
    background: var(--surface-3);
  }}
  button.primary {{
    background: var(--accent);
    color: var(--accent-contrast);
    border-color: transparent;
  }}
  button.primary:hover {{
    filter: brightness(1.06);
  }}
  button.active {{
    background: var(--accent-soft);
    border-color: var(--accent);
    color: var(--text);
  }}
  .timecode {{
    font-family: var(--mono);
    font-size: 12px;
    color: var(--text);
    white-space: nowrap;
  }}
  .timecode span {{
    color: var(--text-muted);
  }}
  .inspector-card {{
    display: flex;
    flex-direction: column;
    max-height: 68vh;
  }}
  .tabs {{
    display: grid;
    grid-template-columns: repeat(4, 1fr);
    border-bottom: 1px solid var(--border);
    background: var(--surface-2);
  }}
  .tab-btn {{
    border: 0;
    border-bottom: 2px solid transparent;
    border-radius: 0;
    background: transparent;
    padding: 10px 6px;
    font-size: 11px;
    font-weight: 700;
    color: var(--text-muted);
  }}
  .tab-btn.active {{
    color: var(--text);
    background: var(--surface);
    border-bottom-color: var(--accent);
  }}
  .inspector-tools {{
    padding: 8px 10px;
    border-bottom: 1px solid var(--border);
    display: flex;
    gap: 6px;
  }}
  .inspector-tools input[type="search"], .inspector-tools select {{
    flex: 1;
    min-width: 0;
  }}
  .inspector-body {{
    flex: 1;
    overflow-y: auto;
    padding: 10px;
    display: flex;
    flex-direction: column;
    gap: 8px;
  }}
  .item-card {{
    padding: 9px 10px;
    border: 1px solid var(--border);
    border-radius: 9px;
    background: var(--surface-2);
    cursor: pointer;
    transition: border-color 0.12s ease, background 0.12s ease;
  }}
  .item-card:hover {{
    border-color: var(--accent);
  }}
  .item-card.live {{
    border-color: var(--accent);
    background: var(--accent-soft);
  }}
  .item-head {{
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 6px;
    margin-bottom: 3px;
  }}
  .item-title {{
    font-weight: 700;
    font-size: 12px;
    display: flex;
    align-items: center;
    gap: 6px;
    min-width: 0;
  }}
  .badge {{
    display: inline-block;
    padding: 1px 6px;
    border-radius: 5px;
    background: var(--surface-3);
    font-family: var(--mono);
    font-size: 10px;
    color: var(--text);
  }}
  .item-meta {{
    font-family: var(--mono);
    font-size: 10px;
    color: var(--text-muted);
    white-space: nowrap;
  }}
  .item-sub {{
    font-size: 11px;
    color: var(--text-muted);
    word-break: break-word;
  }}
  .swatch-dot {{
    width: 10px;
    height: 10px;
    border-radius: 3px;
    border: 1px solid rgba(128, 128, 128, 0.35);
    flex-shrink: 0;
  }}
  .swatch-strip {{
    display: flex;
    gap: 4px;
    margin-top: 6px;
  }}
  .swatch-chip {{
    flex: 1;
    height: 8px;
    border-radius: 4px;
    border: 1px solid rgba(128, 128, 128, 0.25);
  }}
  .cli-box {{
    margin-top: 6px;
    padding: 8px;
    border-radius: 8px;
    background: var(--surface);
    border: 1px solid var(--border);
    font-family: var(--mono);
    font-size: 10px;
    word-break: break-all;
    color: var(--text);
  }}
  pre.json-dump {{
    margin: 0;
    padding: 9px;
    border-radius: 8px;
    background: var(--surface-2);
    border: 1px solid var(--border);
    font-family: var(--mono);
    font-size: 10px;
    overflow-x: auto;
    white-space: pre-wrap;
    word-break: break-word;
  }}
  .timeline-card {{
    padding: 12px 14px;
    display: flex;
    flex-direction: column;
    gap: 10px;
  }}
  .scrubber-row {{
    display: flex;
    align-items: center;
    gap: 10px;
  }}
  .scrubber-row input[type="range"] {{
    flex: 1;
    accent-color: var(--accent);
    cursor: pointer;
  }}
  .ruler {{
    position: relative;
    height: 18px;
    margin-left: 128px;
    border-bottom: 1px solid var(--border);
    font-family: var(--mono);
    font-size: 10px;
    color: var(--text-muted);
  }}
  .ruler-tick {{
    position: absolute;
    top: 0;
    transform: translateX(-50%);
    white-space: nowrap;
  }}
  .tracks {{
    position: relative;
    display: flex;
    flex-direction: column;
    gap: 4px;
    max-height: 220px;
    overflow-y: auto;
  }}
  .track-row {{
    display: grid;
    grid-template-columns: 120px minmax(0, 1fr);
    align-items: center;
    gap: 8px;
  }}
  .track-label {{
    font-family: var(--mono);
    font-size: 10px;
    color: var(--text-muted);
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
  }}
  .track-lane {{
    position: relative;
    height: 20px;
    border-radius: 6px;
    background: var(--surface-2);
    border: 1px solid var(--border);
    overflow: hidden;
  }}
  .track-bar {{
    position: absolute;
    top: 2px;
    bottom: 2px;
    border-radius: 4px;
    padding: 0 5px;
    font-size: 10px;
    font-weight: 600;
    color: #fff;
    display: flex;
    align-items: center;
    overflow: hidden;
    white-space: nowrap;
    text-overflow: ellipsis;
    cursor: pointer;
    opacity: 0.88;
  }}
  .track-bar:hover, .track-bar.live {{
    opacity: 1;
    outline: 2px solid var(--text);
    outline-offset: -2px;
  }}
  .playhead-line {{
    position: absolute;
    top: 0;
    bottom: 0;
    width: 2px;
    background: var(--playhead);
    pointer-events: none;
    z-index: 5;
  }}
  .empty-state {{
    padding: 18px;
    text-align: center;
    color: var(--text-muted);
    font-size: 12px;
  }}
  @media (max-width: 960px) {{
    .workspace {{
      grid-template-columns: 1fr;
    }}
    .inspector-card {{
      max-height: 460px;
    }}
    .ruler {{
      margin-left: 96px;
    }}
    .track-row {{
      grid-template-columns: 88px minmax(0, 1fr);
    }}
  }}
</style>
</head>
<body>
<div class="app">
  <header class="topbar">
    <div class="brand">
      <div class="brand-dot" id="brandDot"></div>
      <h1 id="studioTitle">{esc_title}</h1>
    </div>
    <div class="meta-pills">
      <span class="pill" id="metaRes"></span>
      <span class="pill" id="metaFps"></span>
      <span class="pill" id="metaDur"></span>
      <span class="pill" id="metaMode"></span>
      <span class="pill active-style" id="metaStyle"></span>
      <button id="themeBtn" type="button" title="Cycle theme (auto / dark / light)">Theme: Auto</button>
    </div>
  </header>

  <main class="workspace">
    <section class="stage-card">
      <div class="stage-viewport" id="stageViewport">
        <div class="media-frame" id="mediaFrame"></div>
        <div class="caption-overlay" id="captionOverlay"></div>
      </div>
      <div class="transport">
        <div class="btn-group">
          <button id="prevBtn" type="button" title="Previous frame (Left arrow)">&#9664;</button>
          <button id="playBtn" type="button" class="primary" title="Play / Pause (Space)">Play</button>
          <button id="nextBtn" type="button" title="Next frame (Right arrow)">&#9654;</button>
          <button id="loopBtn" type="button" class="active" title="Toggle loop">Loop</button>
          <button id="muteBtn" type="button" title="Toggle audio mute">Mute</button>
        </div>
        <div class="timecode" id="timecode">00:00.000 <span>| F 0 / 0</span></div>
        <div class="btn-group">
          <label for="speedSel" style="font-size:11px;color:var(--text-muted)">Speed</label>
          <select id="speedSel" aria-label="Playback speed">
            <option value="0.25">0.25x</option>
            <option value="0.5">0.5x</option>
            <option value="0.75">0.75x</option>
            <option value="1" selected>1x</option>
            <option value="1.25">1.25x</option>
            <option value="1.5">1.5x</option>
            <option value="2">2x</option>
          </select>
          <button id="capToggleBtn" type="button" class="active" title="Toggle live caption overlay">Captions</button>
        </div>
      </div>
    </section>

    <aside class="inspector-card">
      <nav class="tabs" role="tablist">
        <button type="button" class="tab-btn active" data-tab="layers">Layers</button>
        <button type="button" class="tab-btn" data-tab="captions">Captions</button>
        <button type="button" class="tab-btn" data-tab="styles">Styles</button>
        <button type="button" class="tab-btn" data-tab="info">Config</button>
      </nav>
      <div class="inspector-tools" id="inspectorTools">
        <input id="searchInput" type="search" placeholder="Filter...">
        <select id="catSelect" style="display:none" aria-label="Filter style category"></select>
      </div>
      <div class="inspector-body" id="inspectorBody"></div>
    </aside>
  </main>

  <section class="timeline-card">
    <div class="scrubber-row">
      <span class="badge" id="tlStart">0f</span>
      <input id="scrubber" type="range" min="0" max="1" step="1" value="0" aria-label="Timeline scrubber">
      <span class="badge" id="tlEnd">0f</span>
    </div>
    <div class="ruler" id="ruler"></div>
    <div class="tracks" id="tracks"></div>
  </section>
</div>

<script id="studio-data" type="application/json">{data_json}</script>
<script>
(() => {{
  const DATA = JSON.parse(document.getElementById("studio-data").textContent);
  const fps = DATA.fps_num / DATA.fps_den;
  const total = Math.max(1, DATA.total_frames);
  const durationSec = total / fps;

  const state = {{
    frame: 0,
    playing: false,
    loop: true,
    muted: false,
    speed: 1,
    showCaptionOverlay: true,
    activeTab: "layers",
    selectedLayer: -1,
    selectedStyle: DATA.scene_style || "",
    search: "",
    category: "all",
    themeMode: 0, // 0 auto, 1 dark, 2 light
    rafId: null,
    lastTs: 0,
    accumSec: 0,
  }};

  const el = {{
    brandDot: document.getElementById("brandDot"),
    metaRes: document.getElementById("metaRes"),
    metaFps: document.getElementById("metaFps"),
    metaDur: document.getElementById("metaDur"),
    metaMode: document.getElementById("metaMode"),
    metaStyle: document.getElementById("metaStyle"),
    themeBtn: document.getElementById("themeBtn"),
    stageViewport: document.getElementById("stageViewport"),
    mediaFrame: document.getElementById("mediaFrame"),
    captionOverlay: document.getElementById("captionOverlay"),
    prevBtn: document.getElementById("prevBtn"),
    playBtn: document.getElementById("playBtn"),
    nextBtn: document.getElementById("nextBtn"),
    loopBtn: document.getElementById("loopBtn"),
    muteBtn: document.getElementById("muteBtn"),
    speedSel: document.getElementById("speedSel"),
    capToggleBtn: document.getElementById("capToggleBtn"),
    timecode: document.getElementById("timecode"),
    inspectorTools: document.getElementById("inspectorTools"),
    searchInput: document.getElementById("searchInput"),
    catSelect: document.getElementById("catSelect"),
    inspectorBody: document.getElementById("inspectorBody"),
    scrubber: document.getElementById("scrubber"),
    tlStart: document.getElementById("tlStart"),
    tlEnd: document.getElementById("tlEnd"),
    ruler: document.getElementById("ruler"),
    tracks: document.getElementById("tracks"),
  }};

  function fmtTime(sec) {{
    const s = Math.max(0, sec);
    const m = Math.floor(s / 60);
    const rem = s - m * 60;
    return String(m).padStart(2, "0") + ":" + rem.toFixed(3).padStart(6, "0");
  }}

  function kindColor(kind) {{
    const k = String(kind || "").toLowerCase();
    if (k.includes("bg") || k.includes("aurora") || k.includes("gradient")) return "#475569";
    if (k.includes("text") || k.includes("title") || k.includes("badge") || k.includes("lower")) return "#0284c7";
    if (k.includes("chart") || k.includes("meter") || k.includes("bar") || k.includes("ring")) return "#0d9488";
    if (k.includes("card") || k.includes("shape") || k.includes("svg")) return "#7c3aed";
    if (k.includes("camera")) return "#d97706";
    if (k.includes("flash") || k.includes("transition") || k.includes("wipe") || k.includes("dip")) return "#e11d48";
    if (k.includes("video") || k.includes("image") || k.includes("lottie")) return "#059669";
    return "#6366f1";
  }}

  function make(tag, cls, text) {{
    const node = document.createElement(tag);
    if (cls) node.className = cls;
    if (text !== undefined && text !== null) node.textContent = String(text);
    return node;
  }}

  // Media mount (MP4 video or preview frames).
  let videoEl = null;
  let imgEl = null;
  const isVideo = DATA.mode === "video";
  if (isVideo) {{
    videoEl = document.createElement("video");
    videoEl.src = DATA.video_src;
    videoEl.preload = "auto";
    videoEl.playsInline = true;
    videoEl.loop = state.loop;
    videoEl.playbackRate = state.speed;
    el.mediaFrame.appendChild(videoEl);
    videoEl.addEventListener("timeupdate", () => {{
      if (!videoEl.paused) {{
        state.frame = Math.min(total - 1, Math.max(0, Math.round(videoEl.currentTime * fps)));
        syncUi();
      }}
    }});
    videoEl.addEventListener("ended", () => {{
      if (!state.loop) {{
        state.playing = false;
        el.playBtn.textContent = "Play";
      }}
    }});
  }} else {{
    imgEl = document.createElement("img");
    imgEl.alt = "Rendered preview frame";
    el.mediaFrame.appendChild(imgEl);
    el.muteBtn.disabled = true;
  }}

  // Header metadata.
  el.metaRes.textContent = `${{DATA.width}}x${{DATA.height}}`;
  el.metaFps.textContent = `${{fps % 1 === 0 ? fps.toFixed(0) : fps.toFixed(2)}} fps`;
  el.metaDur.textContent = `${{durationSec.toFixed(2)}}s (${{total}}f)`;
  el.metaMode.textContent = isVideo ? "MP4" : `${{DATA.frames.length}} preview frames`;
  el.scrubber.max = String(total - 1);
  el.tlEnd.textContent = `${{total - 1}}f`;

  // Category dropdown for styles.
  const categories = ["all", ...Array.from(new Set(DATA.styles.map(s => s.category))).sort()];
  for (const cat of categories) {{
    const opt = document.createElement("option");
    opt.value = cat;
    opt.textContent = cat === "all" ? `All (${{DATA.styles.length}})` : cat;
    el.catSelect.appendChild(opt);
  }}

  function applyStylePreview(slug) {{
    state.selectedStyle = slug;
    const pack = DATA.styles.find(s => s.slug === slug);
    el.metaStyle.textContent = pack ? `Style: ${{pack.slug}}` : (slug ? `Style: ${{slug}}` : "Style: default");
    if (pack) {{
      el.stageViewport.style.setProperty("--preview-top", pack.bg_top_hex);
      el.stageViewport.style.setProperty("--preview-bottom", pack.bg_bottom_hex);
      el.stageViewport.style.setProperty("--preview-accent", pack.accent_hex);
      el.brandDot.style.background = pack.accent_hex;
    }} else {{
      el.stageViewport.style.removeProperty("--preview-top");
      el.stageViewport.style.removeProperty("--preview-bottom");
      el.stageViewport.style.removeProperty("--preview-accent");
      el.brandDot.style.background = "";
    }}
  }}
  applyStylePreview(state.selectedStyle);

  function frameToTimeSec(f) {{
    return Math.max(0, Math.min(durationSec, f / fps));
  }}

  function seekToFrame(f) {{
    state.frame = Math.max(0, Math.min(total - 1, Math.round(f)));
    if (isVideo && videoEl) {{
      videoEl.currentTime = Math.min(videoEl.duration || durationSec, frameToTimeSec(state.frame));
    }} else if (imgEl && DATA.frames.length > 0) {{
      let best = DATA.frames[0];
      for (const fr of DATA.frames) {{
        if (fr.frame <= state.frame) best = fr;
        else break;
      }}
      if (imgEl.src !== best.src) imgEl.src = best.src;
    }}
    syncUi();
  }}

  function stopFrameLoop() {{
    if (state.rafId !== null) {{
      cancelAnimationFrame(state.rafId);
      state.rafId = null;
    }}
  }}

  function stepFrameLoop(ts) {{
    if (!state.playing || isVideo) return;
    if (state.lastTs === 0) state.lastTs = ts;
    const dt = (ts - state.lastTs) / 1000;
    state.lastTs = ts;
    state.accumSec += dt * state.speed;
    const frameDur = 1 / fps;
    if (state.accumSec >= frameDur) {{
      const advance = Math.floor(state.accumSec / frameDur);
      state.accumSec -= advance * frameDur;
      let next = state.frame + advance;
      if (next >= total) {{
        if (state.loop) next = next % total;
        else {{
          next = total - 1;
          state.playing = false;
          el.playBtn.textContent = "Play";
        }}
      }}
      seekToFrame(next);
    }}
    if (state.playing) state.rafId = requestAnimationFrame(stepFrameLoop);
  }}

  function togglePlay() {{
    if (isVideo && videoEl) {{
      if (videoEl.paused) {{
        videoEl.playbackRate = state.speed;
        videoEl.loop = state.loop;
        videoEl.play().catch(() => {{}});
        state.playing = true;
        el.playBtn.textContent = "Pause";
      }} else {{
        videoEl.pause();
        state.playing = false;
        el.playBtn.textContent = "Play";
      }}
      return;
    }}
    state.playing = !state.playing;
    el.playBtn.textContent = state.playing ? "Pause" : "Play";
    if (state.playing) {{
      state.lastTs = 0;
      state.accumSec = 0;
      state.rafId = requestAnimationFrame(stepFrameLoop);
    }} else {{
      stopFrameLoop();
    }}
  }}

  function activeCaptionsAt(ms) {{
    return DATA.captions.filter(c => ms >= c.start_ms && ms <= c.end_ms);
  }}

  function updateCaptionOverlay(ms) {{
    el.captionOverlay.textContent = "";
    if (!state.showCaptionOverlay) return;
    const active = activeCaptionsAt(ms);
    if (!active.length) return;
    const c = active[active.length - 1];
    el.captionOverlay.appendChild(document.createTextNode(c.text));
    if (c.text_alt) {{
      const alt = make("span", "alt", c.text_alt);
      el.captionOverlay.appendChild(alt);
    }}
  }}

  function renderRuler() {{
    el.ruler.textContent = "";
    const steps = Math.min(8, Math.max(2, Math.floor(durationSec) + 1));
    for (let i = 0; i <= steps; i++) {{
      const pct = (i / steps) * 100;
      const tick = make("span", "ruler-tick", `${{(durationSec * i / steps).toFixed(1)}}s`);
      tick.style.left = `${{pct}}%`;
      el.ruler.appendChild(tick);
    }}
  }}

  const trackBars = [];
  let playheadLines = [];

  function renderTimeline() {{
    renderRuler();
    el.tracks.textContent = "";
    trackBars.length = 0;
    playheadLines = [];

    for (const layer of DATA.layers) {{
      const row = make("div", "track-row");
      const labelText = layer.title ? `${{layer.kind}}: ${{layer.title.split("\\n")[0]}}` : `${{layer.index}}. ${{layer.kind}}`;
      const lbl = make("div", "track-label", labelText);
      lbl.title = labelText;
      const lane = make("div", "track-lane");

      const leftPct = Math.max(0, Math.min(100, (layer.from / total) * 100));
      const widthPct = Math.max(1.2, Math.min(100 - leftPct, (layer.duration / total) * 100));
      const bar = make("div", "track-bar", layer.kind);
      bar.style.left = `${{leftPct}}%`;
      bar.style.width = `${{widthPct}}%`;
      bar.style.background = kindColor(layer.kind);
      bar.title = `${{layer.kind}} [${{layer.from}}..${{layer.end}})`;
      bar.addEventListener("click", () => {{
        state.selectedLayer = layer.index;
        seekToFrame(layer.from);
        if (state.activeTab === "layers") renderInspector();
      }});

      const ph = make("div", "playhead-line");
      lane.appendChild(bar);
      lane.appendChild(ph);
      playheadLines.push(ph);
      trackBars.push({{ layer, bar }});

      row.appendChild(lbl);
      row.appendChild(lane);
      el.tracks.appendChild(row);
    }}

    if (DATA.captions.length > 0) {{
      const row = make("div", "track-row");
      const lbl = make("div", "track-label", "captions");
      const lane = make("div", "track-lane");
      for (const cap of DATA.captions) {{
        const leftPct = Math.max(0, Math.min(100, (cap.start_ms / 1000 / durationSec) * 100));
        const widthPct = Math.max(1.5, Math.min(100 - leftPct, ((cap.end_ms - cap.start_ms) / 1000 / durationSec) * 100));
        const bar = make("div", "track-bar", cap.text);
        bar.style.left = `${{leftPct}}%`;
        bar.style.width = `${{widthPct}}%`;
        bar.style.background = "#0ea5e9";
        bar.title = `${{cap.start_ms}}ms - ${{cap.end_ms}}ms: ${{cap.text}}`;
        bar.addEventListener("click", () => seekToFrame((cap.start_ms / 1000) * fps));
        lane.appendChild(bar);
      }}
      const ph = make("div", "playhead-line");
      lane.appendChild(ph);
      playheadLines.push(ph);
      row.appendChild(lbl);
      row.appendChild(lane);
      el.tracks.appendChild(row);
    }}
  }}

  function renderInspector() {{
    const body = el.inspectorBody;
    body.textContent = "";
    const q = state.search.trim().toLowerCase();
    const curMs = (state.frame / fps) * 1000;

    el.inspectorTools.style.display = state.activeTab === "info" ? "none" : "flex";
    el.catSelect.style.display = state.activeTab === "styles" ? "block" : "none";

    if (state.activeTab === "layers") {{
      const items = DATA.layers.filter(l => {{
        if (!q) return true;
        return `${{l.kind}} ${{l.title}} ${{l.subtitle}} ${{l.anim}}`.toLowerCase().includes(q);
      }});
      if (!items.length) {{
        body.appendChild(make("div", "empty-state", "No matching layers."));
        return;
      }}
      for (const l of items) {{
        const isLive = state.frame >= l.from && state.frame < l.end;
        const card = make("div", `item-card${{isLive ? " live" : ""}}`);
        card.dataset.layerIdx = String(l.index);
        const head = make("div", "item-head");
        const titleWrap = make("div", "item-title");
        const dot = make("span", "swatch-dot");
        dot.style.background = l.color_hex || kindColor(l.kind);
        titleWrap.appendChild(dot);
        titleWrap.appendChild(make("span", "badge", l.kind));
        if (l.screen_space) titleWrap.appendChild(make("span", "badge", "HUD"));
        head.appendChild(titleWrap);
        head.appendChild(make("span", "item-meta", `${{l.from}}-${{l.end}}f`));
        card.appendChild(head);

        const summary = l.title || l.subtitle || l.text;
        if (summary) card.appendChild(make("div", "item-sub", summary.replace(/\\n/g, " · ")));
        if (l.anim || l.spring) {{
          card.appendChild(make("div", "item-meta", `anim=${{l.anim || "-"}} spring=${{l.spring || "-"}}`));
        }}
        if (state.selectedLayer === l.index) {{
          const pre = make("pre", "json-dump", JSON.stringify(l.raw, null, 2));
          pre.style.marginTop = "6px";
          card.appendChild(pre);
        }}
        card.addEventListener("click", () => {{
          state.selectedLayer = state.selectedLayer === l.index ? -1 : l.index;
          seekToFrame(l.from);
          renderInspector();
        }});
        body.appendChild(card);
      }}
      return;
    }}

    if (state.activeTab === "captions") {{
      const items = DATA.captions.filter(c => {{
        if (!q) return true;
        return `${{c.text}} ${{c.text_alt}}`.toLowerCase().includes(q);
      }});
      if (!items.length) {{
        body.appendChild(make("div", "empty-state", "No captions defined in this scene."));
        return;
      }}
      for (const c of items) {{
        const isLive = curMs >= c.start_ms && curMs <= c.end_ms;
        const card = make("div", `item-card${{isLive ? " live" : ""}}`);
        const head = make("div", "item-head");
        head.appendChild(make("span", "badge", `#${{c.index + 1}}`));
        head.appendChild(make("span", "item-meta", `${{fmtTime(c.start_ms / 1000)}} → ${{fmtTime(c.end_ms / 1000)}}`));
        card.appendChild(head);
        card.appendChild(make("div", "", c.text));
        if (c.text_alt) card.appendChild(make("div", "item-sub", c.text_alt));
        card.addEventListener("click", () => seekToFrame((c.start_ms / 1000) * fps));
        body.appendChild(card);
      }}
      return;
    }}

    if (state.activeTab === "styles") {{
      const items = DATA.styles.filter(s => {{
        if (state.category !== "all" && s.category !== state.category) return false;
        if (!q) return true;
        return `${{s.slug}} ${{s.name}} ${{s.category}} ${{s.surface}} ${{s.font_display}}`.toLowerCase().includes(q);
      }});
      if (!items.length) {{
        body.appendChild(make("div", "empty-state", "No matching style packs found."));
        return;
      }}
      for (const s of items) {{
        const isSelected = state.selectedStyle === s.slug;
        const card = make("div", `item-card${{isSelected ? " live" : ""}}`);
        const head = make("div", "item-head");
        head.appendChild(make("span", "item-title", s.slug));
        head.appendChild(make("span", "badge", s.category));
        card.appendChild(head);
        card.appendChild(make("div", "item-sub", `${{s.surface || "standard"}} · ${{s.font_display || "system"}} · trans: ${{s.transition_default || "none"}}`));
        const strip = make("div", "swatch-strip");
        for (const hex of [s.bg_top_hex, s.bg_bottom_hex, s.accent_hex, s.secondary_hex, s.text_hex]) {{
          const chip = make("span", "swatch-chip");
          chip.style.background = hex;
          chip.title = hex;
          strip.appendChild(chip);
        }}
        card.appendChild(strip);
        if (isSelected) {{
          card.appendChild(
            make(
              "div",
              "cli-box",
              `bash render.sh out_${{s.slug}}.mp4 ${{DATA.config_name}} --style ${{s.slug}}`
            )
          );
        }}
        card.addEventListener("click", () => {{
          applyStylePreview(s.slug);
          renderInspector();
        }});
        body.appendChild(card);
      }}
      return;
    }}

    // Config tab.
    const metaPre = make(
      "pre",
      "json-dump",
      JSON.stringify(
        {{
          config: DATA.config_name,
          resolution: `${{DATA.width}}x${{DATA.height}}`,
          fps: `${{DATA.fps_num}}/${{DATA.fps_den}}`,
          total_frames: total,
          duration_sec: Number(durationSec.toFixed(3)),
          scene_style: DATA.scene_style,
          selected_preview_style: state.selectedStyle,
          audio_enabled: DATA.audio_enabled,
          layers: DATA.layers.length,
          captions: DATA.captions.length,
          style_packs_loaded: DATA.styles.length,
          props: DATA.props,
        }},
        null,
        2
      )
    );
    body.appendChild(metaPre);
  }}

  function syncUi() {{
    const sec = frameToTimeSec(state.frame);
    const ms = sec * 1000;
    el.scrubber.value = String(state.frame);
    el.timecode.textContent = `${{fmtTime(sec)}} `;
    const span = make("span", "", `| F ${{state.frame}} / ${{total - 1}}`);
    el.timecode.appendChild(span);

    const pct = total > 1 ? (state.frame / (total - 1)) * 100 : 0;
    for (const ph of playheadLines) {{
      ph.style.left = `${{pct}}%`;
    }}
    for (const tb of trackBars) {{
      const live = state.frame >= tb.layer.from && state.frame < tb.layer.end;
      tb.bar.classList.toggle("live", live);
    }}
    updateCaptionOverlay(ms);
    if (state.activeTab === "layers") {{
      for (const card of el.inspectorBody.querySelectorAll("[data-layer-idx]")) {{
        const idx = Number(card.dataset.layerIdx);
        const layer = DATA.layers.find(l => l.index === idx);
        if (layer) card.classList.toggle("live", state.frame >= layer.from && state.frame < layer.end);
      }}
    }} else if (state.activeTab === "captions") {{
      renderInspector();
    }}
  }}

  // Event bindings.
  el.playBtn.addEventListener("click", togglePlay);
  el.prevBtn.addEventListener("click", () => seekToFrame(state.frame - 1));
  el.nextBtn.addEventListener("click", () => seekToFrame(state.frame + 1));
  el.loopBtn.addEventListener("click", () => {{
    state.loop = !state.loop;
    el.loopBtn.classList.toggle("active", state.loop);
    if (videoEl) videoEl.loop = state.loop;
  }});
  el.muteBtn.addEventListener("click", () => {{
    if (!videoEl) return;
    state.muted = !state.muted;
    videoEl.muted = state.muted;
    el.muteBtn.classList.toggle("active", state.muted);
    el.muteBtn.textContent = state.muted ? "Muted" : "Mute";
  }});
  el.speedSel.addEventListener("change", () => {{
    state.speed = Number(el.speedSel.value) || 1;
    if (videoEl) videoEl.playbackRate = state.speed;
  }});
  el.capToggleBtn.addEventListener("click", () => {{
    state.showCaptionOverlay = !state.showCaptionOverlay;
    el.capToggleBtn.classList.toggle("active", state.showCaptionOverlay);
    updateCaptionOverlay(frameToTimeSec(state.frame) * 1000);
  }});
  el.scrubber.addEventListener("input", () => seekToFrame(Number(el.scrubber.value)));
  el.searchInput.addEventListener("input", () => {{
    state.search = el.searchInput.value;
    renderInspector();
  }});
  el.catSelect.addEventListener("change", () => {{
    state.category = el.catSelect.value;
    renderInspector();
  }});
  el.themeBtn.addEventListener("click", () => {{
    state.themeMode = (state.themeMode + 1) % 3;
    const root = document.documentElement;
    if (state.themeMode === 0) {{
      root.removeAttribute("data-theme");
      el.themeBtn.textContent = "Theme: Auto";
    }} else if (state.themeMode === 1) {{
      root.setAttribute("data-theme", "dark");
      el.themeBtn.textContent = "Theme: Dark";
    }} else {{
      root.setAttribute("data-theme", "light");
      el.themeBtn.textContent = "Theme: Light";
    }}
  }});
  for (const btn of document.querySelectorAll(".tab-btn")) {{
    btn.addEventListener("click", () => {{
      state.activeTab = btn.dataset.tab;
      for (const b of document.querySelectorAll(".tab-btn")) {{
        b.classList.toggle("active", b === btn);
      }}
      renderInspector();
    }});
  }}
  window.addEventListener("keydown", (e) => {{
    if (e.target && ["INPUT", "SELECT", "TEXTAREA"].includes(e.target.tagName)) return;
    if (e.code === "Space") {{ e.preventDefault(); togglePlay(); }}
    else if (e.code === "ArrowLeft") {{ e.preventDefault(); seekToFrame(state.frame - 1); }}
    else if (e.code === "ArrowRight") {{ e.preventDefault(); seekToFrame(state.frame + 1); }}
  }});

  renderTimeline();
  renderInspector();
  seekToFrame(0);
}})();
</script>
</body>
</html>
"""


def parse_args(argv: Optional[List[str]] = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Generate a self-contained HTML5 Studio & Timeline Player for blood-video-engine."
    )
    parser.add_argument("--config", required=True, help="Scene JSON config path")
    parser.add_argument("--out", required=True, help="Output HTML file path")
    parser.add_argument("--video", default=None, help="Rendered MP4 path (omit to render preview frames via engine-bin)")
    parser.add_argument("--engine", default=None, help="Path to engine-bin (default: ./engine-bin)")
    parser.add_argument("--styles-dir", default=None, help="Path to styles directory (default: styles)")
    parser.add_argument("--scale", type=float, default=None, help="Optional scale factor when generating preview frames")
    parser.add_argument(
        "--max-frames",
        type=int,
        default=DEFAULT_PREVIEW_FRAMES,
        help=f"Target number of preview frames when --video is omitted (default: {DEFAULT_PREVIEW_FRAMES})",
    )
    parser.add_argument("--title", default=None, help="Custom studio player title")
    parser.add_argument(
        "--external-video",
        action="store_true",
        help="Reference --video path directly instead of base64-embedding it into the HTML",
    )
    return parser.parse_args(argv)


def main(argv: Optional[List[str]] = None) -> int:
    args = parse_args(argv)
    config_path = Path(args.config)
    if not config_path.is_file():
        print(f"error: config file not found: {config_path}", file=sys.stderr)
        return 1

    try:
        with open(config_path, "r", encoding="utf-8") as f:
            scene = json.load(f)
    except Exception as exc:
        print(f"error: failed to parse scene JSON '{config_path}': {exc}", file=sys.stderr)
        return 1

    if not isinstance(scene, dict):
        print(f"error: scene JSON must be an object: {config_path}", file=sys.stderr)
        return 1

    repo_root = resolve_repo_root()
    styles_dir = resolve_dir(args.styles_dir, "styles", repo_root)
    styles = load_styles(styles_dir)

    width, height, fps_num, fps_den, total = parse_scene_timing(scene)
    mode = "frames"
    video_src = ""
    frames: List[Dict[str, Any]] = []

    if args.video:
        video_path = Path(args.video)
        if not video_path.is_file():
            print(f"error: video file not found: {video_path}", file=sys.stderr)
            return 1
        mode = "video"
        size = video_path.stat().st_size
        if args.external_video:
            video_src = str(video_path)
        elif size > DEFAULT_MAX_EMBED_BYTES:
            print(
                f"warning: {video_path} is {size} bytes (> {DEFAULT_MAX_EMBED_BYTES}); linking path instead of base64 embedding",
                file=sys.stderr,
            )
            video_src = str(video_path)
        else:
            b64 = base64.b64encode(video_path.read_bytes()).decode("ascii")
            video_src = f"data:video/mp4;base64,{b64}"
        engine_bin = resolve_binary(args.engine, "engine-bin", repo_root)
        if engine_bin:
            try:
                width, height, fps_num, fps_den, total = probe_engine_info(engine_bin, str(config_path), args.scale)
            except Exception:
                pass
    else:
        engine_bin = resolve_binary(args.engine, "engine-bin", repo_root)
        if not engine_bin:
            print("error: engine-bin not found; pass --video or --engine PATH", file=sys.stderr)
            return 1
        try:
            frames, width, height, fps_num, fps_den, total = render_preview_frames(
                engine_bin=engine_bin,
                config_path=str(config_path),
                repo_root=repo_root,
                scale=args.scale,
                max_frames=args.max_frames,
            )
        except Exception as exc:
            print(f"error: failed to generate preview frames: {exc}", file=sys.stderr)
            return 1

    payload: Dict[str, Any] = {
        "mode": mode,
        "video_src": video_src,
        "frames": frames,
        "config_name": config_path.name,
        "width": width,
        "height": height,
        "fps_num": fps_num,
        "fps_den": fps_den,
        "total_frames": total,
        "scene_style": str(scene.get("style") or ""),
        "audio_enabled": bool(scene.get("audio_enabled", False)),
        "props": scene.get("props", []),
        "layers": normalize_layers(scene, total),
        "captions": normalize_captions(scene),
        "styles": styles,
    }

    title = args.title or f"{config_path.stem} Studio"
    html_text = build_html(payload, title=title)
    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(html_text, encoding="utf-8")

    detail = "embedded MP4" if (mode == "video" and video_src.startswith("data:")) else (
        "linked MP4" if mode == "video" else f"{len(frames)} preview frames"
    )
    print(f"wrote studio player {out_path} ({detail}, {len(payload['layers'])} layers, {len(payload['captions'])} captions, {len(styles)} styles)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
