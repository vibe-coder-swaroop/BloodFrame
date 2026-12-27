#!/usr/bin/env bash
# Regression verifier for ALL style packs in styles/*/demo.json (FNV-1a deterministic frame hashes).
# Usage:
#   bash scripts/verify_styles.sh                # verify all packs against styles/hashes.json
#   bash scripts/verify_styles.sh --update       # regenerate styles/hashes.json
#   bash scripts/verify_styles.sh --stills       # also render PNG stills into out/styles/
#   bash scripts/verify_styles.sh --only a,b,c   # run a subset of packs
set -euo pipefail

MODE="verify"
DO_STILLS=0
ONLY=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --update) MODE="update"; shift ;;
        --stills) DO_STILLS=1; shift ;;
        --only) ONLY="$2"; shift 2 ;;
        *) echo "usage: $0 [--update] [--stills] [--only a,b,c]" >&2; exit 1 ;;
    esac
done

if [[ ! -x ./engine-bin ]]; then
    blood build -o engine-bin >&2
fi

if [[ -f tools/text_bridge.c ]] && command -v pkg-config >/dev/null 2>&1 && pkg-config --exists pangocairo fontconfig; then
    if [[ ! -x tools/text_bridge || tools/text_bridge.c -nt tools/text_bridge ]]; then
        cc -O2 tools/text_bridge.c -o tools/text_bridge $(pkg-config --cflags --libs pangocairo fontconfig) -lm >&2
    fi
fi

mkdir -p out/styles
TMP_DIR="$(mktemp -d out/styles/.tmp.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

python3 - "$MODE" "$DO_STILLS" "$TMP_DIR" "$ONLY" <<'PY'
import glob, json, os, subprocess, sys

mode = sys.argv[1]
do_stills = sys.argv[2] == "1"
tmp_dir = sys.argv[3]
only_raw = sys.argv[4].strip()
baseline_path = "styles/hashes.json"

all_packs = sorted(
    os.path.basename(os.path.dirname(p))
    for p in glob.glob("styles/*/demo.json")
)
if only_raw:
    wanted = set(s.strip() for s in only_raw.split(",") if s.strip())
    packs = [p for p in all_packs if p in wanted]
else:
    packs = all_packs

results = {}
if mode == "update" and only_raw and os.path.isfile(baseline_path):
    results = json.load(open(baseline_path))

has_bridge = os.path.isfile("tools/text_bridge") and os.access("tools/text_bridge", os.X_OK)
for idx, slug in enumerate(packs, 1):
    demo = f"styles/{slug}/demo.json"
    tc = os.path.join(tmp_dir, f"tc_{slug}")
    mf = os.path.join(tmp_dir, f"mf_{slug}.txt")
    hf = os.path.join(tmp_dir, f"h_{slug}.json")
    os.makedirs(tc, exist_ok=True)
    text_args = []
    if has_bridge:
        subprocess.run(["./engine-bin", "--config", demo, "--text-manifest", mf, "--text-cache", tc], check=True)
        subprocess.run(["./tools/text_bridge", mf, tc, "fonts"], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        text_args = ["--text-cache", tc]
    subprocess.run(["./engine-bin", "--config", demo, "--scale", "0.25", *text_args, "--hashes", hf], check=True)
    data = json.load(open(hf))
    results[slug] = data.get("hashes", data)

    if do_stills:
        still_path = f"out/styles/{slug}.png"
        subprocess.run([
            "bash", "render.sh", still_path, demo,
            "--still", "120", "--scale", "0.5", "--muted",
        ], check=True, env={**os.environ, "BLOOD_VIDEO_SKIP_BUILD": "1"}, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if idx % 20 == 0 or idx == len(packs):
        print(f"processed {idx}/{len(packs)} style packs...", flush=True)

if mode == "update":
    with open(baseline_path, "w", encoding="utf-8") as f:
        json.dump(results, f, indent=2, sort_keys=True)
        f.write("\n")
    print(f"updated {baseline_path} ({len(results)} style packs)")
    sys.exit(0)

if not os.path.isfile(baseline_path):
    print(f"error: {baseline_path} missing (run with --update first)", file=sys.stderr)
    sys.exit(1)

expected = json.load(open(baseline_path))
mismatches = [slug for slug in packs if expected.get(slug) != results.get(slug)]
if mismatches:
    print(f"FAIL: style hash mismatch for: {', '.join(mismatches)}", file=sys.stderr)
    sys.exit(1)

print(f"OK: verified {len(packs)}/{len(packs)} style pack hash baselines in {baseline_path}")
PY
