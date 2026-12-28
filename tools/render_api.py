#!/usr/bin/env python3
"""HTTP job queue API and background worker runner for blood-video-engine.

Uses Python standard library only.
"""

from __future__ import annotations

import argparse
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import math
import os
from pathlib import Path
import queue
import re
import shutil
import signal
import subprocess
import sys
import threading
import time
from typing import Any
from urllib.parse import unquote, urlsplit
import uuid

MAX_BODY_BYTES = 2 * 1024 * 1024  # 2 MiB
MAX_JSON_DEPTH = 32
MAX_LAYERS_PER_LIST = 256
MAX_TOTAL_LAYERS = 512
MAX_FRAMES = 18000
MAX_DURATION_S = 600.0
MAX_QUEUED_JOBS = 100
MIN_DIM = 16
MAX_DIM = 4096
MIN_SCALE = 0.1
MAX_SCALE = 4.0

JOB_ID_RE = re.compile(r"^[0-9a-f]{32}$")
STYLE_RE = re.compile(r"^[a-zA-Z0-9_-]*$")
KIND_RE = re.compile(r"^[a-zA-Z0-9_]+$")
SCHEME_RE = re.compile(r"^[a-zA-Z][a-zA-Z0-9+.-]*:")
DRIVE_RE = re.compile(r"^[a-zA-Z]:")

ALLOWED_CODECS = {"", "h264"}


class ValidationError(ValueError):
    """Raised when a client request fails input or security validation."""


def utc_now_iso() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="milliseconds").replace("+00:00", "Z")


def _is_strict_int(value: Any) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def _is_finite_number(value: Any) -> bool:
    return (
        isinstance(value, (int, float))
        and not isinstance(value, bool)
        and math.isfinite(float(value))
    )


def _reject_json_constant(token: str) -> Any:
    raise ValidationError(f"invalid JSON constant: {token}")


def _check_depth(obj: Any, depth: int = 0) -> None:
    if depth > MAX_JSON_DEPTH:
        raise ValidationError(f"JSON nesting exceeds limit ({MAX_JSON_DEPTH})")
    if isinstance(obj, dict):
        for v in obj.values():
            _check_depth(v, depth + 1)
    elif isinstance(obj, list):
        for v in obj:
            _check_depth(v, depth + 1)


def _is_within(path: Path, root: Path) -> bool:
    try:
        path.resolve().relative_to(root.resolve())
        return True
    except ValueError:
        return False


def _validate_safe_rel_path(value: Any, field: str, repo_root: Path) -> None:
    if not isinstance(value, str):
        raise ValidationError(f"{field} must be a string")
    if value == "":
        return
    if "\x00" in value or any(ord(ch) < 32 for ch in value):
        raise ValidationError(f"{field} contains control characters")
    if "\\" in value:
        raise ValidationError(f"{field} must not contain backslashes")
    if value.startswith("/") or DRIVE_RE.match(value):
        raise ValidationError(f"{field} must be a relative path")
    if SCHEME_RE.match(value):
        raise ValidationError(f"{field} must not use a URI scheme")
    decoded = value
    for _ in range(3):
        nxt = unquote(decoded)
        if nxt == decoded:
            break
        decoded = nxt
    if "\x00" in decoded or "\\" in decoded or decoded.startswith("/") or DRIVE_RE.match(decoded):
        raise ValidationError(f"{field} contains disallowed path syntax")
    for raw in (value, decoded):
        parts = raw.split("/")
        if ".." in parts:
            raise ValidationError(f"{field} must not contain '..' path traversal")
    candidate = repo_root / value
    if not _is_within(candidate, repo_root):
        raise ValidationError(f"{field} escapes repository root")


def _scaled_dim(base: int, scale: float) -> int:
    raw = max(MIN_DIM, int(round(float(base) * scale)))
    return raw + 1 if raw % 2 == 1 else raw


