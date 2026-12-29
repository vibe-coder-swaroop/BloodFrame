#!/usr/bin/env python3
"""Check a scene's layout and timing before rendering.

Usage: python3 tools/verify_layout.py [--text] SCENE.json [...]   exit 1 on errors.
--text also measures titles and subtitles with the real text renderer.
Errors: a layer that can never be seen. Warnings: likely layout mistakes.
Only declared boxes are checked (x, y, w, h; a chart's y is its bottom edge).
One box fully inside another counts as intentional. Anchors,
animation and nested children are not measured, so a pass is not a full proof.
"""
import json, pathlib, re, subprocess, sys, tempfile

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

def check_text(scene, rows):
    """rows: lines of text_bridge's metrics.tsv (key, sprite width, height, padding)."""
    screen, layers = scene.get("width", 1280), scene.get("layers", [])
    for row in rows:
        key, sprite_w, _, pad = row.rstrip("\n").split("\t")
        match = re.fullmatch(r"l(\d+)_(title|sub)", key)
        if not match or int(match[1]) >= len(layers):
            continue
        layer = layers[int(match[1])]
        width = int(sprite_w) - 2 * int(pad)
        name = f"layers[{match[1]}] {layer.get('kind')} {match[2]}"
        if width > screen:
            yield "warning", f"{name}: text is {width}px, screen is {screen}px"
        elif layer.get("kind") == "glass_card" and layer.get("w") and width > layer["w"] - 40:
            yield "warning", f"{name}: text is {width}px, card is {layer['w']}px"
        elif (layer.get("kind") == "rich_text" and layer.get("align", "left") == "left"
              and "x" in layer and layer["x"] + width > screen):
            yield "warning", f"{name}: text runs past the right edge"

def measure(path):
    """Measure with the real renderer. Run render.sh once first to build both tools."""
    root = pathlib.Path(__file__).resolve().parent.parent
    with tempfile.TemporaryDirectory() as tmp:
        manifest = f"{tmp}/manifest.txt"
        for command in ([str(root / "engine-bin"), "--config", str(pathlib.Path(path).resolve()),
                         "--text-manifest", manifest, "--text-cache", tmp],
                        [str(root / "tools/text_bridge"), manifest, tmp, "fonts"]):
            subprocess.run(command, cwd=root, check=True, capture_output=True)
        return pathlib.Path(tmp, "metrics.tsv").read_text(encoding="utf-8").splitlines()

def main(paths):
    text = "--text" in paths
    paths = [p for p in paths if p != "--text"]
    if not paths:
        sys.exit("usage: verify_layout.py [--text] SCENE.json [...]")
    errors = 0
    for path in paths:
        scene = json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
        if "layers" not in scene:
            continue
        problems = list(check(scene))
        if text:
            problems += check_text(scene, measure(path))
        for level, message in problems:
            print(f"{path}: {level}: {message}")
            errors += level == "error"
    sys.exit(1 if errors else 0)

if __name__ == "__main__":
    main(sys.argv[1:])
