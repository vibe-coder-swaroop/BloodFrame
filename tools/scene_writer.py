#!/usr/bin/env python3
"""AI scene writer CLI: converts a text prompt into validated blood-video-engine scene JSON.

Supports a deterministic local planner that dynamically scans `styles/*/style.json`
as well as an optional OpenAI backend gated on the `OPENAI_API_KEY` environment variable.
All generated configs are validated directly against `./engine-bin --config <tmp> --info`.
"""

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
import urllib.error
import urllib.request

ASPECT_DIMENSIONS = {
    "16:9": (1280, 720),
    "9:16": (1080, 1920),
    "1:1": (1080, 1080),
}

HEX_RE = re.compile(r"^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})$")
TOKEN_RE = re.compile(r"[a-z0-9]+")

# Lightweight semantic associations mapping common prompt concepts to style slugs/categories/surfaces.
DOMAIN_SYNONYMS = {
    "architecture": ("blueprint", "diagram", "line_diagrams", "assembly_diagram", "isometric_book"),
    "architectural": ("blueprint", "diagram", "line_diagrams", "white_model"),
    "schematic": ("blueprint", "circuit_pcb", "diagram", "line_diagrams"),
    "engineering": ("blueprint", "hardware_teardown", "precise_mechanism", "line_diagrams"),
    "cad": ("blueprint", "diagram", "line_diagrams"),
    "technical": ("blueprint", "diagram", "line_diagrams", "hardware_teardown"),
    "drafting": ("blueprint", "pen_plotter", "line_diagrams"),
    "neon": ("neon", "retro", "glow"),
    "cyber": ("neon", "hologram_hud", "ascii_crt", "glow"),
    "cyberpunk": ("neon", "hologram_hud", "glow"),
    "synthwave": ("neon", "retro", "glow"),
    "futuristic": ("neon", "hologram_hud", "glass_showcase", "glow"),
    "product": ("glass_showcase", "dark_keynote", "screens_ui", "modern"),
    "launch": ("dark_keynote", "glass_showcase", "neon", "flash_cuts"),
    "promo": ("dark_keynote", "glass_showcase", "modern"),
    "startup": ("dark_keynote", "swiss_grid", "modern"),
    "keynote": ("dark_keynote", "modern"),
    "pitch": ("dark_keynote", "spreadsheet_deck", "modern"),
    "bar": ("bar_charts", "data_maps"),
    "chart": ("bar_charts", "data_maps"),
    "charts": ("bar_charts", "data_maps"),
    "graph": ("bar_charts", "data_maps", "oscilloscope_math"),
    "metrics": ("bar_charts", "hardcore_metrics", "data_maps"),
    "metric": ("bar_charts", "hardcore_metrics", "data_maps"),
    "kpi": ("hardcore_metrics", "bar_charts", "spreadsheet_deck", "data_maps"),
    "analytics": ("bar_charts", "hardcore_metrics", "iso_infographic", "data_maps"),
    "data": ("data_maps", "bar_charts", "iso_infographic", "hardcore_metrics"),
    "quarterly": ("bar_charts", "spreadsheet_deck", "data_maps"),
    "revenue": ("bar_charts", "spreadsheet_deck", "hardcore_metrics"),
    "growth": ("bar_charts", "iso_infographic", "data_maps"),
    "report": ("briefing_board", "bar_charts", "spreadsheet_deck"),
    "news": ("captioned_news", "news_package", "newsreel_archive"),
    "breaking": ("captioned_news", "news_package"),
    "documentary": ("dark_documentary", "edit_documentary", "archive_lighttable"),
    "history": ("comic_history", "newsreel_archive", "gilded_manuscript"),
    "code": ("terminal", "ascii_crt", "live_screencast"),
    "cli": ("terminal", "ascii_crt"),
    "terminal": ("terminal", "ascii_crt"),
    "software": ("live_screencast", "desktop_tour", "terminal", "screens_ui"),
    "tutorial": ("whiteboard", "sketchnote", "instruction_sheet", "chalkboard"),
    "lesson": ("chalkboard", "whiteboard", "sketchnote"),
    "math": ("oscilloscope_math", "chalkboard", "whiteboard"),
    "education": ("chalkboard", "whiteboard", "sketchnote", "sketch_board"),
    "science": ("microscope_view", "lidar_survey", "instruments"),
    "map": ("map_route", "transit_diagram", "satellite_brief", "data_maps"),
    "travel": ("map_route", "transit_diagram", "urban_sketch"),
    "retro": ("retro", "silent_film", "pixel_art", "neon"),
    "pixel": ("pixel_art", "hd_2d_rpg", "games"),
    "game": ("game_show", "pixel_art", "microgame_rush", "games"),
    "vintage": ("vintage_collage", "newsreel_archive", "silent_film", "print"),
    "editorial": ("printed_long_take", "swiss_grid", "engraving_plate", "print"),
    "poster": ("silkscreen_poster", "risograph", "pop_art_dots", "bauhaus_blocks"),
    "paper": ("paper_cut", "paper_popup", "marker_paper", "craft"),
    "sketch": ("sketchnote", "tablet_sketch", "urban_sketch", "sketch_board"),
    "art": ("watercolour", "impasto_paint", "ink_wash", "painting"),
    "japanese": ("ukiyoe_print", "ink_wash", "manga_panels"),
    "circuit": ("circuit_pcb", "hardware_teardown", "line_diagrams"),
    "hardware": ("hardware_teardown", "circuit_pcb", "precise_mechanism"),
    "minimal": ("swiss_grid", "dark_keynote", "one_line_art"),
    "swiss": ("swiss_grid", "modern"),
}

STOP_WORDS = {
    "a", "an", "and", "are", "as", "at", "be", "by", "for", "from", "in", "into",
    "is", "it", "of", "on", "or", "our", "show", "showing", "that", "the", "this",
    "to", "with", "about", "create", "make", "build", "video", "scene", "clip",
    "featuring", "using", "styled", "style", "theme", "over", "under", "between",
}

CHART_KEYWORDS = {
    "bar", "bars", "chart", "charts", "graph", "metric", "metrics", "kpi", "kpis",
    "quarterly", "revenue", "growth", "sales", "benchmark", "comparison", "compare",
    "analytics", "score", "scores", "adoption", "latency", "throughput", "stats",
}

SHAPE_BY_CATEGORY = {
    "diagram": ("mesh_3d", "octahedron"),
    "line_diagrams": ("mesh_3d", "cube"),
    "3d_miniature": ("mesh_3d", "pyramid"),
    "retro": ("mesh_3d", "octahedron"),
    "screens_ui": ("mesh_3d", "cube"),
    "data_maps": ("shape", "polygon"),
    "modern": ("shape", "diamond"),
    "graphic": ("shape", "polygon"),
    "graphic_type": ("shape", "star"),
    "games": ("shape", "star"),
    "craft": ("shape", "circle"),
    "traditional_crafts": ("shape", "circle"),
    "painting": ("shape", "circle"),
    "print": ("shape", "diamond"),
    "sketch_board": ("shape", "triangle"),
    "board": ("shape", "triangle"),
    "cartoons": ("shape", "star"),
    "instruments": ("shape", "polygon"),
    "light_lines": ("shape", "diamond"),
    "edit_documentary": ("shape", "polygon"),
    "film_tape": ("shape", "circle"),
}

