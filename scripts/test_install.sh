#!/usr/bin/env bash
# End-to-end test suite for install.sh (Phase 9c.3 Linux installer).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

INSTALLER="./install.sh"
if [[ ! -x "$INSTALLER" ]]; then
    echo "FAIL: missing executable $INSTALLER" >&2
    exit 1
fi

case "$(uname -s):$(uname -m)" in
    Linux:x86_64|Linux:amd64) ARCH="x86_64" ;;
    Linux:aarch64|Linux:arm64) ARCH="aarch64" ;;
    *) echo "SKIP: unsupported platform $(uname -s):$(uname -m)" >&2; exit 0 ;;
esac
TARBALL="bloodframe-linux-${ARCH}.tar.gz"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/test_install.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

make_fixture_bundle() {
    local dest="$1"
    local version_tag="$2"
    local nested="${3:-0}"
    local stage="$TMP_DIR/stage_${version_tag}_${nested}"
    local root="$stage"
    if [[ "$nested" == "1" ]]; then
        root="$stage/bloodframe-linux-${ARCH}"
    fi
    rm -rf "$dest" "$stage"
    mkdir -p "$dest" "$root/tools" "$root/styles/demo_style" "$root/templates"

    cat > "$root/engine-bin" <<EOF
#!/bin/sh
echo "bloodframe-fixture ${version_tag}"
EOF
    chmod 755 "$root/engine-bin"

    cat > "$root/tools/text_bridge" <<EOF
#!/bin/sh
echo "text-bridge-fixture ${version_tag}"
EOF
    chmod 755 "$root/tools/text_bridge"

    printf '{"slug":"demo_style"}\n' > "$root/styles/demo_style/style.json"
    printf '{"layers":[]}\n' > "$root/templates/sample.json"

    if [[ "$nested" == "1" ]]; then
        tar -czf "$dest/$TARBALL" -C "$stage" "bloodframe-linux-${ARCH}"
    else
        tar -czf "$dest/$TARBALL" -C "$stage" engine-bin tools styles templates
    fi
    (cd "$dest" && sha256sum "$TARBALL" > SHA256SUMS)
}

echo "1) Checking POSIX syntax (sh -n) and --help..."
sh -n "$INSTALLER"
if command -v dash >/dev/null 2>&1; then
    dash -n "$INSTALLER"
fi
HELP_OUT="$(sh "$INSTALLER" --help)"
grep -q -- "--version" <<<"$HELP_OUT"
grep -q -- "--repo" <<<"$HELP_OUT"
grep -q -- "--prefix" <<<"$HELP_OUT"
grep -q -- "--bin-dir" <<<"$HELP_OUT"
grep -q -- "--from-dir" <<<"$HELP_OUT"

echo "2) Testing offline flat-archive install from local --from-dir..."
BUNDLE_V1="$TMP_DIR/bundle_v1"
PREFIX="$TMP_DIR/prefix"
BIN_DIR="$TMP_DIR/bin"
make_fixture_bundle "$BUNDLE_V1" "v1" 0

INSTALL_OUT="$(sh "$INSTALLER" --from-dir "$BUNDLE_V1" --prefix "$PREFIX" --bin-dir "$BIN_DIR")"
grep -q "Verified SHA-256" <<<"$INSTALL_OUT"
grep -q "Uninstall:" <<<"$INSTALL_OUT"

[[ -L "$BIN_DIR/bloodframe" ]]
[[ -L "$BIN_DIR/engine-bin" ]]
[[ "$(readlink "$BIN_DIR/bloodframe")" == "$PREFIX/engine-bin" ]]
[[ "$(readlink "$BIN_DIR/engine-bin")" == "$PREFIX/engine-bin" ]]
[[ "$("$BIN_DIR/bloodframe")" == "bloodframe-fixture v1" ]]
[[ "$("$BIN_DIR/engine-bin")" == "bloodframe-fixture v1" ]]
[[ "$("$PREFIX/tools/text_bridge")" == "text-bridge-fixture v1" ]]
[[ -f "$PREFIX/styles/demo_style/style.json" ]]
[[ -f "$PREFIX/templates/sample.json" ]]

echo "3) Testing tampered tarball SHA-256 rejection without overwriting existing install..."
BUNDLE_BAD="$TMP_DIR/bundle_bad"
make_fixture_bundle "$BUNDLE_BAD" "v2-tampered" 0
# Corrupt the archive after SHA256SUMS was generated.
printf '\000corrupt' >> "$BUNDLE_BAD/$TARBALL"