def _validate_layers(
    layers: Any,
    repo_root: Path,
    field_prefix: str,
    counter: list[int],
    depth: int = 0,
) -> int:
    """Validate a layer list recursively and return its resolved max end frame."""
    if not isinstance(layers, list):
        raise ValidationError(f"{field_prefix} must be a list")
    if depth == 0 and len(layers) == 0:
        raise ValidationError("scene.layers must not be empty")
    if len(layers) > MAX_LAYERS_PER_LIST:
        raise ValidationError(f"{field_prefix} exceeds max length ({MAX_LAYERS_PER_LIST})")
    if depth > 8:
        raise ValidationError("scene.layers nesting exceeds max depth (8)")

    cursor = 0
    max_visible_end = 0
    max_all_end = 0

    for idx, layer in enumerate(layers):
        counter[0] += 1
        if counter[0] > MAX_TOTAL_LAYERS:
            raise ValidationError(f"scene exceeds max total layers ({MAX_TOTAL_LAYERS})")
        p = f"{field_prefix}[{idx}]"
        if not isinstance(layer, dict):
            raise ValidationError(f"{p} must be an object")

        kind = layer.get("kind")
        if not isinstance(kind, str) or not KIND_RE.match(kind):
            raise ValidationError(f"{p}.kind must be a non-empty alphanumeric/underscore string")

        start = layer.get("from", 0)
        if not _is_strict_int(start) or start < 0:
            raise ValidationError(f"{p}.from must be an integer >= 0")

        duration = layer.get("duration", 60)
        if not _is_strict_int(duration) or duration < 1 or duration > MAX_FRAMES:
            raise ValidationError(f"{p}.duration must be an integer in [1, {MAX_FRAMES}]")

        if "series" in layer and not isinstance(layer["series"], bool):
            raise ValidationError(f"{p}.series must be a boolean")
        series_offset = layer.get("series_offset", 0)
        if not _is_strict_int(series_offset):
            raise ValidationError(f"{p}.series_offset must be an integer")
        if layer.get("series", False):
            start = max(0, cursor + series_offset)

        if "hidden" in layer and not isinstance(layer["hidden"], bool):
            raise ValidationError(f"{p}.hidden must be a boolean")

        if "playback_rate" in layer:
            pr = layer["playback_rate"]
            if not _is_finite_number(pr) or float(pr) <= 0.0 or float(pr) > 16.0:
                raise ValidationError(f"{p}.playback_rate must be a finite number in (0, 16]")

        if "src" in layer:
            _validate_safe_rel_path(layer["src"], f"{p}.src", repo_root)

        if kind in ("image", "svg", "video"):
            src = layer.get("src", "")
            if not isinstance(src, str) or src == "":
                raise ValidationError(f"{p} ({kind}) requires a non-empty relative src path")

        if kind == "camera":
            zoom = layer.get("zoom", 1.0)
            to_zoom = layer.get("to_zoom", 1.0)
            if not _is_finite_number(zoom) or float(zoom) <= 0.0:
                raise ValidationError(f"{p}.zoom must be > 0")
            if not _is_finite_number(to_zoom) or float(to_zoom) <= 0.0:
                raise ValidationError(f"{p}.to_zoom must be > 0")

        if "children" in layer:
            child_end = _validate_layers(
                layer["children"], repo_root, f"{p}.children", counter, depth + 1
            )
            if child_end > MAX_FRAMES:
                raise ValidationError(f"{p}.children exceeds max frames ({MAX_FRAMES})")

        end = start + duration
        if end > MAX_FRAMES:
            raise ValidationError(f"{p} end frame ({end}) exceeds max ({MAX_FRAMES})")
        if end > cursor:
            cursor = end
        if end > max_all_end:
            max_all_end = end
        if not layer.get("hidden", False) and end > max_visible_end:
            max_visible_end = end

    return max_visible_end if max_visible_end > 0 else max_all_end


