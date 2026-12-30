#!/usr/bin/env bash
# Downward-only layering checker for BloodFrame Phase 11 architecture tiers.
#
# Tiers:
#   Tier 0 (primitives/core): pure zero-schema primitives + codecs:
#                             errors, color_util, interpolation, camera, canvas,
#                             font, mesh3d, lottie, yuv, animations, post_fx, codecs/**
#   Tier 1 (scene/styles):    schema + modules operating on Config/Layer/Caption/Asset/
#                             PropEntry/Cue/StyleTheme:
#                             schema, styles_engine/**, films/**, assets, captions,
#                             audio_mix, batch, cues, layer_fx, props, readcheck, tracks,
#                             vector_font, scene, remotion_sdk, text_manifest, encoders,
#                             frame_cache, pick
#   Tier 2 (verify):          doctor
#   Tier 3 (cli/host):        main
#
# Usage:
#   bash scripts/check_layers.sh            # exit 1 if any upward reference exists
#   bash scripts/check_layers.sh --report   # print full tier table + violations (exit 0 unless --strict)
#   bash scripts/check_layers.sh --strict   # print violations and exit 1 on any upward ref or unmapped file
#   bash scripts/check_layers.sh --help     # show help
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

REPORT=0
STRICT=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --report) REPORT=1; shift ;;
        --strict) STRICT=1; shift ;;
        -h|--help)
            cat <<'EOF'
Usage: scripts/check_layers.sh [--report] [--strict] [--help]

Statically checks downward-only symbol references across Phase 11 tiers:
  Tier 0 (primitives/core): core/{errors,color_util,interpolation,camera,canvas,
                            font,mesh3d,lottie,yuv,animations,post_fx}.blood,
                            codecs/**/*.blood
  Tier 1 (scene/styles):    core/{schema,assets,captions,audio_mix,batch,cues,
                            layer_fx,props,readcheck,tracks,vector_font,scene,
                            remotion_sdk,text_manifest,encoders,frame_cache,
                            pick}.blood, styles_engine/**/*.blood, films/**/*.blood
  Tier 2 (verify):          core/doctor.blood
  Tier 3 (cli/host):        core/main.blood

Options:
  --report   Print full tier summary table and all upward references
  --strict   Exit 1 on any upward reference (or unmapped .blood module)
  -h, --help Show this help message and exit

Exit codes:
  0  Clean (or --report without --strict)
  1  Upward reference(s) detected (default / --strict) or unmapped file (--strict)
  2  Invalid CLI flag
EOF
            exit 0
            ;;
        *)
            echo "error: unknown option '$1' (see --help)" >&2
            exit 2
            ;;
    esac
done

exec python3 - "$REPORT" "$STRICT" <<'PY'
import os
import re
import sys

report_mode = sys.argv[1] == "1"
strict_mode = sys.argv[2] == "1"

TIER_NAMES = {
    0: "primitives/core",
    1: "scene/styles",
    2: "verify",
    3: "cli/host",
}

CORE_TIER0 = {
    # Pure primitives with zero dependency on Config/Layer/Caption/Asset/StyleTheme/CliError host.
    "errors", "color_util", "interpolation", "camera", "canvas", "font",
    "mesh3d", "lottie", "yuv", "animations", "post_fx", "scene3d", "scene3d_mesh",
}
CORE_TIER1 = {
    # Scene/model layer: defines or consumes Config, Layer, Caption, Asset, PropEntry, Cue, StyleTheme.
    "schema", "assets", "captions", "audio_mix", "batch", "cues", "layer_fx",
    "props", "readcheck", "tracks", "vector_font", "scene", "remotion_sdk",
    "text_manifest", "encoders", "frame_cache", "pick",
}
CORE_TIER2 = {"doctor"}
CORE_TIER3 = {"main"}

KEYWORDS = {
    "as", "assert", "bool", "break", "catch", "const", "continue", "defer",
    "else", "enum", "f32", "f64", "fail", "fails", "false", "fn", "for", "from",
    "i8", "i16", "i32", "i64", "if", "in", "is", "layer", "let", "loop", "match",
    "move", "mut", "namespace", "needs", "priv", "pub", "return", "service",
    "str", "struct", "test", "true", "try", "type", "u8", "u16", "u32", "u64",
    "view", "while", "with",
}