set +e
BAD_OUT="$(sh "$INSTALLER" --from-dir "$BUNDLE_BAD" --prefix "$PREFIX" --bin-dir "$BIN_DIR" 2>&1)"
BAD_RC=$?
set -e
if [[ "$BAD_RC" -eq 0 ]]; then
    echo "FAIL: tampered tarball should have failed checksum check" >&2
    exit 1
fi
grep -qi "checksum mismatch" <<<"$BAD_OUT"
[[ "$("$BIN_DIR/bloodframe")" == "bloodframe-fixture v1" ]]

echo "4) Testing missing SHA256SUMS and missing entry rejections..."
BUNDLE_NO_SUMS="$TMP_DIR/bundle_no_sums"
make_fixture_bundle "$BUNDLE_NO_SUMS" "v3" 0
rm -f "$BUNDLE_NO_SUMS/SHA256SUMS"
if sh "$INSTALLER" --from-dir "$BUNDLE_NO_SUMS" --prefix "$TMP_DIR/p_nosums" --bin-dir "$TMP_DIR/b_nosums" >/dev/null 2>&1; then
    echo "FAIL: missing SHA256SUMS should have failed" >&2
    exit 1
fi
[[ ! -e "$TMP_DIR/p_nosums" ]]

BUNDLE_WRONG_ENTRY="$TMP_DIR/bundle_wrong_entry"
make_fixture_bundle "$BUNDLE_WRONG_ENTRY" "v3" 0
printf '%064d  other-file.tar.gz\n' 0 > "$BUNDLE_WRONG_ENTRY/SHA256SUMS"
if sh "$INSTALLER" --from-dir "$BUNDLE_WRONG_ENTRY" --prefix "$TMP_DIR/p_wentry" --bin-dir "$TMP_DIR/b_wentry" >/dev/null 2>&1; then
    echo "FAIL: SHA256SUMS missing target entry should have failed" >&2
    exit 1
fi
[[ ! -e "$TMP_DIR/p_wentry" ]]

echo "5) Testing nested top-level directory archive upgrade..."
BUNDLE_NESTED="$TMP_DIR/bundle_nested"
make_fixture_bundle "$BUNDLE_NESTED" "v2-nested" 1
sh "$INSTALLER" --from-dir "$BUNDLE_NESTED" --prefix "$PREFIX" --bin-dir "$BIN_DIR" >/dev/null
[[ "$("$BIN_DIR/bloodframe")" == "bloodframe-fixture v2-nested" ]]
[[ "$("$PREFIX/tools/text_bridge")" == "text-bridge-fixture v2-nested" ]]

echo "6) Testing unsafe tar path-traversal rejection..."
BUNDLE_TRAV="$TMP_DIR/bundle_trav"
mkdir -p "$BUNDLE_TRAV" "$TMP_DIR/trav_src"
printf 'evil\n' > "$TMP_DIR/trav_src/evil.txt"
python3 - "$BUNDLE_TRAV/$TARBALL" "$TMP_DIR/trav_src/evil.txt" <<'PY'
import sys, tarfile
out_path, src_path = sys.argv[1], sys.argv[2]
with tarfile.open(out_path, "w:gz") as tf:
    tf.add(src_path, arcname="../evil.txt")
PY
(cd "$BUNDLE_TRAV" && sha256sum "$TARBALL" > SHA256SUMS)
if sh "$INSTALLER" --from-dir "$BUNDLE_TRAV" --prefix "$TMP_DIR/p_trav" --bin-dir "$TMP_DIR/b_trav" >/dev/null 2>&1; then
    echo "FAIL: path traversal archive should have been rejected" >&2
    exit 1
fi
[[ ! -e "$TMP_DIR/p_trav" ]]

echo "7) Testing invalid --version, invalid --repo, missing --from-dir, and missing flag value..."
for bad_args in \
    "--version ../../evil" \
    "--version bad;cmd" \
    "--version -flag" \
    "--repo not-a-repo" \
    "--repo a/b/c" \
    "--from-dir $TMP_DIR/does_not_exist" \
    "--prefix" \
    "--unknown-flag"; do
    # shellcheck disable=SC2086
    if sh "$INSTALLER" $bad_args >/dev/null 2>&1; then
        echo "FAIL: expected failure for args: $bad_args" >&2
        exit 1
    fi
done

echo "PASS: test_install.sh completed successfully (all 7 checks passed)"