def validate_job_request(payload: Any, repo_root: Path) -> tuple[dict[str, Any], float, bool, dict[str, Any]]:
    """Validate POST /jobs JSON payload and return (scene, scale, muted, config_summary)."""
    if not isinstance(payload, dict):
        raise ValidationError("request body must be a JSON object")
    _check_depth(payload)

    scene = payload.get("scene")
    if not isinstance(scene, dict):
        raise ValidationError("missing or invalid 'scene' object")

    scale_raw = payload.get("scale", 1.0)
    if not _is_finite_number(scale_raw):
        raise ValidationError("'scale' must be a finite number")
    scale = float(scale_raw)
    if scale < MIN_SCALE or scale > MAX_SCALE:
        raise ValidationError(f"'scale' must be between {MIN_SCALE} and {MAX_SCALE}")

    muted = payload.get("muted", False)
    if not isinstance(muted, bool):
        raise ValidationError("'muted' must be a boolean")

    width = scene.get("width", 1280)
    height = scene.get("height", 720)
    if not _is_strict_int(width) or width < MIN_DIM or width > MAX_DIM:
        raise ValidationError(f"scene.width must be an integer between {MIN_DIM} and {MAX_DIM}")
    if not _is_strict_int(height) or height < MIN_DIM or height > MAX_DIM:
        raise ValidationError(f"scene.height must be an integer between {MIN_DIM} and {MAX_DIM}")

    fps_num = scene.get("fps_num", 30)
    fps_den = scene.get("fps_den", 1)
    if not _is_strict_int(fps_num) or fps_num < 1 or fps_num > 240:
        raise ValidationError("scene.fps_num must be an integer between 1 and 240")
    if not _is_strict_int(fps_den) or fps_den < 1 or fps_den > 1001:
        raise ValidationError("scene.fps_den must be an integer between 1 and 1001")
    fps = float(fps_num) / float(fps_den)
    if fps <= 0.0 or fps > 240.0:
        raise ValidationError("scene effective fps must be in (0, 240]")

    style = scene.get("style", "keynote")
    if not isinstance(style, str) or not STYLE_RE.match(style):
        raise ValidationError("scene.style contains invalid characters")

    style_dir = scene.get("style_dir", "styles")
    if not isinstance(style_dir, str) or style_dir not in ("", "styles"):
        raise ValidationError("scene.style_dir must be 'styles' or empty")

    for path_field in ("style_file", "lut_path", "srt_path"):
        if path_field in scene:
            _validate_safe_rel_path(scene[path_field], f"scene.{path_field}", repo_root)

    for list_field in ("audio_tracks", "custom_fonts"):
        entries = scene.get(list_field, [])
        if not isinstance(entries, list):
            raise ValidationError(f"scene.{list_field} must be a list")
        for i, item in enumerate(entries):
            if not isinstance(item, dict):
                raise ValidationError(f"scene.{list_field}[{i}] must be an object")
            if "src" in item:
                _validate_safe_rel_path(item["src"], f"scene.{list_field}[{i}].src", repo_root)
            if list_field == "custom_fonts":
                name = item.get("name", "")
                src = item.get("src", "")
                if not isinstance(name, str) or not name or not isinstance(src, str) or not src:
                    raise ValidationError(f"scene.custom_fonts[{i}] requires non-empty name and src")

    if "custom_animations" in scene:
        anims = scene["custom_animations"]
        if not isinstance(anims, list):
            raise ValidationError("scene.custom_animations must be a list")
        for i, item in enumerate(anims):
            if not isinstance(item, dict):
                raise ValidationError(f"scene.custom_animations[{i}] must be an object")
            if not isinstance(item.get("name"), str) or not item["name"]:
                raise ValidationError(f"scene.custom_animations[{i}].name must be non-empty")
            keys = item.get("keys")
            if not isinstance(keys, list) or len(keys) == 0:
                raise ValidationError(f"scene.custom_animations[{i}].keys must be non-empty")

    if "custom_styles" in scene:
        cstyles = scene["custom_styles"]
        if not isinstance(cstyles, list):
            raise ValidationError("scene.custom_styles must be a list")
        for i, item in enumerate(cstyles):
            if not isinstance(item, dict):
                raise ValidationError(f"scene.custom_styles[{i}] must be an object")
            if not item.get("name") and not item.get("slug"):
                raise ValidationError(f"scene.custom_styles[{i}] requires non-empty name or slug")

    if "shutter_samples" in scene:
        ss = scene["shutter_samples"]
        if not _is_strict_int(ss) or ss < 1 or ss > 16:
            raise ValidationError("scene.shutter_samples must be an integer between 1 and 16")
    if "shutter_deg" in scene:
        sd = scene["shutter_deg"]
        if not _is_strict_int(sd) or sd < 0 or sd > 360:
            raise ValidationError("scene.shutter_deg must be an integer between 0 and 360")
    if "lut_strength" in scene:
        ls = scene["lut_strength"]
        if not _is_finite_number(ls) or float(ls) < 0.0 or float(ls) > 1.0:
            raise ValidationError("scene.lut_strength must be between 0.0 and 1.0")

    output_cfg = scene.get("output", {})
    if not isinstance(output_cfg, dict):
        raise ValidationError("scene.output must be an object")
    out_scale_raw = output_cfg.get("scale", 1.0)
    if not _is_finite_number(out_scale_raw) or float(out_scale_raw) <= 0.0 or float(out_scale_raw) > 4.0:
        raise ValidationError("scene.output.scale must be in (0.0, 4.0]")
    every_nth = output_cfg.get("every_nth_frame", 1)
    if not _is_strict_int(every_nth) or every_nth < 1:
        raise ValidationError("scene.output.every_nth_frame must be an integer >= 1")
    codec = output_cfg.get("codec", "h264")
    if not isinstance(codec, str) or codec not in ALLOWED_CODECS:
        raise ValidationError("scene.output.codec must be 'h264'")

    eff_scale = scale * float(out_scale_raw)
    if eff_scale < MIN_SCALE or eff_scale > MAX_SCALE:
        raise ValidationError(f"effective scale ({eff_scale:.3f}) must be in [{MIN_SCALE}, {MAX_SCALE}]")
    scaled_w = _scaled_dim(width, eff_scale)
    scaled_h = _scaled_dim(height, eff_scale)
    if scaled_w > MAX_DIM or scaled_h > MAX_DIM:
        raise ValidationError(f"scaled dimensions {scaled_w}x{scaled_h} exceed limit ({MAX_DIM})")

    if "layers" not in scene:
        raise ValidationError("scene.layers is required")
    counter = [0]
    total_frames = _validate_layers(scene["layers"], repo_root, "scene.layers", counter, 0)
    if total_frames < 1 or total_frames > MAX_FRAMES:
        raise ValidationError(f"total frames ({total_frames}) must be in [1, {MAX_FRAMES}]")
    duration_s = float(total_frames) * float(fps_den) / float(fps_num)
    if duration_s > MAX_DURATION_S:
        raise ValidationError(f"scene duration ({duration_s:.2f}s) exceeds limit ({MAX_DURATION_S:.0f}s)")

    summary = {
        "style": style,
        "width": width,
        "height": height,
        "output_width": scaled_w,
        "output_height": scaled_h,
        "fps_num": fps_num,
        "fps_den": fps_den,
        "frames": total_frames,
        "duration_s": round(duration_s, 3),
        "layers": len(scene["layers"]),
        "scale": scale,
        "muted": muted,
    }
    return scene, scale, muted, summary