ALLOWED_LAYER_KINDS = {
    "camera", "aurora_bg", "wave_ribbon", "particles", "vector_text", "badge",
    "glass_card", "rotated_card", "ring_chart", "line_chart", "sliding_card",
    "circle_pulse", "audio_meter", "lower_third", "bar_chart", "iris", "dissolve",
    "flash", "line_wipe", "curtain", "clock_wipe", "slide_wipe", "dip_to_color",
    "light_leak", "rich_text", "typewriter", "text", "rect", "gradient_rect",
    "noise_bg", "shape", "counter", "mesh_3d", "sketch_stroke",
}

ALLOWED_ANIMS = {
    "slide_up", "slide_down", "slide_left", "slide_right", "fade", "pop",
    "bounce", "zoom_in", "elastic_drop", "float_wave", "cinematic_sweep",
    "wipe_left", "typewriter", "none",
}


def normalize_hex(value, fallback):
    if not isinstance(value, str):
        return fallback
    s = value.strip()
    if not HEX_RE.match(s):
        return fallback
    if len(s) == 4:
        return "#" + "".join(ch * 2 for ch in s[1:]).lower()
    return s.lower()


def hex_to_rgb(hx):
    s = normalize_hex(hx, "#000000")[1:]
    return int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16)


def relative_luminance(hx):
    r, g, b = hex_to_rgb(hx)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def blend_hex(hx_a, hx_b, t):
    ra, ga, ba = hex_to_rgb(hx_a)
    rb, gb, bb = hex_to_rgb(hx_b)
    t = max(0.0, min(1.0, t))
    r = round(ra + (rb - ra) * t)
    g = round(ga + (gb - ga) * t)
    b = round(ba + (bb - ba) * t)
    return f"#{r:02x}{g:02x}{b:02x}"


def stem_token(tok):
    if len(tok) > 4 and tok.endswith("ies"):
        return tok[:-3] + "y"
    if len(tok) > 3 and tok.endswith("s") and not tok.endswith("ss"):
        return tok[:-1]
    return tok


def find_repo_and_styles_dir():
    cwd_styles = os.path.join(os.getcwd(), "styles")
    if os.path.isdir(cwd_styles):
        return os.getcwd(), cwd_styles
    script_repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    script_styles = os.path.join(script_repo, "styles")
    if os.path.isdir(script_styles):
        return script_repo, script_styles
    return os.getcwd(), cwd_styles


def load_style_packs(styles_dir):
    packs = {}
    if not os.path.isdir(styles_dir):
        return packs
    for entry in sorted(os.listdir(styles_dir)):
        style_path = os.path.join(styles_dir, entry, "style.json")
        if not os.path.isfile(style_path):
            continue
        try:
            with open(style_path, "r", encoding="utf-8") as fh:
                data = json.load(fh)
        except (OSError, json.JSONDecodeError):
            continue
        slug = str(data.get("slug") or entry).strip()
        if not slug:
            continue
        data["slug"] = slug
        data["name"] = str(data.get("name") or slug).strip()
        data["category"] = str(data.get("category") or "modern").strip()
        data["surface"] = str(data.get("surface") or "flat").strip()
        packs[slug] = data
    return packs


def default_style_meta(slug):
    return {
        "slug": slug,
        "name": slug,
        "category": "modern",
        "surface": "glow",
        "is_light": False,
        "bg_top_hex": "#0c1224",
        "bg_bottom_hex": "#070b18",
        "accent_hex": "#38bdf8",
        "secondary_hex": "#f59e0b",
        "text_hex": "#f8fafc",
        "muted_text_hex": "#94a3b8",
        "font_display": "",
        "font_body": "",
        "font_mono": "",
        "transition_default": "dip_to_color",
    }


def list_builtin_styles(validate_bin, run_cwd):
    if not os.path.isfile(validate_bin) or not os.access(validate_bin, os.X_OK):
        return set()
    try:
        proc = subprocess.run(
            [validate_bin, "--list-styles"],
            cwd=run_cwd,
            capture_output=True,
            text=True,
            check=False,
            timeout=15,
        )
    except (OSError, subprocess.SubprocessError):
        return set()
    if proc.returncode != 0:
        return set()
    names = set()
    for line in proc.stdout.splitlines():
        parts = line.strip().split()
        if parts:
            names.add(parts[0])
    return names


def resolve_palette(pack):
    bg_top = normalize_hex(pack.get("bg_top_hex"), "#0f172a")
    is_light = bool(pack.get("is_light", relative_luminance(bg_top) > 140))
    bg_bottom = normalize_hex(
        pack.get("bg_bottom_hex"),
        blend_hex(bg_top, "#cbd5e1" if is_light else "#020617", 0.28),
    )
    accent = normalize_hex(pack.get("accent_hex"), "#2563eb" if is_light else "#38bdf8")
    secondary = normalize_hex(pack.get("secondary_hex"), "#0f766e" if is_light else "#facc15")
    text = normalize_hex(pack.get("text_hex"), "#0f172a" if is_light else "#f8fafc")
    muted = normalize_hex(
        pack.get("muted_text_hex"),
        blend_hex(text, bg_top, 0.35),
    )
    if is_light:
        cap_bg = normalize_hex(pack.get("card_bg_hex"), bg_top)
        if relative_luminance(cap_bg) > 165:
            cap_text = text if relative_luminance(text) < 120 else "#0f172a"
            cap_alpha = 230
        else:
            cap_text = "#f8fafc"
            cap_alpha = 220
    else:
        cap_bg = blend_hex(bg_bottom, "#05070d", 0.45)
        cap_text = text if relative_luminance(text) > 155 else "#f8fafc"
        cap_alpha = 212
    # Ensure dip transition color harmonizes smoothly with the style background.
    dip_a = blend_hex(bg_bottom, "#05070c" if not is_light else bg_top, 0.35)
    dip_b = blend_hex(bg_top, accent, 0.12)
    return {
        "is_light": is_light,
        "bg_top": bg_top,
        "bg_bottom": bg_bottom,
        "accent": accent,
        "secondary": secondary,
        "text": text,
        "muted": muted,
        "cap_bg": cap_bg,
        "cap_text": cap_text,
        "cap_alpha": cap_alpha,
        "dip_a": dip_a,
        "dip_b": dip_b,
        "font_display": str(pack.get("font_display") or "").strip(),
        "font_body": str(pack.get("font_body") or "").strip(),
        "font_mono": str(pack.get("font_mono") or "").strip(),
    }


