#!/usr/bin/env python3
"""Render a scene with some values changed, leaving the scene file untouched.

Usage: python3 tools/render_set.py SCENE.json OUT.mp4 --set PATH=VALUE ...
PATH uses dots, with numbers for list items: style, layers.3.title
Only values already in the scene can be changed, so typos fail loudly.
"""
import json, pathlib, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent

def apply(scene, assignment):
    path, found, raw = assignment.partition("=")
    if not found:
        raise ValueError(f"expected PATH=VALUE, got '{assignment}'")
    node, keys = scene, path.split(".")
    for i, key in enumerate(keys):
        if isinstance(node, list) and key.isdigit() and int(key) < len(node):
            key = int(key)
        elif not (isinstance(node, dict) and key in node):
            raise ValueError(f"'{path}' is not in the scene")
        if i < len(keys) - 1:
            node = node[key]
    old = node[key]
    if isinstance(old, str):
        node[key] = raw
        return
    try:
        new = json.loads(raw)
    except json.JSONDecodeError:
        new = None
    number = (int, float)
    same = type(new) is type(old) or (type(old) in number and type(new) in number)
    if not same:
        raise ValueError(f"'{path}' needs a {type(old).__name__}, got '{raw}'")
    node[key] = new

def main(args):
    if len(args) < 4 or len(args) % 2 or any(flag != "--set" for flag in args[2::2]):
        sys.exit("usage: render_set.py SCENE.json OUT.mp4 --set PATH=VALUE [--set ...]")
    source, out = pathlib.Path(args[0]).resolve(), pathlib.Path(args[1]).resolve()
    scene = json.loads(source.read_text(encoding="utf-8"))
    try:
        for assignment in args[3::2]:
            apply(scene, assignment)
    except ValueError as error:
        sys.exit(f"error: {error}")
    with tempfile.TemporaryDirectory() as tmp:
        config = pathlib.Path(tmp, "scene.json")
        config.write_text(json.dumps(scene, ensure_ascii=False), encoding="utf-8")
        sys.exit(subprocess.run(["bash", "render.sh", str(out), str(config)], cwd=ROOT).returncode)

if __name__ == "__main__":
    main(sys.argv[1:])
