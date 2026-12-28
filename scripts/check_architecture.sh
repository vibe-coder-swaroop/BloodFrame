#!/usr/bin/env bash
# Architecture boundary checks for blood-video-engine:
#   1. Expected layout directories exist (`core/`, `styles_engine/`, `films/`, `codecs/`, `styles/`).
#   2. Zero C FFI keywords across `package.blood` and all `*.blood` files.
#   3. Zero `.blood` files inside `styles/` (pure data packs only).
#   4. Zero film-specific symbols (`draw_tilt_shift_city`, `"tilt_shift_city"`) inside `core/`.
set -euo pipefail

errors=0

fail() {
    echo "FAIL: $1" >&2
    errors=$((errors + 1))
}

# 1. Expected directories
for d in core styles_engine films codecs styles; do
    if [[ ! -d "$d" ]]; then
        fail "missing required directory: $d/"
    fi
done

if [[ -f codecs/h264/package.blood || -f codecs/sound/package.blood ]]; then
    fail "nested codecs/*/package.blood must not exist (keep single root package.blood)"
fi

if [[ ! -d codecs/sound || ! -f codecs/mp4_probe.blood ]]; then
    fail "missing codecs/sound/ or codecs/mp4_probe.blood"
fi

if [[ ! -f package.blood ]]; then
    fail "missing package.blood"
fi

# Collect all .blood files excluding build/cache dirs
mapfile -t blood_files < <(find . -name '*.blood' -not -path './.git/*' -not -path './.blood/*' | sort)
if [[ ${#blood_files[@]} -eq 0 ]]; then
    fail "no .blood files found"
fi

# 2. Zero C FFI keywords in package.blood and all *.blood files
ffi_pattern='extern service|allow_ffi|@export|@c_fn|std\.os\.Libc|kilat\.media\.Pipe'
ffi_hits="$(grep -rnE "$ffi_pattern" "${blood_files[@]}" || true)"
if [[ -n "$ffi_hits" ]]; then
    echo "$ffi_hits" >&2
    fail "forbidden C FFI keyword(s) found in Blood package sources"
fi

# 3. Zero .blood files inside styles/ (pure data packs only)
if [[ -d styles ]]; then
    style_blood="$(find styles -name '*.blood' | sort)"
    if [[ -n "$style_blood" ]]; then
        echo "$style_blood" >&2
        fail ".blood files are not allowed inside styles/ (keep styles/ pure data packs)"
    fi
fi

# 4. Zero film-specific symbols inside core/
if [[ -d core ]]; then
    film_pattern='draw_tilt_shift_city|"tilt_shift_city"'
    film_hits="$(grep -rnE "$film_pattern" core/ || true)"
    if [[ -n "$film_hits" ]]; then
        echo "$film_hits" >&2
        fail "film-specific symbol(s) found inside core/"
    fi
fi

if [[ $errors -gt 0 ]]; then
    echo "Architecture check failed with $errors error(s)." >&2
    exit 1
fi

echo "OK: architecture checks passed (${#blood_files[@]} .blood files, 0 FFI hits, styles/ pure data, core/ free of film symbols)"