def match_style(prompt, packs, override_slug, validate_bin, run_cwd):
    if override_slug:
        norm = override_slug.strip().lower().replace("-", "_").replace(" ", "_")
        if norm in packs:
            return packs[norm]
        for slug, data in packs.items():
            if slug.lower() == norm or data["name"].lower() == override_slug.strip().lower():
                return data
        builtins = list_builtin_styles(validate_bin, run_cwd)
        if norm in builtins:
            return default_style_meta(norm)
        sample = ", ".join(sorted(packs.keys())[:10])
        raise ValueError(
            f"unknown style '{override_slug}' (not found in styles/*/style.json; examples: {sample})"
        )

    if not packs:
        return default_style_meta("blueprint")

    prompt_low = prompt.lower()
    prompt_norm = re.sub(r"[^a-z0-9]+", " ", prompt_low).strip()
    prompt_tokens = TOKEN_RE.findall(prompt_low)
    prompt_stems = {stem_token(t) for t in prompt_tokens}
    prompt_tok_set = set(prompt_tokens)

    # Expand synonyms strictly from prompt tokens.
    expanded = set()
    for tok in prompt_tok_set:
        for hint in DOMAIN_SYNONYMS.get(tok, ()):
            expanded.add(hint)
        st = stem_token(tok)
        if st != tok:
            for hint in DOMAIN_SYNONYMS.get(st, ()):
                expanded.add(hint)

    best_score = -1
    best_pack = None
    for slug in sorted(packs.keys()):
        data = packs[slug]
        slug_norm = slug.lower().replace("_", " ")
        name_norm = re.sub(r"[^a-z0-9]+", " ", data["name"].lower()).strip()
        slug_tokens = TOKEN_RE.findall(slug_norm)
        slug_stems = {stem_token(t) for t in slug_tokens}
        name_tokens = TOKEN_RE.findall(name_norm)
        name_stems = {stem_token(t) for t in name_tokens}
        category = data["category"].lower()
        cat_tokens = set(TOKEN_RE.findall(category))
        cat_stems = {stem_token(t) for t in cat_tokens}
        surface = data["surface"].lower()
        surf_tokens = set(TOKEN_RE.findall(surface))

        score = 0
        # Exact slug phrase or stem-normalized phrase match gets top priority.
        if slug_norm and re.search(rf"\b{re.escape(slug_norm)}\b", prompt_norm):
            score += 120
        elif name_norm and name_norm != slug_norm and re.search(rf"\b{re.escape(name_norm)}\b", prompt_norm):
            score += 105
        else:
            slug_stem_phrase = " ".join(stem_token(t) for t in slug_tokens)
            prompt_stem_phrase = " ".join(stem_token(t) for t in prompt_tokens)
            if slug_stem_phrase and re.search(rf"\b{re.escape(slug_stem_phrase)}\b", prompt_stem_phrase):
                score += 110

        matched_slug = slug_stems & prompt_stems
        score += len(matched_slug) * 24
        if slug_stems and matched_slug == slug_stems:
            score += 45

        score += len((name_stems - slug_stems) & prompt_stems) * 14
        score += len(cat_stems & prompt_stems) * 10
        score += len(surf_tokens & prompt_tok_set) * 6

        if slug.lower() in expanded:
            score += 36
        if category in expanded:
            score += 16
        if surface in expanded:
            score += 8

        # Small preference for explicit dark/light mood requests.
        if "dark" in prompt_tok_set and not data.get("is_light", False):
            score += 8
        if ("light" in prompt_tok_set or "clean" in prompt_tok_set) and data.get("is_light", False):
            score += 8

        if score > best_score:
            best_score = score
            best_pack = data

    if best_score <= 0:
        return packs.get("dark_keynote") or packs.get("blueprint") or packs[sorted(packs.keys())[0]]
    return best_pack


def clean_phrase(text):
    text = re.sub(r"\s+", " ", text).strip(" \t\r\n-•*:;,.")
    return text


DANGLING_TAIL_WORDS = {
    "a", "an", "and", "as", "at", "by", "for", "from", "in", "into",
    "of", "on", "or", "the", "to", "with", "over", "under", "between",
}


def smart_title(text, max_words=5, max_chars=36):
    cleaned = clean_phrase(text)
    if not cleaned:
        return "Visual Story"
    words = cleaned.split()
    chosen = words[:max_words]
    out_words = []
    total = 0
    for w in chosen:
        add = len(w) + (1 if out_words else 0)
        if total + add > max_chars and out_words:
            break
        out_words.append(w)
        total += add
    while len(out_words) > 1 and out_words[-1].lower().strip(".,:;-") in DANGLING_TAIL_WORDS:
        out_words.pop()
    # Capitalize fully-lowercase words while preserving mixed-case/acronyms (e.g., FFI, Pulse, v2.0).
    cased = []
    for w in out_words:
        if w.islower() and not re.match(r"^v\d", w):
            cased.append(w[:1].upper() + w[1:])
        else:
            cased.append(w)
    return " ".join(cased) if cased else "Visual Story"


def truncate_text(text, max_chars):
    text = clean_phrase(text)
    if len(text) <= max_chars:
        return text
    cut = text[: max_chars - 1].rsplit(" ", 1)[0]
    if not cut:
        cut = text[: max_chars - 1]
    return cut.rstrip(" ,;:-") + "…"


def sentence_case(text):
    text = clean_phrase(text)
    if text and text[0].islower() and not re.match(r"^v\d", text):
        return text[0].upper() + text[1:]
    return text


def extract_labeled_bars(prompt):
    # Matches patterns like "Q1 42", "Q1: 42%", "API = 95", "2025: 120".
    pattern = re.compile(
        r"\b([A-Za-z][A-Za-z0-9_+/\-]{0,11}|20\d{2})\s*(?:[:=]\s*|\s+)(\d{1,6}(?:\.\d+)?)\s*(%|x|k|K|ms|M|B)?(?=\s|$|,|;|/|\||\.|\))"
    )
    skip_labels = {
        "for", "in", "by", "at", "of", "to", "from", "with", "under", "over",
        "fps", "sec", "second", "seconds", "min", "hour", "step", "phase",
        "version", "part", "act", "scene", "slide", "layer", "page",
    }
    bars = []
    seen = set()
    for match in pattern.finditer(prompt):
        raw_label, raw_num, unit = match.group(1), match.group(2), match.group(3) or ""
        low = raw_label.lower()
        if low in skip_labels or low in STOP_WORDS:
            continue
        if unit in ("s", "ms") and len(bars) == 0 and low in ("duration", "lasts", "runs"):
            continue
        try:
            val = float(raw_num)
        except ValueError:
            continue
        int_val = max(1, min(1000000, int(round(val))))
        label = raw_label.upper() if len(raw_label) <= 3 else raw_label[:12]
        if label.lower() in seen:
            continue
        seen.add(label.lower())
        bars.append({"label": label, "value": int_val})
        if len(bars) >= 6:
            break
    return bars


def extract_headline_kpi(prompt):
    # Prefer percentages first (natural for ring_chart).
    pct_match = re.search(r"(?<![A-Za-z0-9])(\d{1,3}(?:\.\d+)?)\s*%", prompt)
    if pct_match:
        val = float(pct_match.group(1))
        if 1 <= val <= 100:
            return {"kind": "ring", "value": val, "label": "TARGET METRIC", "prefix": "", "suffix": "%", "decimals": 0}
    # Next prefer explicit KPI units/prefixes ($, x, k, K, M, B, ms, +), ignoring versions like v2.0.
    unit_re = re.compile(
        r"(?<![A-Za-z])(\$|(?<![vV]))(\d{1,5}(?:\.\d+)?)\s*(x|X|k|K|M|B|ms|\+)?\s*([A-Za-z]{3,16})?(?=\s|$|,|;|/|\||\.|\))"
    )
    skip_prev = {"v", "ver", "version", "phase", "part", "step", "act", "scene", "rev"}
    skip_nouns = {"fps", "sec", "second", "seconds", "px", "by", "in", "of", "and", "for", "with"}
    fallback_num = None
    for match in unit_re.finditer(prompt):
        prefix = match.group(1) if match.group(1) == "$" else ""
        raw_num = match.group(2)
        suffix = (match.group(3) or "")
        if suffix == "X":
            suffix = "x"
        noun = (match.group(4) or "").strip()
        before = prompt[: match.start()].rstrip().lower()
        prev_word = before.split()[-1].strip(".,:;-") if before.split() else ""
        if prev_word in skip_prev:
            continue
        raw_val = float(raw_num)
        if raw_val <= 0 or noun.lower() in skip_nouns:
            continue
        label = noun.upper()[:16] if noun else "KEY METRIC"
        decimals = 1 if "." in raw_num else 0
        cand = {
            "kind": "counter",
            "value": raw_val,
            "label": label,
            "prefix": prefix,
            "suffix": suffix,
            "decimals": decimals,
        }
        if prefix or suffix:
            return cand
        if fallback_num is None:
            fallback_num = cand
    return fallback_num