NS_RE = re.compile(r"^\s*namespace\s+([A-Za-z_][A-Za-z0-9_.]*)", re.MULTILINE)
PUB_DEF_RE = re.compile(
    r"^\s*(?:pub\s+)?(?:priv\s+)?(pub)\s+(?:(fn)\s+([A-Za-z_][A-Za-z0-9_.]*)|(struct|enum)\s+([A-Za-z_][A-Za-z0-9_]*))",
    re.MULTILINE,
)
LOCAL_BIND_RE = re.compile(
    r"\b(?:priv\s+fn|pub\s+fn|fn|struct|enum|let|for)\s+([A-Za-z_][A-Za-z0-9_]*)\b"
)
TEST_HEAD_RE = re.compile(r"\btest\b")
IDENT_TOKEN_RE = re.compile(r"([A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)*)")


def classify_file(rel_path):
    p = rel_path.replace("\\", "/")
    if p.startswith("codecs/"):
        return 0
    if p.startswith("styles_engine/") or p.startswith("films/"):
        return 1
    if p.startswith("core/") and p.endswith(".blood"):
        stem = os.path.basename(p)[:-6]
        if stem in CORE_TIER0:
            return 0
        if stem in CORE_TIER1:
            return 1
        if stem in CORE_TIER2:
            return 2
        if stem in CORE_TIER3:
            return 3
    return None


def strip_comments_strings_and_tests(src):
    """Replace comments, string/char literals, and top-level `test "..." { ... }` blocks with spaces,
    preserving all newlines so line numbers remain exact."""
    n = len(src)
    out = []
    i = 0
    brace_depth = 0
    in_test = False
    test_depth = 0
    pending_test = False

    def blank(s):
        return "".join("\n" if ch == "\n" else " " for ch in s)

    while i < n:
        ch = src[i]
        nxt = src[i + 1] if i + 1 < n else ""

        # Line comment //
        if ch == "/" and nxt == "/":
            j = src.find("\n", i)
            if j == -1:
                out.append(blank(src[i:]))
                break
            out.append(blank(src[i:j]))
            out.append("\n")
            i = j + 1
            continue

        # Block comment /* ... */ (supports nesting)
        if ch == "/" and nxt == "*":
            depth = 1
            j = i + 2
            while j < n and depth > 0:
                if src[j] == "/" and j + 1 < n and src[j + 1] == "*":
                    depth += 1
                    j += 2
                elif src[j] == "*" and j + 1 < n and src[j + 1] == "/":
                    depth -= 1
                    j += 2
                else:
                    j += 1
            out.append(blank(src[i:j]))
            i = j
            continue

        # Double-quoted string literal "..."
        if ch == '"':
            j = i + 1
            while j < n:
                if src[j] == "\\" and j + 1 < n:
                    j += 2
                    continue
                if src[j] == '"':
                    j += 1
                    break
                j += 1
            out.append(blank(src[i:j]))
            i = j
            continue

        # Char literal '...'
        if ch == "'":
            j = i + 1
            if j < n and src[j] == "\\":
                j += 2
            elif j < n:
                j += 1
            if j < n and src[j] == "'":
                j += 1
                out.append(blank(src[i:j]))
                i = j
                continue

        if in_test:
            if ch == "{":
                brace_depth += 1
                out.append(" ")
            elif ch == "}":
                brace_depth -= 1
                out.append(" ")
                if brace_depth == test_depth:
                    in_test = False
                    pending_test = False
            elif ch == "\n":
                out.append("\n")
            else:
                out.append(" ")
            i += 1
            continue

        # Detect top-level `test "..." {` blocks
        if brace_depth == 0 and ch == "t" and src[i:i + 4] == "test":
            prev_ch = src[i - 1] if i > 0 else "\n"
            next_ch = src[i + 4] if i + 4 < n else " "
            if not (prev_ch.isalnum() or prev_ch == "_") and next_ch in (" ", "\t"):
                pending_test = True
                out.append("    ")
                i += 4
                continue

        if ch == "{":
            if pending_test and brace_depth == 0:
                in_test = True
                test_depth = brace_depth
                pending_test = False
                brace_depth += 1
                out.append(" ")
                i += 1
                continue
            brace_depth += 1
        elif ch == "}":
            if brace_depth > 0:
                brace_depth -= 1

        if pending_test and ch == "\n":
            # Keep pending_test only if still expecting opening brace on next line,
            # cancel on tokens like `;`.
            pass
        if pending_test and ch == ";":
            pending_test = False

        out.append(ch)
        i += 1

    return "".join(out)