def scan_styles(repo_root: Path) -> list[dict[str, str]]:
    """Dynamically read styles/*/style.json and return slug, category, and name."""
    styles_dir = repo_root / "styles"
    if not styles_dir.is_dir():
        return []
    items: list[dict[str, str]] = []
    for entry in sorted(styles_dir.iterdir()):
        if not entry.is_dir() or entry.is_symlink():
            continue
        meta_path = entry / "style.json"
        if not meta_path.is_file() or meta_path.is_symlink():
            continue
        if not _is_within(meta_path, styles_dir):
            continue
        try:
            data = json.loads(meta_path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            continue
        if not isinstance(data, dict):
            continue
        slug = str(data.get("slug") or entry.name)
        name = str(data.get("name") or slug)
        category = str(data.get("category") or "uncategorized")
        items.append({"slug": slug, "category": category, "name": name})
    items.sort(key=lambda s: s["slug"])
    return items


def run_ffprobe(path: Path) -> dict[str, Any]:
    """Return parsed ffprobe JSON metadata for a rendered video file."""
    proc = subprocess.run(
        [
            "ffprobe",
            "-v",
            "error",
            "-print_format",
            "json",
            "-show_format",
            "-show_streams",
            str(path),
        ],
        capture_output=True,
        text=True,
        check=False,
        shell=False,
        timeout=30,
    )
    if proc.returncode != 0:
        raise RuntimeError(f"ffprobe failed (exit {proc.returncode}): {proc.stderr.strip()}")
    return json.loads(proc.stdout)


def _format_cmd_err(label: str, rc: int, stderr: bytes | str) -> str:
    text = stderr.decode("utf-8", errors="replace") if isinstance(stderr, bytes) else stderr
    snippet = text.strip()[-800:]
    return f"{label} failed (exit {rc}): {snippet}" if snippet else f"{label} failed (exit {rc})"


def render_direct(
    engine_path: Path,
    repo_root: Path,
    config_path: Path,
    output_path: Path,
    job_dir: Path,
    scale: float,
    muted: bool,
) -> None:
    """Fallback renderer invoking engine-bin + optional text_bridge + ffmpeg with shell=False."""
    if not engine_path.is_file() or not os.access(engine_path, os.X_OK):
        raise RuntimeError(f"engine binary not found or not executable: {engine_path}")

    cli_flags = ["--scale", str(scale)]
    if muted:
        cli_flags.append("--muted")

    info_proc = subprocess.run(
        [str(engine_path), "--config", str(config_path), *cli_flags, "--info"],
        cwd=str(repo_root),
        capture_output=True,
        text=True,
        check=False,
        shell=False,
        timeout=60,
    )
    if info_proc.returncode != 0:
        raise RuntimeError(_format_cmd_err("engine --info", info_proc.returncode, info_proc.stderr))
    fields = info_proc.stdout.strip().split()
    if len(fields) < 6:
        raise RuntimeError(f"unexpected engine --info output: {info_proc.stdout.strip()!r}")
    width = int(fields[0])
    height = int(fields[1])
    fps_num = int(fields[2])
    fps_den = int(fields[3])
    audio_enabled = int(fields[5]) == 1 and not muted

    tmp_dir = job_dir / "_tmp"
    shutil.rmtree(tmp_dir, ignore_errors=True)
    tmp_dir.mkdir(parents=True, exist_ok=True)
    tmp_mp4 = tmp_dir / "render.mp4"

    try:
        video_args: list[str] = []
        vid_list_proc = subprocess.run(
            [str(engine_path), "--config", str(config_path), *cli_flags, "--list-videos"],
            cwd=str(repo_root),
            capture_output=True,
            text=True,
            check=False,
            shell=False,
            timeout=60,
        )
        if vid_list_proc.returncode == 0 and vid_list_proc.stdout.strip():
            vid_dir = tmp_dir / "video_cache"
            vid_dir.mkdir(parents=True, exist_ok=True)
            for line in vid_list_proc.stdout.splitlines():
                parts = line.strip().split(None, 2)
                if len(parts) != 3:
                    continue
                v_idx, v_src, v_nf = parts
                _validate_safe_rel_path(v_src, "video.src", repo_root)
                v_out = vid_dir / f"v{v_idx}"
                v_out.mkdir(parents=True, exist_ok=True)
                dec = subprocess.run(
                    [
                        "ffmpeg",
                        "-y",
                        "-loglevel",
                        "error",
                        "-i",
                        str(repo_root / v_src),
                        "-frames:v",
                        v_nf,
                        str(v_out / "frame_%05d.png"),
                    ],
                    cwd=str(repo_root),
                    capture_output=True,
                    text=True,
                    check=False,
                    shell=False,
                    timeout=300,
                )
                if dec.returncode != 0:
                    raise RuntimeError(_format_cmd_err("ffmpeg video decode", dec.returncode, dec.stderr))
            video_args = ["--video-cache", str(vid_dir)]

        text_args: list[str] = []
        text_bridge = repo_root / "tools" / "text_bridge"
        if text_bridge.is_file() and os.access(text_bridge, os.X_OK):
            text_dir = tmp_dir / "text_cache"
            shutil.rmtree(text_dir, ignore_errors=True)
            text_dir.mkdir(parents=True, exist_ok=True)
            manifest_path = tmp_dir / "text_manifest.txt"
            man_proc = subprocess.run(
                [
                    str(engine_path),
                    "--config",
                    str(config_path),
                    *cli_flags,
                    "--text-manifest",
                    str(manifest_path),
                    "--text-cache",
                    str(text_dir),
                ],
                cwd=str(repo_root),
                capture_output=True,
                text=True,
                check=False,
                shell=False,
                timeout=60,
            )
            if man_proc.returncode != 0:
                raise RuntimeError(
                    _format_cmd_err("engine --text-manifest", man_proc.returncode, man_proc.stderr)
                )
            tb_proc = subprocess.run(
                [str(text_bridge), str(manifest_path), str(text_dir), "fonts"],
                cwd=str(repo_root),
                capture_output=True,
                text=True,
                check=False,
                shell=False,
                timeout=120,
            )
            if tb_proc.returncode != 0:
                raise RuntimeError(_format_cmd_err("text_bridge", tb_proc.returncode, tb_proc.stderr))
            text_args = ["--text-cache", str(text_dir)]

        wav_path: Path | None = None
        if audio_enabled:
            wav_path = tmp_dir / "mix.wav"
            aud_proc = subprocess.run(
                [str(engine_path), "--config", str(config_path), *cli_flags, "--audio", str(wav_path)],
                cwd=str(repo_root),
                capture_output=True,
                text=True,
                check=False,
                shell=False,
                timeout=180,
            )
            if aud_proc.returncode != 0:
                raise RuntimeError(_format_cmd_err("engine --audio", aud_proc.returncode, aud_proc.stderr))

        vf = (
            "scale=in_range=pc:out_range=tv:out_color_matrix=bt709,"
            "format=yuv420p,"
            "setparams=range=tv:colorspace=bt709:color_primaries=bt709:color_trc=bt709"
        )
        ffmpeg_cmd = [
            "ffmpeg",
            "-y",
            "-loglevel",
            "error",
            "-f",
            "rawvideo",
            "-pix_fmt",
            "rgb24",
            "-s",
            f"{width}x{height}",
            "-r",
            f"{fps_num}/{fps_den}",
            "-i",
            "-",
        ]
        if wav_path is not None:
            ffmpeg_cmd.extend(["-i", str(wav_path)])
        ffmpeg_cmd.extend(
            [
                "-vf",
                vf,
                "-color_range",
                "tv",
                "-colorspace",
                "bt709",
                "-color_primaries",
                "bt709",
                "-color_trc",
                "bt709",
                "-c:v",
                "libx264",
                "-crf",
                "18",
                "-preset",
                "fast",
                "-movflags",
                "+faststart",
            ]
        )
        if wav_path is not None:
            ffmpeg_cmd.extend(["-c:a", "aac", "-b:a", "192k", "-shortest"])
        ffmpeg_cmd.append(str(tmp_mp4))

        engine_cmd = [
            str(engine_path),
            "--config",
            str(config_path),
            *cli_flags,
            *text_args,
            *video_args,
        ]
        engine_proc = subprocess.Popen(
            engine_cmd,
            cwd=str(repo_root),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            shell=False,
        )
        assert engine_proc.stdout is not None
        ffmpeg_proc = subprocess.Popen(
            ffmpeg_cmd,
            cwd=str(repo_root),
            stdin=engine_proc.stdout,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
            shell=False,
        )
        # Allow ffmpeg exit to trigger SIGPIPE on engine_proc cleanly.
        engine_proc.stdout.close()

        try:
            _, ffmpeg_err = ffmpeg_proc.communicate(timeout=600)
            engine_err = engine_proc.stderr.read() if engine_proc.stderr is not None else b""
            if engine_proc.stderr is not None:
                engine_proc.stderr.close()
            engine_rc = engine_proc.wait(timeout=60)
        except Exception:
            ffmpeg_proc.kill()
            engine_proc.kill()
            ffmpeg_proc.wait()
            engine_proc.wait()
            raise

        if engine_rc != 0:
            raise RuntimeError(_format_cmd_err("engine render", engine_rc, engine_err))
        if ffmpeg_proc.returncode != 0:
            raise RuntimeError(_format_cmd_err("ffmpeg encode", ffmpeg_proc.returncode, ffmpeg_err))
        if not tmp_mp4.is_file() or tmp_mp4.stat().st_size == 0:
            raise RuntimeError("rendered MP4 is missing or empty")

        os.replace(tmp_mp4, output_path)
    finally:
        shutil.rmtree(tmp_dir, ignore_errors=True)


class JobManager:
    """Thread-safe FIFO render job queue backed by N background worker threads."""

    def __init__(
        self,
        repo_root: Path,
        work_dir: Path,
        engine_path: Path,
        num_workers: int,
    ) -> None:
        self.repo_root = repo_root.resolve()
        self.work_dir = work_dir.resolve()
        self.work_dir.mkdir(parents=True, exist_ok=True)
        self.engine_path = engine_path.resolve()
        self.num_workers = num_workers
        self.parallel_script = self.repo_root / "scripts" / "render_parallel.sh"
        self.default_engine = (self.repo_root / "engine-bin").resolve()

        self._lock = threading.Lock()
        self._jobs: dict[str, dict[str, Any]] = {}
        self._queue: queue.Queue[str | None] = queue.Queue()
        self._stop_event = threading.Event()
        self._workers: list[threading.Thread] = []

    def start(self) -> None:
        for i in range(self.num_workers):
            t = threading.Thread(
                target=self._worker_loop,
                name=f"render-worker-{i + 1}",
                daemon=True,
            )
            t.start()
            self._workers.append(t)

    def stop(self) -> None:
        self._stop_event.set()
        for _ in self._workers:
            self._queue.put(None)
        for t in self._workers:
            t.join(timeout=5.0)

    def _safe_job_dir(self, job_id: str) -> Path:
        if not JOB_ID_RE.match(job_id):
            raise ValidationError("invalid job id")
        job_dir = self.work_dir / job_id
        if job_dir.is_symlink() or not _is_within(job_dir, self.work_dir) or job_dir.resolve() == self.work_dir:
            raise ValidationError("invalid job path")
        return job_dir

    def _remove_job_dir(self, job_dir: Path) -> None:
        if job_dir.exists() and not job_dir.is_symlink() and _is_within(job_dir, self.work_dir):
            if job_dir.resolve() != self.work_dir:
                shutil.rmtree(job_dir, ignore_errors=True)

    def health(self) -> dict[str, Any]:
        with self._lock:
            queued = sum(1 for j in self._jobs.values() if j["status"] == "queued")
        engine_ok = self.engine_path.is_file() and os.access(self.engine_path, os.X_OK)
        return {
            "status": "ok",
            "workers": self.num_workers,
            "queued": queued,
            "engine_exists": engine_ok,
        }

    def enqueue(
        self,
        scene: dict[str, Any],
        scale: float,
        muted: bool,
        config_summary: dict[str, Any],
    ) -> tuple[str, str]:
        job_id = uuid.uuid4().hex
        job_dir = self._safe_job_dir(job_id)

        with self._lock:
            queued = sum(1 for j in self._jobs.values() if j["status"] == "queued")
            if queued >= MAX_QUEUED_JOBS:
                raise RuntimeError("queue full")
            job_dir.mkdir(parents=True, exist_ok=False)
            config_path = job_dir / "config.json"
            config_path.write_text(json.dumps(scene, indent=2), encoding="utf-8")
            record: dict[str, Any] = {
                "id": job_id,
                "status": "queued",
                "created_at": utc_now_iso(),
                "started_at": None,
                "finished_at": None,
                "elapsed_ms": None,
                "error": None,
                "config_summary": config_summary,
                "ffprobe": None,
                "output_size_bytes": None,
                "_scale": scale,
                "_muted": muted,
                "_cancelled": False,
            }
            self._jobs[job_id] = record
            self._queue.put(job_id)
        return job_id, "queued"

    def _public_record(self, rec: dict[str, Any], detail: bool) -> dict[str, Any]:
        data: dict[str, Any] = {
            "id": rec["id"],
            "status": rec["status"],
            "created_at": rec["created_at"],
            "started_at": rec["started_at"],
            "finished_at": rec["finished_at"],
            "elapsed_ms": rec["elapsed_ms"],
            "config_summary": rec["config_summary"],
        }
        if detail:
            data["error"] = rec["error"]
            data["ffprobe"] = rec["ffprobe"]
            data["output_size_bytes"] = rec["output_size_bytes"]
        return data

    def list_jobs(self) -> list[dict[str, Any]]:
        with self._lock:
            records = sorted(
                self._jobs.values(),
                key=lambda r: r["created_at"],
                reverse=True,
            )
            return [self._public_record(r, detail=False) for r in records]

    def get_job(self, job_id: str) -> dict[str, Any] | None:
        self._safe_job_dir(job_id)
        with self._lock:
            rec = self._jobs.get(job_id)
            if rec is None:
                return None
            return self._public_record(rec, detail=True)

    def get_output_path(self, job_id: str) -> tuple[str, Path | None]:
        """Return (status, safe_output_path) or ('missing', None)."""
        job_dir = self._safe_job_dir(job_id)
        with self._lock:
            rec = self._jobs.get(job_id)
            if rec is None:
                return "missing", None
            status = rec["status"]
        if status != "done":
            return status, None
        output_path = job_dir / "output.mp4"
        if output_path.is_symlink() or not output_path.is_file():
            return "missing_file", None
        resolved = output_path.resolve()
        if not _is_within(resolved, self.work_dir) or not _is_within(resolved, job_dir):
            return "missing_file", None
        return "done", resolved

    def delete_job(self, job_id: str) -> tuple[int, dict[str, Any]]:
        job_dir = self._safe_job_dir(job_id)
        with self._lock:
            rec = self._jobs.get(job_id)
            if rec is None:
                return 404, {"error": "job not found"}
            status = rec["status"]
            if status == "running":
                return 409, {"error": "cannot delete running job"}
            if status == "queued":
                rec["_cancelled"] = True
                result_status = "cancelled"
            else:
                result_status = status
            del self._jobs[job_id]
        self._remove_job_dir(job_dir)
        return 200, {"id": job_id, "status": result_status, "deleted": True}

    def _run_job(self, job_id: str, scale: float, muted: bool) -> None:
        job_dir = self._safe_job_dir(job_id)
        config_path = job_dir / "config.json"
        output_path = job_dir / "output.mp4"

        use_parallel = (
            self.parallel_script.is_file()
            and not self.parallel_script.is_symlink()
            and self.engine_path == self.default_engine
        )
        if use_parallel:
            # Cap per-job workers to avoid oversubscribing CPU when multiple jobs run concurrently.
            cpu_count = os.cpu_count() or 1
            per_job_workers = max(1, cpu_count // max(1, self.num_workers))
            cmd = [
                "bash",
                str(self.parallel_script),
                "--config",
                str(config_path),
                "--out",
                str(output_path),
                "--workers",
                str(per_job_workers),
                "--scale",
                str(scale),
            ]
            if muted:
                cmd.append("--muted")
            proc = subprocess.run(
                cmd,
                cwd=str(self.repo_root),
                capture_output=True,
                text=True,
                check=False,
                shell=False,
                timeout=600,
            )
            if proc.returncode != 0:
                raise RuntimeError(
                    _format_cmd_err("render_parallel.sh", proc.returncode, proc.stderr or proc.stdout)
                )
        else:
            render_direct(
                engine_path=self.engine_path,
                repo_root=self.repo_root,
                config_path=config_path,
                output_path=output_path,
                job_dir=job_dir,
                scale=scale,
                muted=muted,
            )

        if not output_path.is_file() or output_path.stat().st_size == 0:
            raise RuntimeError("output MP4 missing or empty after render")

    def _worker_loop(self) -> None:
        while not self._stop_event.is_set():
            job_id = self._queue.get()
            try:
                if job_id is None:
                    return
                with self._lock:
                    rec = self._jobs.get(job_id)
                    if rec is None or rec["_cancelled"] or rec["status"] != "queued":
                        continue
                    rec["status"] = "running"
                    rec["started_at"] = utc_now_iso()
                    scale = float(rec["_scale"])
                    muted = bool(rec["_muted"])
                t0 = time.monotonic()
                try:
                    self._run_job(job_id, scale, muted)
                    job_dir = self._safe_job_dir(job_id)
                    output_path = job_dir / "output.mp4"
                    probe = run_ffprobe(output_path)
                    size_bytes = output_path.stat().st_size
                    elapsed_ms = int((time.monotonic() - t0) * 1000)
                    with self._lock:
                        rec = self._jobs.get(job_id)
                        if rec is not None:
                            rec["status"] = "done"
                            rec["finished_at"] = utc_now_iso()
                            rec["elapsed_ms"] = elapsed_ms
                            rec["ffprobe"] = probe
                            rec["output_size_bytes"] = size_bytes
                except Exception as exc:  # noqa: BLE001
                    elapsed_ms = int((time.monotonic() - t0) * 1000)
                    with self._lock:
                        rec = self._jobs.get(job_id)
                        if rec is not None:
                            rec["status"] = "failed"
                            rec["finished_at"] = utc_now_iso()
                            rec["elapsed_ms"] = elapsed_ms
                            rec["error"] = str(exc)
                    sys.stderr.write(f"[render_api] job {job_id} failed: {exc}\n")
                    sys.stderr.flush()
            finally:
                self._queue.task_done()


class RenderAPIHandler(BaseHTTPRequestHandler):
    """HTTP request handler wired to a shared JobManager."""

    server_version = "blood-render-api/1.0"
    protocol_version = "HTTP/1.1"

    @property
    def manager(self) -> JobManager:
        return self.server.manager  # type: ignore[attr-defined]

    def log_message(self, format: str, *args: Any) -> None:  # noqa: A002
        # Keep stdout clean for the startup listening line; emit concise stderr logs.
        msg = format % args
        sys.stderr.write(f"[render_api] {self.address_string()} {msg}\n")
        sys.stderr.flush()

    def _send_json(self, code: int, payload: Any, close_conn: bool = False) -> None:
        raw = json.dumps(payload, separators=(",", ":")).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Cache-Control", "no-store")
        if close_conn:
            self.send_header("Connection", "close")
            self.close_connection = True
        self.end_headers()
        self.wfile.write(raw)

    def _parse_path(self) -> tuple[str, list[str]]:
        raw_path = urlsplit(self.path).path
        if "\x00" in raw_path or "\\" in raw_path:
            raise ValidationError("invalid path characters")
        decoded = raw_path
        for _ in range(3):
            nxt = unquote(decoded)
            if nxt == decoded:
                break
            decoded = nxt
        if "\x00" in decoded or "\\" in decoded or ".." in decoded.split("/"):
            raise ValidationError("invalid path traversal")
        segments = [seg for seg in raw_path.split("/") if seg != ""]
        return raw_path, segments

    def _read_json_body(self) -> Any:
        raw_len = self.headers.get("Content-Length")
        if raw_len is None:
            raise ValidationError("Content-Length header is required")
        try:
            length = int(raw_len)
        except ValueError as exc:
            raise ValidationError("invalid Content-Length header") from exc
        if length < 0:
            raise ValidationError("Content-Length must be non-negative")
        if length > MAX_BODY_BYTES:
            raise ValidationError(f"request body exceeds limit ({MAX_BODY_BYTES} bytes)")
        if length == 0:
            raise ValidationError("request body must not be empty")
        data = self.rfile.read(length)
        if len(data) != length:
            raise ValidationError("incomplete request body")
        try:
            text = data.decode("utf-8")
        except UnicodeDecodeError as exc:
            raise ValidationError("request body must be valid UTF-8") from exc
        try:
            return json.loads(text, parse_constant=_reject_json_constant)
        except json.JSONDecodeError as exc:
            raise ValidationError(f"invalid JSON: {exc.msg}") from exc

    def _serve_output(self, job_id: str) -> None:
        status, output_path = self.manager.get_output_path(job_id)
        if status == "missing":
            self._send_json(404, {"error": "job not found"})
            return
        if status == "missing_file":
            self._send_json(404, {"error": "rendered output file not found"})
            return
        if status != "done":
            self._send_json(409, {"error": f"job status is '{status}', output not ready"})
            return
        if output_path is None:
            self._send_json(404, {"error": "rendered output file not found"})
            return
        size = output_path.stat().st_size
        self.send_response(200)
        self.send_header("Content-Type", "video/mp4")
        self.send_header("Content-Length", str(size))
        self.send_header("Content-Disposition", f'inline; filename="{job_id}.mp4"')
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        try:
            with output_path.open("rb") as fh:
                while True:
                    chunk = fh.read(65536)
                    if not chunk:
                        break
                    self.wfile.write(chunk)
        except (BrokenPipeError, ConnectionResetError):
            return

    def do_GET(self) -> None:  # noqa: N802
        try:
            _, segments = self._parse_path()
            if segments == ["health"]:
                self._send_json(200, self.manager.health())
                return
            if segments == ["styles"]:
                styles = scan_styles(self.manager.repo_root)
                self._send_json(200, {"styles": styles, "count": len(styles)})
                return
            if segments == ["jobs"]:
                jobs = self.manager.list_jobs()
                self._send_json(200, {"jobs": jobs, "count": len(jobs)})
                return
            if len(segments) == 2 and segments[0] == "jobs":
                rec = self.manager.get_job(segments[1])
                if rec is None:
                    self._send_json(404, {"error": "job not found"})
                    return
                self._send_json(200, rec)
                return
            if len(segments) == 3 and segments[0] == "jobs" and segments[2] == "output":
                self._serve_output(segments[1])
                return
            self._send_json(404, {"error": "not found"})
        except ValidationError as exc:
            self._send_json(400, {"error": str(exc)})
        except Exception as exc:  # noqa: BLE001
            self._send_json(500, {"error": f"internal error: {exc}"})

    def do_POST(self) -> None:  # noqa: N802
        try:
            _, segments = self._parse_path()
            if segments != ["jobs"]:
                self._send_json(404, {"error": "not found"}, close_conn=True)
                return
            payload = self._read_json_body()
            scene, scale, muted, summary = validate_job_request(payload, self.manager.repo_root)
            try:
                job_id, status = self.manager.enqueue(scene, scale, muted, summary)
            except RuntimeError as exc:
                self._send_json(429, {"error": str(exc)}, close_conn=True)
                return
            self._send_json(202, {"id": job_id, "status": status})
        except ValidationError as exc:
            self._send_json(400, {"error": str(exc)}, close_conn=True)
        except Exception as exc:  # noqa: BLE001
            self._send_json(500, {"error": f"internal error: {exc}"}, close_conn=True)

    def do_DELETE(self) -> None:  # noqa: N802
        try:
            _, segments = self._parse_path()
            if len(segments) == 2 and segments[0] == "jobs":
                code, body = self.manager.delete_job(segments[1])
                self._send_json(code, body)
                return
            self._send_json(404, {"error": "not found"})
        except ValidationError as exc:
            self._send_json(400, {"error": str(exc)})
        except Exception as exc:  # noqa: BLE001
            self._send_json(500, {"error": f"internal error: {exc}"})


class RenderAPIServer(ThreadingHTTPServer):
    allow_reuse_address = True
    daemon_threads = True

    def __init__(
        self,
        server_address: tuple[str, int],
        handler_cls: type[BaseHTTPRequestHandler],
        manager: JobManager,
    ) -> None:
        self.manager = manager
        super().__init__(server_address, handler_cls)


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="HTTP render job queue API and worker runner for blood-video-engine."
    )
    parser.add_argument(
        "--host",
        default="127.0.0.1",
        help="Interface to bind (default: 127.0.0.1)",
    )
    parser.add_argument(
        "--port",
        type=int,
        default=8787,
        help="Port to listen on; pass 0 for an ephemeral free port (default: 8787)",
    )
    parser.add_argument(
        "--workers",
        type=int,
        default=2,
        help="Number of background render worker threads (default: 2)",
    )
    parser.add_argument(
        "--work-dir",
        default="./out/api_jobs",
        help="Directory storing job configs and rendered MP4s (default: ./out/api_jobs)",
    )
    parser.add_argument(
        "--engine",
        default="./engine-bin",
        help="Path to engine-bin executable (default: ./engine-bin)",
    )
    args = parser.parse_args(argv)
    if args.port < 0 or args.port > 65535:
        parser.error("--port must be between 0 and 65535")
    if args.workers < 1:
        parser.error("--workers must be >= 1")
    return args


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    repo_root = Path(__file__).resolve().parent.parent
    work_dir = Path(args.work_dir)
    if not work_dir.is_absolute():
        work_dir = Path.cwd() / work_dir
    engine_path = Path(args.engine)
    if not engine_path.is_absolute():
        engine_path = Path.cwd() / engine_path

    manager = JobManager(
        repo_root=repo_root,
        work_dir=work_dir,
        engine_path=engine_path,
        num_workers=args.workers,
    )
    manager.start()

    server = RenderAPIServer((args.host, args.port), RenderAPIHandler, manager)
    stop_event = threading.Event()

    def _handle_signal(_signum: int, _frame: Any) -> None:
        stop_event.set()

    signal.signal(signal.SIGINT, _handle_signal)
    signal.signal(signal.SIGTERM, _handle_signal)

    serve_thread = threading.Thread(target=server.serve_forever, name="http-server", daemon=True)
    serve_thread.start()

    host_bound, port_bound = server.server_address[:2]
    print(
        f"listening http://{host_bound}:{port_bound} "
        f"(workers={args.workers}, work_dir={work_dir.resolve()}, engine={engine_path.resolve()})",
        flush=True,
    )

    try:
        while not stop_event.is_set():
            stop_event.wait(timeout=0.5)
    finally:
        server.shutdown()
        server.server_close()
        serve_thread.join(timeout=5.0)
        manager.stop()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