def is_bar_pair_fragment(seg):
    return bool(re.fullmatch(r"(?:[A-Za-z][A-Za-z0-9_+/\-]{0,11}|20\d{2})\s*(?:[:=]\s*|\s+)\d+(?:\.\d+)?%?", seg.strip()))


def extract_prompt_info(prompt, style_pack):
    raw = clean_phrase(prompt)
    # Split clauses across strong delimiters (including ': ' without breaking times like 12:30).
    segments = [clean_phrase(s) for s in re.split(r"[;\n\|]+|:\s+|(?<!\d)\.(?!\d)|[!?]+|,\s+", raw)]
    segments = [s for s in segments if s]
    if not segments:
        segments = [raw]

    tokens = TOKEN_RE.findall(raw.lower())
    tok_set = set(tokens)
    category = style_pack.get("category", "modern").replace("_", " ").upper()

    bars = extract_labeled_bars(raw)
    wants_chart = bool(tok_set & CHART_KEYWORDS) or len(bars) >= 2
    if wants_chart and len(bars) < 2:
        # Derive deterministic, domain-matched chart bars from prompt tokens or classic quarters.
        keywords = []
        for t in tokens:
            if t not in STOP_WORDS and t not in CHART_KEYWORDS and len(t) >= 3 and not t.isdigit():
                cap = t.upper() if len(t) <= 3 else t.capitalize()[:10]
                if cap.lower() not in {k.lower() for k in keywords}:
                    keywords.append(cap)
            if len(keywords) >= 4:
                break
        if len(keywords) >= 3:
            labels = keywords[:4]
        else:
            labels = ["Q1", "Q2", "Q3", "Q4"]
        seed_base = sum(ord(c) for c in raw) % 17
        defaults = [38 + seed_base, 56 + seed_base, 74 + (seed_base // 2), 96]
        bars = [{"label": lbl, "value": max(10, min(100, val))} for lbl, val in zip(labels, defaults)]

    kpi = extract_headline_kpi(raw)

    # Pick concise hero title from the opening clause (stripping leading "create a video about...").
    lead = re.sub(
        r"^(?:create|make|build|generate|produce)\s+(?:a|an|the)?\s*(?:short\s+)?(?:video|clip|scene|promo|explainer|demo|reel)?\s*(?:about|for|of|showing|on)?\s*",
        "",
        segments[0],
        flags=re.IGNORECASE,
    )
    lead = clean_phrase(lead) or segments[0]
    title = smart_title(lead, max_words=4, max_chars=36)

    non_pair_segs = [s for s in segments[1:] if not is_bar_pair_fragment(s)]
    if non_pair_segs:
        subtitle = sentence_case(truncate_text(non_pair_segs[0], 68))
    elif wants_chart and len(bars) >= 2:
        subtitle = truncate_text(f"{bars[0]['label']} {bars[0]['value']} to {bars[-1]['label']} {bars[-1]['value']} trend", 68)
    else:
        style_label = style_pack["name"].replace("_", " ").title()
        subtitle = truncate_text(f"{style_label} visual sequence • structured for motion", 68)

    # Build up to 3 beat cards from prompt phrases or semantic keywords.
    beats = []
    for seg in segments:
        cleaned = sentence_case(truncate_text(seg, 58))
        if cleaned and cleaned.lower() not in {b["sub"].lower() for b in beats}:
            beats.append({
                "title": smart_title(seg, max_words=3, max_chars=26),
                "sub": cleaned,
            })
        if len(beats) >= 3:
            break

    meaningful_words = [
        t for t in tokens
        if t not in STOP_WORDS and len(t) >= 3 and not t.isdigit()
    ]
    fallback_beats = [
        ("System Overview", "Clear structure and modular layers"),
        ("Core Signal", "Focused visual pacing and contrast"),
        ("Next Milestone", "Built to scale across every aspect"),
    ]
    if meaningful_words and len(beats) < 3:
        focus = " ".join(w.capitalize() for w in meaningful_words[:2])
        fallback_beats[0] = (smart_title(focus, max_words=2, max_chars=24), truncate_text(raw, 56))
    for fb_title, fb_sub in fallback_beats:
        if len(beats) >= 3:
            break
        if fb_title.lower() not in {b["title"].lower() for b in beats}:
            beats.append({"title": fb_title, "sub": fb_sub})

    if "launch" in tok_set or "product" in tok_set or "promo" in tok_set:
        badge_label = "PRODUCT LAUNCH"
        outro_title = "Ship It Today"
        outro_sub = "Built with Blood Video Engine"
    elif wants_chart:
        badge_label = "METRICS BRIEF"
        outro_title = "Track What Matters"
        outro_sub = truncate_text(f"{title} • Data-driven summary", 58)
    elif "architecture" in tok_set or "blueprint" in tok_set or "system" in tok_set:
        badge_label = "SYSTEM BLUEPRINT"
        outro_title = "Ready To Build"
        outro_sub = truncate_text(f"{title} • Modular architecture", 58)
    else:
        badge_label = f"{category[:16]} BRIEF"
        outro_title = "Thanks For Watching"
        outro_sub = truncate_text(f"{title} • Generated scene", 58)

    # Captions mirror the 3 acts cleanly.
    cap1 = truncate_text(segments[0], 64)
    if cap1 and cap1[0].islower():
        cap1 = cap1[0].upper() + cap1[1:]
    if wants_chart:
        top_bar = max(bars, key=lambda b: b["value"])
        cap2 = truncate_text(f"Peak indicator: {top_bar['label']} reaches {top_bar['value']}", 64)
    elif kpi is not None:
        val_txt = f"{kpi['value']:.{kpi['decimals']}f}" if kpi["decimals"] else f"{int(round(kpi['value']))}"
        cap2 = truncate_text(f"Key highlight: {kpi['prefix']}{val_txt}{kpi['suffix']} — {beats[0]['title']}", 64)
    else:
        cap2 = truncate_text(beats[1]["sub"] if len(beats) > 1 else subtitle, 64)
    cap3 = truncate_text(f"{outro_title} — {outro_sub}", 64)

    return {
        "title": title,
        "subtitle": subtitle,
        "badge_label": badge_label,
        "wants_chart": wants_chart,
        "bars": bars,
        "kpi": kpi,
        "beats": beats[:3],
        "outro_title": outro_title,
        "outro_sub": outro_sub,
        "captions": [cap1, cap2, cap3],
        "prompt_tokens": tok_set,
    }


def make_accent_layer(style_pack, palette, frm, dur, cx, cy, size):
    category = style_pack.get("category", "modern")
    kind, shape = SHAPE_BY_CATEGORY.get(category, ("shape", "polygon"))
    if kind == "mesh_3d":
        return {
            "kind": "mesh_3d",
            "name": "accent_mesh",
            "shape": shape,
            "from": frm,
            "duration": dur,
            "x": int(cx),
            "y": int(cy),
            "size": int(size),
            "rx_deg": 18.0,
            "ry_deg": 32.0,
            "color_hex": palette["accent"],
            "edge_hex": palette["secondary"],
            "wireframe": True,
        }
    return {
        "kind": "shape",
        "name": "accent_shape",
        "shape": shape,
        "anchor": "center",
        "from": frm,
        "duration": dur,
        "x": int(cx),
        "y": int(cy),
        "w": int(size * 2),
        "h": int(size * 2),
        "points": 6 if shape == "polygon" else 5,
        "color_hex": palette["accent"],
        "grad_end_hex": palette["secondary"],
        "stroke_hex": palette["text"],
        "stroke_width": 2.0,
        "anim": "pop",
        "alpha": 235,
    }


def build_local_scene(prompt, style_pack, aspect, duration_s, fps):
    width, height = ASPECT_DIMENSIONS[aspect]
    total_frames = max(30, int(round(duration_s * fps)))
    palette = resolve_palette(style_pack)
    info = extract_prompt_info(prompt, style_pack)

    # Split into 3 acts so midpoint frame sits solidly inside Act 2 (outside transitions).
    s1_end = max(10, int(round(total_frames * 0.30)))
    s2_end = max(s1_end + 12, int(round(total_frames * 0.75)))
    if s2_end >= total_frames - 6:
        s2_end = max(s1_end + 6, total_frames - 6)
    s1_dur = s1_end
    s2_dur = s2_end - s1_end
    s3_dur = total_frames - s2_end

    trans_dur = max(6, min(int(round(fps * 0.5)), s1_dur // 2, s2_dur // 3, max(6, s3_dur // 2)))
    tr1_from = max(0, s1_end - trans_dur // 2)
    tr2_from = max(0, s2_end - trans_dur // 2)
    if tr2_from + trans_dur > total_frames:
        trans_dur = max(4, total_frames - tr2_from)

    layers = []
    surface = style_pack.get("surface", "flat")

    # Ambient backdrop layers.
    layers.append({
        "kind": "aurora_bg",
        "name": "backdrop_aurora",
        "from": 0,
        "duration": total_frames,
        "alpha": 90 if surface == "grid" else (120 if surface == "glow" else 85),
    })
    if surface == "glow" or style_pack.get("category") in ("retro", "screens_ui", "light_lines"):
        layers.append({
            "kind": "particles",
            "name": "ambient_particles",
            "from": 0,
            "duration": total_frames,
            "count": 20 if aspect == "9:16" else 24,
            "alpha": 145,
        })
    elif surface == "grid":
        layers.append({
            "kind": "wave_ribbon",
            "name": "grid_ribbon",
            "from": 0,
            "duration": total_frames,
            "y": int(height * 0.86),
            "h": 22 if aspect == "16:9" else 30,
            "count": 2,
            "alpha": 95,
        })

    short_title = len(info["title"].split()) <= 4

    # Aspect-specific coordinates keeping safe margins above the bottom caption pill.
    if aspect == "16:9":
        layers.extend([
            {
                "kind": "badge",
                "name": "act1_badge",
                "from": 0,
                "duration": s1_dur,
                "x": 86,
                "y": 148,
                "title": info["badge_label"],
                "anim": "fade",
            },
            {
                "kind": "rich_text",
                "name": "act1_title",
                "from": min(4, s1_dur - 1),
                "duration": max(1, s1_dur - min(4, s1_dur - 1)),
                "x": 86,
                "y": 218,
                "max_width": 700,
                "title": info["title"],
                "subtitle": info["subtitle"],
                "size": 58,
                "weight": 800,
                "stagger_mode": "word" if short_title else "",
                "stagger_ms": 80,
                "anim": "slide_up",
                "color_hex": palette["text"],
            },
            make_accent_layer(style_pack, palette, 0, s1_dur, 1005, 345, 118),
        ])

        # Act 2: bar chart or KPI + beat cards.
        layers.append({
            "kind": "badge",
            "name": "act2_badge",
            "from": s1_end,
            "duration": s2_dur,
            "x": 86,
            "y": 54,
            "title": "KEY METRICS" if info["wants_chart"] else "CORE HIGHLIGHTS",
            "anim": "fade",
        })
        if info["wants_chart"]:
            layers.append({
                "kind": "rich_text",
                "name": "act2_heading",
                "from": s1_end,
                "duration": s2_dur,
                "x": 86,
                "y": 108,
                "max_width": 1080,
                "title": info["title"],
                "size": 40,
                "weight": 800,
                "anim": "fade",
                "color_hex": palette["text"],
            })
            layers.append({
                "kind": "bar_chart",
                "name": "act2_bars",
                "from": s1_end,
                "duration": s2_dur,
                "x": 96,
                "y": 556,
                "w": 1088,
                "h": 286,
                "radius": 12,
                "bars": info["bars"],
            })
        else:
            layers.append({
                "kind": "rich_text",
                "name": "act2_heading",
                "from": s1_end,
                "duration": s2_dur,
                "x": 86,
                "y": 112,
                "max_width": 1108,
                "title": info["title"],
                "size": 36,
                "weight": 800,
                "anim": "fade",
                "color_hex": palette["text"],
            })
            card_y = 186
            for idx, beat in enumerate(info["beats"][:3]):
                delay = min(idx * max(3, int(fps * 0.14)), max(0, s2_dur - 6))
                layers.append({
                    "kind": "glass_card",
                    "name": f"act2_card_{idx + 1}",
                    "from": s1_end + delay,
                    "duration": max(1, s2_dur - delay),
                    "x": 86,
                    "y": card_y + idx * 144,
                    "w": 680,
                    "h": 126,
                    "radius": 16,
                    "size": 24,
                    "title": beat["title"],
                    "subtitle": beat["sub"],
                    "anim": "slide_right",
                    "color_hex": palette["text"],
                })
            kpi = info["kpi"]
            if kpi and kpi["kind"] == "ring":
                layers.append({
                    "kind": "ring_chart",
                    "name": "act2_kpi_ring",
                    "from": s1_end,
                    "duration": s2_dur,
                    "x": 990,
                    "y": 370,
                    "radius": 112,
                    "thickness": 20.0,
                    "value": round(kpi["value"], 1),
                    "title": kpi["label"],
                    "color_hex": palette["accent"],
                })
            elif kpi and kpi["kind"] == "counter":
                layers.append({
                    "kind": "counter",
                    "name": "act2_kpi_counter",
                    "from": s1_end,
                    "duration": s2_dur,
                    "x": 990,
                    "y": 300,
                    "align": "center",
                    "size": 68,
                    "from_val": 0.0,
                    "to_val": kpi["value"],
                    "prefix": kpi["prefix"],
                    "suffix": kpi["suffix"],
                    "decimals": kpi["decimals"],
                    "color_hex": palette["accent"],
                })
                layers.append({
                    "kind": "rich_text",
                    "name": "act2_kpi_label",
                    "from": s1_end,
                    "duration": s2_dur,
                    "x": 990,
                    "y": 392,
                    "align": "center",
                    "title": kpi["label"],
                    "size": 22,
                    "weight": 700,
                    "anim": "fade",
                    "color_hex": palette["muted"],
                })
                layers.append(make_accent_layer(style_pack, palette, s1_end, s2_dur, 990, 500, 52))
            else:
                layers.append(make_accent_layer(style_pack, palette, s1_end, s2_dur, 990, 385, 118))

        # Act 3: outro card.
        layers.extend([
            {
                "kind": "circle_pulse",
                "name": "outro_pulse",
                "from": s2_end,
                "duration": s3_dur,
                "x": 640,
                "y": 330,
                "radius": 240,
                "alpha": 165,
            },
            {
                "kind": "badge",
                "name": "outro_badge",
                "from": s2_end,
                "duration": s3_dur,
                "x": 640,
                "y": 196,
                "align": "center",
                "title": style_pack["name"].replace("_", " ").upper(),
                "anim": "fade",
            },
            {
                "kind": "rich_text",
                "name": "outro_title",
                "from": s2_end,
                "duration": s3_dur,
                "x": 640,
                "y": 274,
                "align": "center",
                "max_width": 980,
                "title": info["outro_title"],
                "subtitle": info["outro_sub"],
                "size": 62,
                "weight": 800,
                "anim": "zoom_in",
                "color_hex": palette["text"],
            },
        ])
        cap_size = 22

    elif aspect == "9:16":
        layers.extend([
            {
                "kind": "badge",
                "name": "act1_badge",
                "from": 0,
                "duration": s1_dur,
                "x": 540,
                "y": 320,
                "align": "center",
                "title": info["badge_label"],
                "anim": "fade",
            },
            {
                "kind": "rich_text",
                "name": "act1_title",
                "from": min(4, s1_dur - 1),
                "duration": max(1, s1_dur - min(4, s1_dur - 1)),
                "x": 540,
                "y": 410,
                "align": "center",
                "max_width": 900,
                "title": info["title"],
                "subtitle": info["subtitle"],
                "size": 74,
                "weight": 800,
                "anim": "slide_up",
                "color_hex": palette["text"],
            },
            make_accent_layer(style_pack, palette, 0, s1_dur, 540, 1180, 175),
        ])

        layers.append({
            "kind": "badge",
            "name": "act2_badge",
            "from": s1_end,
            "duration": s2_dur,
            "x": 540,
            "y": 170,
            "align": "center",
            "title": "KEY METRICS" if info["wants_chart"] else "CORE HIGHLIGHTS",
            "anim": "fade",
        })
        layers.append({
            "kind": "rich_text",
            "name": "act2_heading",
            "from": s1_end,
            "duration": s2_dur,
            "x": 540,
            "y": 248,
            "align": "center",
            "max_width": 900,
            "title": info["title"],
            "size": 56,
            "weight": 800,
            "anim": "fade",
            "color_hex": palette["text"],
        })
        if info["wants_chart"]:
            layers.append({
                "kind": "bar_chart",
                "name": "act2_bars",
                "from": s1_end,
                "duration": s2_dur,
                "x": 86,
                "y": 1350,
                "w": 908,
                "h": 620,
                "radius": 16,
                "bars": info["bars"],
            })
            layers.append({
                "kind": "glass_card",
                "name": "act2_summary_card",
                "from": s1_end,
                "duration": s2_dur,
                "x": 86,
                "y": 1456,
                "w": 908,
                "h": 174,
                "radius": 20,
                "size": 28,
                "title": info["beats"][0]["title"],
                "subtitle": info["beats"][0]["sub"],
                "anim": "slide_up",
                "color_hex": palette["text"],
            })
        else:
            kpi = info["kpi"]
            if kpi and kpi["kind"] == "ring":
                layers.append({
                    "kind": "ring_chart",
                    "name": "act2_kpi_ring",
                    "from": s1_end,
                    "duration": s2_dur,
                    "x": 540,
                    "y": 640,
                    "radius": 140,
                    "thickness": 24.0,
                    "value": round(kpi["value"], 1),
                    "title": kpi["label"],
                    "color_hex": palette["accent"],
                })
            elif kpi and kpi["kind"] == "counter":
                layers.append({
                    "kind": "counter",
                    "name": "act2_kpi_counter",
                    "from": s1_end,
                    "duration": s2_dur,
                    "x": 540,
                    "y": 560,
                    "align": "center",
                    "size": 86,
                    "from_val": 0.0,
                    "to_val": kpi["value"],
                    "prefix": kpi["prefix"],
                    "suffix": kpi["suffix"],
                    "decimals": kpi["decimals"],
                    "color_hex": palette["accent"],
                })
                layers.append({
                    "kind": "rich_text",
                    "name": "act2_kpi_label",
                    "from": s1_end,
                    "duration": s2_dur,
                    "x": 540,
                    "y": 674,
                    "align": "center",
                    "title": kpi["label"],
                    "size": 28,
                    "weight": 700,
                    "anim": "fade",
                    "color_hex": palette["muted"],
                })
            else:
                layers.append(make_accent_layer(style_pack, palette, s1_end, s2_dur, 540, 650, 140))

            for idx, beat in enumerate(info["beats"][:3]):
                delay = min(idx * max(3, int(fps * 0.14)), max(0, s2_dur - 6))
                layers.append({
                    "kind": "glass_card",
                    "name": f"act2_card_{idx + 1}",
                    "from": s1_end + delay,
                    "duration": max(1, s2_dur - delay),
                    "x": 86,
                    "y": 930 + idx * 204,
                    "w": 908,
                    "h": 164,
                    "radius": 22,
                    "size": 28,
                    "title": beat["title"],
                    "subtitle": beat["sub"],
                    "anim": "slide_up",
                    "color_hex": palette["text"],
                })

        layers.extend([
            {
                "kind": "circle_pulse",
                "name": "outro_pulse",
                "from": s2_end,
                "duration": s3_dur,
                "x": 540,
                "y": 920,
                "radius": 320,
                "alpha": 165,
            },
            {
                "kind": "badge",
                "name": "outro_badge",
                "from": s2_end,
                "duration": s3_dur,
                "x": 540,
                "y": 720,
                "align": "center",
                "title": style_pack["name"].replace("_", " ").upper(),
                "anim": "fade",
            },
            {
                "kind": "rich_text",
                "name": "outro_title",
                "from": s2_end,
                "duration": s3_dur,
                "x": 540,
                "y": 820,
                "align": "center",
                "max_width": 880,
                "title": info["outro_title"],
                "subtitle": info["outro_sub"],
                "size": 74,
                "weight": 800,
                "anim": "zoom_in",
                "color_hex": palette["text"],
            },
        ])
        cap_size = 30

    else:
        # 1:1 (1080x1080)
        layers.extend([
            {
                "kind": "badge",
                "name": "act1_badge",
                "from": 0,
                "duration": s1_dur,
                "x": 540,
                "y": 148,
                "align": "center",
                "title": info["badge_label"],
                "anim": "fade",
            },
            {
                "kind": "rich_text",
                "name": "act1_title",
                "from": min(4, s1_dur - 1),
                "duration": max(1, s1_dur - min(4, s1_dur - 1)),
                "x": 540,
                "y": 230,
                "align": "center",
                "max_width": 880,
                "title": info["title"],
                "subtitle": info["subtitle"],
                "size": 62,
                "weight": 800,
                "anim": "slide_up",
                "color_hex": palette["text"],
            },
            make_accent_layer(style_pack, palette, 0, s1_dur, 540, 700, 140),
        ])

        layers.append({
            "kind": "badge",
            "name": "act2_badge",
            "from": s1_end,
            "duration": s2_dur,
            "x": 86,
            "y": 64,
            "title": "KEY METRICS" if info["wants_chart"] else "CORE HIGHLIGHTS",
            "anim": "fade",
        })
        layers.append({
            "kind": "rich_text",
            "name": "act2_heading",
            "from": s1_end,
            "duration": s2_dur,
            "x": 86,
            "y": 124,
            "max_width": 900,
            "title": info["title"],
            "size": 46,
            "weight": 800,
            "anim": "fade",
            "color_hex": palette["text"],
        })
        if info["wants_chart"]:
            layers.append({
                "kind": "bar_chart",
                "name": "act2_bars",
                "from": s1_end,
                "duration": s2_dur,
                "x": 88,
                "y": 844,
                "w": 904,
                "h": 450,
                "radius": 14,
                "bars": info["bars"],
            })
        else:
            for idx, beat in enumerate(info["beats"][:3]):
                delay = min(idx * max(3, int(fps * 0.14)), max(0, s2_dur - 6))
                layers.append({
                    "kind": "glass_card",
                    "name": f"act2_card_{idx + 1}",
                    "from": s1_end + delay,
                    "duration": max(1, s2_dur - delay),
                    "x": 86,
                    "y": 240 + idx * 212,
                    "w": 576,
                    "h": 176,
                    "radius": 18,
                    "size": 26,
                    "title": beat["title"],
                    "subtitle": beat["sub"],
                    "anim": "slide_right",
                    "color_hex": palette["text"],
                })
            kpi = info["kpi"]
            if kpi and kpi["kind"] == "ring":
                layers.append({
                    "kind": "ring_chart",
                    "name": "act2_kpi_ring",
                    "from": s1_end,
                    "duration": s2_dur,
                    "x": 846,
                    "y": 530,
                    "radius": 110,
                    "thickness": 20.0,
                    "value": round(kpi["value"], 1),
                    "title": kpi["label"],
                    "color_hex": palette["accent"],
                })
            elif kpi and kpi["kind"] == "counter":
                layers.append({
                    "kind": "counter",
                    "name": "act2_kpi_counter",
                    "from": s1_end,
                    "duration": s2_dur,
                    "x": 846,
                    "y": 465,
                    "align": "center",
                    "size": 68,
                    "from_val": 0.0,
                    "to_val": kpi["value"],
                    "prefix": kpi["prefix"],
                    "suffix": kpi["suffix"],
                    "decimals": kpi["decimals"],
                    "color_hex": palette["accent"],
                })
                layers.append({
                    "kind": "rich_text",
                    "name": "act2_kpi_label",
                    "from": s1_end,
                    "duration": s2_dur,
                    "x": 846,
                    "y": 560,
                    "align": "center",
                    "title": kpi["label"],
                    "size": 22,
                    "weight": 700,
                    "anim": "fade",
                    "color_hex": palette["muted"],
                })
            else:
                layers.append(make_accent_layer(style_pack, palette, s1_end, s2_dur, 846, 535, 110))

        layers.extend([
            {
                "kind": "circle_pulse",
                "name": "outro_pulse",
                "from": s2_end,
                "duration": s3_dur,
                "x": 540,
                "y": 515,
                "radius": 280,
                "alpha": 165,
            },
            {
                "kind": "badge",
                "name": "outro_badge",
                "from": s2_end,
                "duration": s3_dur,
                "x": 540,
                "y": 356,
                "align": "center",
                "title": style_pack["name"].replace("_", " ").upper(),
                "anim": "fade",
            },
            {
                "kind": "rich_text",
                "name": "outro_title",
                "from": s2_end,
                "duration": s3_dur,
                "x": 540,
                "y": 444,
                "align": "center",
                "max_width": 880,
                "title": info["outro_title"],
                "subtitle": info["outro_sub"],
                "size": 64,
                "weight": 800,
                "anim": "zoom_in",
                "color_hex": palette["text"],
            },
        ])
        cap_size = 26

    # Smooth dip_to_color transitions between Act 1 -> Act 2 and Act 2 -> Act 3.
    layers.append({
        "kind": "dip_to_color",
        "name": "transition_1_2",
        "from": tr1_from,
        "duration": trans_dur,
        "color_hex": palette["dip_a"],
        "color_to_hex": palette["dip_b"],
        "alpha": 240,
    })
    layers.append({
        "kind": "dip_to_color",
        "name": "transition_2_3",
        "from": tr2_from,
        "duration": trans_dur,
        "color_hex": palette["dip_a"],
        "color_to_hex": palette["dip_b"],
        "alpha": 240,
    })

    # Captions aligned with the three acts.
    ms_per_frame = 1000.0 / fps
    t1_end = int(round(s1_end * ms_per_frame))
    t2_end = int(round(s2_end * ms_per_frame))
    t3_end = int(round(total_frames * ms_per_frame))
    captions = [
        {"start_ms": 0, "end_ms": max(500, t1_end), "text": info["captions"][0]},
        {"start_ms": t1_end, "end_ms": max(t1_end + 500, t2_end), "text": info["captions"][1]},
        {"start_ms": t2_end, "end_ms": max(t2_end + 500, t3_end), "text": info["captions"][2]},
    ]

    scene = {
        "style": style_pack["slug"],
        "style_dir": "styles",
        "meta": {
            "title": info["title"],
            "author": "blood-video-engine scene_writer",
            "license": "MIT",
            "lang": "en",
            "credits": [f"Style pack: {style_pack['slug']} ({style_pack['category']})"],
        },
        "width": width,
        "height": height,
        "fps_num": fps,
        "fps_den": 1,
        "bg_top_hex": palette["bg_top"],
        "bg_bottom_hex": palette["bg_bottom"],
        "accent_hex": palette["accent"],
        "secondary_hex": palette["secondary"],
        "text_hex": palette["text"],
        "audio_enabled": True,
        "audio_bed": True,
        "audio_bed_db": -24.0,
        "captions_burn_in": True,
        "caption_style": {
            "size": cap_size,
            "color_hex": palette["cap_text"],
            "accent_hex": palette["accent"],
            "bg_hex": palette["cap_bg"],
            "bg_alpha": palette["cap_alpha"],
            "position": "bottom",
            "show_progress": True,
            "word_highlight": False,
        },
        "captions": captions,
        "layers": layers,
    }
    return scene


def sanitize_remote_scene(scene, style_pack, aspect, fps):
    if not isinstance(scene, dict):
        raise ValueError("openai returned a non-object JSON payload")
    width, height = ASPECT_DIMENSIONS[aspect]
    palette = resolve_palette(style_pack)
    scene["width"] = width
    scene["height"] = height
    scene["fps_num"] = fps
    scene["fps_den"] = 1
    scene.setdefault("style", style_pack["slug"])
    scene.setdefault("style_dir", "styles")
    for key, fallback in (
        ("bg_top_hex", palette["bg_top"]),
        ("bg_bottom_hex", palette["bg_bottom"]),
        ("accent_hex", palette["accent"]),
        ("secondary_hex", palette["secondary"]),
        ("text_hex", palette["text"]),
    ):
        scene[key] = normalize_hex(scene.get(key), fallback)
    layers = scene.get("layers")
    if not isinstance(layers, list) or not layers:
        raise ValueError("openai scene JSON must contain a non-empty 'layers' array")
    cleaned_layers = []
    for layer in layers:
        if not isinstance(layer, dict):
            continue
        kind = str(layer.get("kind", "")).strip()
        if kind not in ALLOWED_LAYER_KINDS:
            raise ValueError(f"openai emitted unsupported layer kind: '{kind}'")
        if "anim" in layer and str(layer["anim"]) not in ALLOWED_ANIMS:
            layer["anim"] = "fade"
        if "bars" in layer and isinstance(layer["bars"], list):
            clean_bars = []
            for item in layer["bars"]:
                if isinstance(item, dict) and "label" in item and "value" in item:
                    clean_bars.append({
                        "label": str(item["label"])[:16],
                        "value": max(0, int(round(float(item["value"])))),
                    })
            layer["bars"] = clean_bars
        for col_key in ("color_hex", "color_to_hex", "bg_hex", "edge_hex", "border_hex"):
            if col_key in layer and layer[col_key]:
                layer[col_key] = normalize_hex(layer[col_key], palette["accent"])
        cleaned_layers.append(layer)
    if not cleaned_layers:
        raise ValueError("openai scene JSON contained no valid layers")
    scene["layers"] = cleaned_layers
    return scene


def generate_openai_scene(prompt, style_pack, aspect, duration_s, fps):
    api_key = os.environ.get("OPENAI_API_KEY", "").strip()
    if not api_key:
        raise RuntimeError(
            "provider 'openai' requires the OPENAI_API_KEY environment variable to be set "
            "(export OPENAI_API_KEY=... or use --provider local)."
        )
    width, height = ASPECT_DIMENSIONS[aspect]
    total_frames = max(30, int(round(duration_s * fps)))
    palette = resolve_palette(style_pack)
    endpoint = os.environ.get("OPENAI_BASE_URL", "https://api.openai.com/v1/chat/completions").strip()
    model = os.environ.get("OPENAI_MODEL", "gpt-4o-mini").strip()

    system_msg = (
        "You generate declarative JSON configs for blood-video-engine. "
        "Output ONLY a single JSON object matching these exact constraints:\n"
        f"- width: {width}, height: {height}, fps_num: {fps}, fps_den: 1, total frames: {total_frames}\n"
        f"- style: {style_pack['slug']}, style_dir: 'styles'\n"
        f"- hex palette: bg_top_hex={palette['bg_top']}, bg_bottom_hex={palette['bg_bottom']}, "
        f"accent_hex={palette['accent']}, secondary_hex={palette['secondary']}, text_hex={palette['text']}\n"
        "- layers: non-empty array of objects using only kind values in: "
        "aurora_bg, particles, wave_ribbon, badge, rich_text, glass_card, bar_chart, "
        "ring_chart, counter, shape, mesh_3d, circle_pulse, dip_to_color.\n"
        "- Include a title act, a data/KPI/highlights act, dip_to_color transitions, captions array "
        "({start_ms, end_ms, text}), and an outro act.\n"
        "- bar_chart bars must use integer u64 values. from/duration/x/y/w/h/size must be integers; duration >= 1.\n"
        "- Avoid image/svg/video/lottie layers requiring external files."
    )
    payload = {
        "model": model,
        "temperature": 0.3,
        "response_format": {"type": "json_object"},
        "messages": [
            {"role": "system", "content": system_msg},
            {"role": "user", "content": prompt},
        ],
    }
    req = urllib.request.Request(
        endpoint,
        data=json.dumps(payload).encode("utf-8"),
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": "application/json",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            body = resp.read().decode("utf-8")
    except urllib.error.HTTPError as exc:
        detail = exc.read().decode("utf-8", errors="replace").strip()
        raise RuntimeError(f"openai API HTTP {exc.code}: {detail[:400]}") from exc
    except urllib.error.URLError as exc:
        raise RuntimeError(f"openai API request failed: {exc.reason}") from exc

    try:
        outer = json.loads(body)
        content = outer["choices"][0]["message"]["content"]
        scene = json.loads(content)
    except (KeyError, IndexError, TypeError, json.JSONDecodeError) as exc:
        raise RuntimeError(f"failed to parse JSON scene from openai response: {exc}") from exc

    return sanitize_remote_scene(scene, style_pack, aspect, fps)


def validate_scene_with_engine(scene, validate_bin, run_cwd):
    bin_path = os.path.abspath(validate_bin) if os.sep in validate_bin else validate_bin
    if os.sep in validate_bin and not os.path.isfile(bin_path):
        raise RuntimeError(f"validator binary not found: {validate_bin}")
    if os.sep in validate_bin and not os.access(bin_path, os.X_OK):
        raise RuntimeError(f"validator binary is not executable: {validate_bin}")

    tmp_path = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w", suffix=".json", prefix="scene_writer_", encoding="utf-8", delete=False
        ) as tmp:
            json.dump(scene, tmp, indent=2, ensure_ascii=False)
            tmp.write("\n")
            tmp_path = tmp.name
        proc = subprocess.run(
            [bin_path, "--config", tmp_path, "--info"],
            cwd=run_cwd,
            capture_output=True,
            text=True,
            check=False,
            timeout=30,
        )
    except OSError as exc:
        raise RuntimeError(f"failed to execute validator '{validate_bin}': {exc}") from exc
    except subprocess.SubprocessError as exc:
        raise RuntimeError(f"validator '{validate_bin}' timed out or crashed: {exc}") from exc
    finally:
        if tmp_path and os.path.exists(tmp_path):
            try:
                os.unlink(tmp_path)
            except OSError:
                pass

    if proc.returncode != 0:
        err = (proc.stderr or proc.stdout).strip()
        raise RuntimeError(f"engine validation failed (exit {proc.returncode}): {err}")
    if not proc.stdout.strip():
        raise RuntimeError("engine validation succeeded with empty --info output")
    return proc.stdout.strip()


def parse_args(argv):
    parser = argparse.ArgumentParser(
        prog="scene_writer.py",
        description=(
            "Generate a validated blood-video-engine scene JSON from a natural-language prompt. "
            "Uses the deterministic local planner by default, or OpenAI when OPENAI_API_KEY is configured."
        ),
    )
    parser.add_argument(
        "--prompt",
        required=True,
        help="Natural-language description of the video scene.",
    )
    parser.add_argument(
        "--out",
        default="",
        help="Destination path for the generated JSON (writes to stdout if omitted).",
    )
    parser.add_argument(
        "--style",
        default="",
        help="Optional style slug override (matches styles/*/style.json or built-in engine styles).",
    )
    parser.add_argument(
        "--aspect",
        choices=("16:9", "9:16", "1:1"),
        default="16:9",
        help="Output aspect ratio (default: 16:9).",
    )
    parser.add_argument(
        "--duration-s",
        type=float,
        default=8.0,
        help="Target duration in seconds (default: 8.0).",
    )
    parser.add_argument(
        "--fps",
        type=int,
        default=30,
        help="Frames per second (default: 30).",
    )
    parser.add_argument(
        "--provider",
        choices=("auto", "local", "openai"),
        default="local",
        help="Scene generation backend: local (default), openai (requires OPENAI_API_KEY), or auto.",
    )
    parser.add_argument(
        "--validate-bin",
        default="./engine-bin",
        help="Path to engine-bin used to validate generated JSON via --info (default: ./engine-bin).",
    )
    return parser.parse_args(argv)


def main(argv=None):
    args = parse_args(argv)

    prompt = args.prompt.strip()
    if not prompt:
        print("error: --prompt must not be empty", file=sys.stderr)
        return 2
    if args.duration_s < 1.5 or args.duration_s > 600.0 or args.duration_s != args.duration_s:
        print("error: --duration-s must be between 1.5 and 600.0", file=sys.stderr)
        return 2
    if args.fps < 1 or args.fps > 120:
        print("error: --fps must be between 1 and 120", file=sys.stderr)
        return 2

    repo_root, styles_dir = find_repo_and_styles_dir()
    packs = load_style_packs(styles_dir)

    try:
        style_pack = match_style(prompt, packs, args.style, args.validate_bin, repo_root)
    except ValueError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2

    provider = args.provider
    if provider == "auto":
        provider = "openai" if os.environ.get("OPENAI_API_KEY", "").strip() else "local"

    try:
        if provider == "openai":
            scene = generate_openai_scene(prompt, style_pack, args.aspect, args.duration_s, args.fps)
        else:
            scene = build_local_scene(prompt, style_pack, args.aspect, args.duration_s, args.fps)
        validate_scene_with_engine(scene, args.validate_bin, repo_root)
    except (RuntimeError, ValueError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1

    rendered = json.dumps(scene, indent=2, ensure_ascii=False) + "\n"
    if args.out:
        out_dir = os.path.dirname(os.path.abspath(args.out))
        if out_dir:
            os.makedirs(out_dir, exist_ok=True)
        with open(args.out, "w", encoding="utf-8") as fh:
            fh.write(rendered)
    else:
        sys.stdout.write(rendered)
    return 0


if __name__ == "__main__":
    sys.exit(main())