def collect_blood_files():
    roots = ("core", "styles_engine", "films", "codecs")
    files = []
    for root in roots:
        if not os.path.isdir(root):
            continue
        for dirpath, _, filenames in os.walk(root):
            for fn in sorted(filenames):
                if fn.endswith(".blood"):
                    files.append(os.path.join(dirpath, fn).replace("\\", "/"))
    return sorted(files)


def parse_file_info(rel_path):
    with open(rel_path, "r", encoding="utf-8") as fh:
        raw = fh.read()
    cleaned = strip_comments_strings_and_tests(raw)
    ns_match = NS_RE.search(cleaned)
    ns = ns_match.group(1) if ns_match else "engine"

    # Extract top-level pub fn (free functions only, skipping Type.method), pub struct, pub enum.
    pub_defs = []
    for m in PUB_DEF_RE.finditer(cleaned):
        if m.group(2) == "fn":
            sym = m.group(3)
            # Skip methods like `Coder.new` so `new` / `add` never cause false collisions.
            if "." in sym:
                continue
            pub_defs.append(sym)
        else:
            pub_defs.append(m.group(5))

    # Track file-local `priv fn`, `let`, `for` names so shadowed locals are not misread as upward calls.
    local_names = set()
    for line in cleaned.splitlines():
        pm = re.match(r"^\s*priv\s+fn\s+([A-Za-z_][A-Za-z0-9_]*)\s*[<(]", line)
        if pm:
            local_names.add(pm.group(1))
        lm = re.match(r"^\s*let\s+(?:mut\s+)?([A-Za-z_][A-Za-z0-9_]*)\b", line)
        if lm:
            local_names.add(lm.group(1))
        fm = re.match(r"^\s*for\s+([A-Za-z_][A-Za-z0-9_]*)\s+in\b", line)
        if fm:
            local_names.add(fm.group(1))

    return {
        "path": rel_path,
        "tier": classify_file(rel_path),
        "ns": ns,
        "cleaned": cleaned,
        "pub_defs": pub_defs,
        "local_names": local_names,
    }


