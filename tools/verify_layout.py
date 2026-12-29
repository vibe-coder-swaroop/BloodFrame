#!/usr/bin/env python3
"""Check a scene's layout and timing before rendering.

Usage: python3 tools/verify_layout.py SCENE.json [...]   exit 1 on errors.
Errors: a layer that can never be seen. Warnings: likely layout mistakes.
Only declared boxes are checked (x, y, w, h; a chart's y is its bottom edge).
One box fully inside another counts as intentional. Text size, anchors,
animation and nested children are not measured, so a pass is not a full proof.
"""
import json, pathlib, sys

CARDS = {"glass_card", "bar_chart", "line_chart"}

def check(scene):
    width, height = scene.get("width", 1280), scene.get("height", 720)
    layers = scene.get("layers", [])
    total = scene.get("total_frames") or max(
        (l.get("from", 0) + l.get("duration", 0) for l in layers), default=0)
    cards = []
    for i, l in enumerate(layers):
        name = f"layers[{i}] {l.get('kind', '?')}"
        start, length = l.get("from", 0), l.get("duration")
        if length is not None and length <= 0:
            yield "error", f"{name}: duration is {length}"
        if total and start >= total:
            yield "error", f"{name}: starts at frame {start}, video ends at {total}"
        if not all(k in l for k in ("x", "y", "w", "h")) or "anchor" in l or "tracks" in l:
            continue
        x, y, w, h = l["x"], l["y"], l["w"], l["h"]
        if str(l.get("kind")).endswith("_chart"):
            y -= h  # a chart's y is its baseline
        if x >= width or y >= height or x + w <= 0 or y + h <= 0:
            yield "error", f"{name}: completely off screen"
        elif x < 0 or y < 0 or x + w > width or y + h > height:
            yield "warning", f"{name}: partly off screen"
        if l.get("kind") in CARDS:
            end = start + (length if length is not None else total)
            for other, (ox, oy, ow, oh, os, oe) in cards:
                inside = (x >= ox and y >= oy and x + w <= ox + ow and y + h <= oy + oh) or (
                    ox >= x and oy >= y and ox + ow <= x + w and oy + oh <= y + h)
                if not inside and x < ox + ow and ox < x + w and y < oy + oh and oy < y + h and start < oe and os < end:
                    yield "warning", f"{name}: overlaps {other}"
            cards.append((name, (x, y, w, h, start, end)))

def main(paths):
    if not paths:
        sys.exit("usage: verify_layout.py SCENE.json [...]")
    errors = 0
    for path in paths:
        scene = json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
        if "layers" not in scene:
            continue
        for level, message in check(scene):
            print(f"{path}: {level}: {message}")
            errors += level == "error"
    sys.exit(1 if errors else 0)

if __name__ == "__main__":
    main(sys.argv[1:])
