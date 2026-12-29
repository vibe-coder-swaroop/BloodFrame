#!/usr/bin/env python3
"""List layer kinds and the settings the bundled scenes use for them.

Usage: python3 tools/catalog.py            all kinds
       python3 tools/catalog.py KIND       settings and one example value each
       python3 tools/catalog.py -s WORD    kinds whose name or settings match
Kinds come from `engine-bin --schema`. Settings come from video.json, templates/
and examples/, so a setting no scene uses is not listed.
"""
import json, pathlib, subprocess, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

def collect(layers, found):
    for layer in layers:
        fields = found.setdefault(layer.get("kind", ""), {})
        for key, value in layer.items():
            if key not in ("kind", "children"):
                fields.setdefault(key, value)
        collect(layer.get("children", []), found)

def load():
    schema = subprocess.run([str(ROOT / "engine-bin"), "--config", "video.json", "--schema"],
                            cwd=ROOT, check=True, capture_output=True, text=True).stdout
    found = {kind: {} for kind in json.loads(schema)["layers"]}
    scenes = [ROOT / "video.json", *ROOT.glob("templates/*.json"), *ROOT.glob("examples/*.json")]
    for path in sorted(scenes):
        collect(json.loads(path.read_text(encoding="utf-8")).get("layers", []), found)
    return found

def search(found, word):
    word = word.lower()
    return [k for k, f in found.items() if word in k or any(word in name for name in f)]

def main(args):
    if not (ROOT / "engine-bin").exists():
        sys.exit("error: run `bash render.sh` once to build engine-bin")
    found = load()
    if not args:
        for kind, fields in found.items():
            print(f"{kind}{'' if fields else '  (no example yet)'}")
    elif len(args) == 2 and args[0] == "-s":
        print("\n".join(search(found, args[1])) or "no match")
    elif len(args) == 1 and args[0] in found:
        for name, value in found[args[0]].items():
            print(f"{name}: {json.dumps(value, ensure_ascii=False)[:60]}")
        if not found[args[0]]:
            print("no bundled scene uses this kind")
    else:
        sys.exit("usage: catalog.py [KIND | -s WORD]")

if __name__ == "__main__":
    main(sys.argv[1:])