def main():
    files = collect_blood_files()
    infos = [parse_file_info(f) for f in files]
    unmapped = [info["path"] for info in infos if info["tier"] is None]

    # Map (namespace, symbol) -> list of (path, tier)
    sym_defs = {}
    all_namespaces = set()
    for info in infos:
        if info["tier"] is None:
            continue
        all_namespaces.add(info["ns"])
        for sym in info["pub_defs"]:
            key = (info["ns"], sym)
            sym_defs.setdefault(key, []).append((info["path"], info["tier"]))

    # Precompute symbols defined ONLY strictly above a given tier for each namespace.
    # key: (ns, sym) -> (min_tier, first_definer_path)
    sym_min_tier = {}
    for key, defs in sym_defs.items():
        defs_sorted = sorted(defs, key=lambda pair: (pair[1], pair[0]))
        sym_min_tier[key] = (defs_sorted[0][1], defs_sorted[0][0])

    # Build quick lookup for qualified namespace prefixes (e.g. `engine.h264`, `h264`).
    short_to_full_ns = {}
    for ns in all_namespaces:
        short_to_full_ns[ns] = ns
        if ns.startswith("engine."):
            short_to_full_ns[ns[len("engine."):]] = ns

    violations = []
    seen_hits = set()

    for info in infos:
        src_tier = info["tier"]
        if src_tier is None:
            continue
        src_ns = info["ns"]
        src_path = info["path"]
        own_syms = set(info["pub_defs"]) | info["local_names"]
        lines = info["cleaned"].splitlines()

        for lineno, line in enumerate(lines, 1):
            stripped = line.strip()
            if not stripped:
                continue
            # Skip namespace declaration lines and pure declaration headers' own defined name.
            if stripped.startswith("namespace "):
                continue

            for m in IDENT_TOKEN_RE.finditer(line):
                tok = m.group(1)
                start, end = m.start(1), m.end(1)
                prev_ch = line[start - 1] if start > 0 else " "
                after = line[end:]
                after_stripped = after.lstrip(" \t")

                # Skip field/method tail immediately preceded by `.`.
                if prev_ch == ".":
                    continue

                # Skip struct field / parameter name label (`foo: Type`, not `foo::bar`).
                if after_stripped.startswith(":") and not after_stripped.startswith("::"):
                    continue

                # Skip declaration names (`fn name`, `struct Name`, `enum Name`, `let name`).
                prefix_before = line[:start].rstrip(" \t")
                if re.search(r"\b(?:pub\s+fn|priv\s+fn|fn|struct|enum|let|for)\s*$", prefix_before):
                    continue

                if "." in tok:
                    # Qualified symbol reference: check `ns.sym` if ns maps to a known repo namespace.
                    parts = tok.split(".")
                    sym = parts[-1]
                    qual = ".".join(parts[:-1])
                    target_ns = short_to_full_ns.get(qual)
                    if not target_ns:
                        continue
                    key = (target_ns, sym)
                    if key not in sym_min_tier:
                        continue
                    def_tier, def_path = sym_min_tier[key]
                    if def_tier > src_tier:
                        hit_key = (src_path, lineno, tok)
                        if hit_key not in seen_hits:
                            seen_hits.add(hit_key)
                            violations.append((src_path, lineno, tok, def_path, src_tier, def_tier))
                else:
                    if tok in KEYWORDS or tok in own_syms:
                        continue
                    key = (src_ns, tok)
                    if key not in sym_min_tier:
                        continue
                    def_tier, def_path = sym_min_tier[key]
                    if def_tier > src_tier:
                        hit_key = (src_path, lineno, tok)
                        if hit_key not in seen_hits:
                            seen_hits.add(hit_key)
                            violations.append((src_path, lineno, tok, def_path, src_tier, def_tier))

    if report_mode:
        print("=== Phase 11 Layering Report ===")
        for tier in (0, 1, 2, 3):
            tier_files = [i["path"] for i in infos if i["tier"] == tier]
            print(f"\nTier {tier} ({TIER_NAMES[tier]}) — {len(tier_files)} file(s):")
            for p in tier_files:
                print(f"  - {p}")
        if unmapped:
            print(f"\nUNMAPPED — {len(unmapped)} file(s):")
            for p in unmapped:
                print(f"  - {p}")
        print(f"\n=== Upward References ({len(violations)}) ===")

    if unmapped:
        for p in unmapped:
            print(f"WARN: unmapped module '{p}' (assign a tier in scripts/check_layers.sh)", file=sys.stderr)

    # Group or print each upward violation cleanly.
    for src_path, lineno, sym, def_path, src_tier, def_tier in violations:
        print(f"{src_path}:{lineno} -> {sym} ({def_path}, tier {src_tier} -> tier {def_tier})")

    if report_mode:
        # Summarize unique (src_file, def_file) upward edges for clarity.
        edges = {}
        for src_path, _, sym, def_path, src_tier, def_tier in violations:
            edges.setdefault((src_path, def_path, src_tier, def_tier), set()).add(sym)
        if edges:
            print(f"\n=== Unique Upward Module Edges ({len(edges)}) ===")
            for (src_path, def_path, src_tier, def_tier) in sorted(edges.keys()):
                syms = ", ".join(sorted(edges[(src_path, def_path, src_tier, def_tier)]))
                print(f"  {src_path} (T{src_tier}) -> {def_path} (T{def_tier}): {syms}")
        else:
            print("  (none)")

    has_fail = bool(violations) or (strict_mode and bool(unmapped))
    if not report_mode and not has_fail:
        print(f"OK: layering check passed ({len(infos)} .blood files, 0 upward references)")

    if strict_mode and has_fail:
        sys.exit(1)
    if not report_mode and violations:
        sys.exit(1)
    sys.exit(0)


main()
PY
