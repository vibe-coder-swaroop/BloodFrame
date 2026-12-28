#!/usr/bin/env python3
"""Warn about JSON keys that no engine struct declares (usually typos).

Usage: python3 tools/check_fields.py CONFIG.json [...]   exit 1 if any are found.
Keys are matched against every `pub` field name in the engine, not per struct,
so a real field used in the wrong place is not reported.
"""
import difflib, json, pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
FIELD = re.compile(r"(?:^\s*|[{,]\s*)pub\s+([a-z_][a-z0-9_]*)\s*:", re.M)
KNOWN = set()
for folder in ("core", "styles_engine", "films"):
    for source in (ROOT / folder).glob("*.blood"):
        KNOWN.update(FIELD.findall(source.read_text(encoding="utf-8")))

def walk(node, path):
    if isinstance(node, dict):
        for key, value in node.items():
            where = f"{path}.{key}" if path else key
            if key not in KNOWN:
                near = difflib.get_close_matches(key, KNOWN, n=1)
                yield where + (f" (did you mean '{near[0]}'?)" if near else "")
            else:
                yield from walk(value, where)
    elif isinstance(node, list):
        for i, value in enumerate(node):
            yield from walk(value, f"{path}[{i}]")

if len(sys.argv) < 2 or not KNOWN:
    sys.exit("usage: check_fields.py CONFIG.json [...] (run from an engine checkout)")
found = 0
for name in sys.argv[1:]:
    data = json.loads(pathlib.Path(name).read_text(encoding="utf-8"))
    if isinstance(data, dict) and data and all(isinstance(v, str) for v in data.values()):
        continue  # a --props file: its keys are chosen by the template author
    for problem in walk(data, ""):
        print(f"{name}: unknown key {problem}")
        found += 1
sys.exit(1 if found else 0)
