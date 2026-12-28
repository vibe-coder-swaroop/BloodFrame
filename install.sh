#!/bin/sh
# POSIX installer for BloodFrame (Linux x86_64 / aarch64).
# Verifies SHA-256 checksums before extracting or modifying --prefix / --bin-dir.
set -eu

VERSION="latest"
REPO="vibe-coder-swaroop/BloodFrame"
PREFIX="${BLOODFRAME_HOME:-${HOME}/.local/share/bloodframe}"
BIN_DIR="${BLOODFRAME_BIN:-${HOME}/.local/bin}"
FROM_DIR=""

usage() {
    cat <<'EOF'
Usage: install.sh [OPTIONS]

Install BloodFrame (engine-bin, optional tools/text_bridge, styles/, templates/)
and symlink `bloodframe` and `engine-bin` into --bin-dir.

Options:
  --version VER    Release tag to install (default: latest)
  --repo O/R       GitHub repository OWNER/REPO (default: vibe-coder-swaroop/BloodFrame)
  --prefix DIR     Installation directory (default: ${BLOODFRAME_HOME:-$HOME/.local/share/bloodframe})
  --bin-dir DIR    Directory for symlinks (default: ${BLOODFRAME_BIN:-$HOME/.local/bin})
  --from-dir DIR   Offline install from local DIR containing tarball + SHA256SUMS
  -h, --help       Show this help message and exit
EOF
}

die() {
    printf 'install.sh: error: %s\n' "$1" >&2
    exit 1
}

require_value() {
    if [ "$#" -lt 2 ] || [ -z "$2" ]; then
        die "option $1 requires a non-empty value"
    fi
}

strip_trailing_slash() {
    _p="$1"
    while [ "$_p" != "/" ] && [ "${_p%/}" != "$_p" ]; do
        _p="${_p%/}"
    done
    printf '%s\n' "$_p"
}

validate_version() {
    case "$1" in
        latest) return 0 ;;
        ""|-*|*..*|*/*) die "invalid --version: $1" ;;
    esac
    if ! printf '%s\n' "$1" | grep -Eq '^[A-Za-z0-9._-]+$'; then
        die "invalid --version: $1"
    fi
}

validate_repo() {
    case "$1" in
        *..*|/*|*/|*/*/*|"") die "invalid --repo (expected OWNER/REPO): $1" ;;
    esac
    if ! printf '%s\n' "$1" | grep -Eq '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'; then
        die "invalid --repo (expected OWNER/REPO): $1"
    fi
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --version)
            require_value "$@"
            VERSION="$2"
            shift 2
            ;;
        --version=*)
            VERSION="${1#--version=}"
            [ -n "$VERSION" ] || die "option --version requires a non-empty value"
            shift
            ;;
        --repo)
            require_value "$@"
            REPO="$2"
            shift 2
            ;;
        --repo=*)
            REPO="${1#--repo=}"
            [ -n "$REPO" ] || die "option --repo requires a non-empty value"
            shift
            ;;
        --prefix)
            require_value "$@"
            PREFIX="$2"
            shift 2
            ;;
        --prefix=*)
            PREFIX="${1#--prefix=}"
            [ -n "$PREFIX" ] || die "option --prefix requires a non-empty value"
            shift
            ;;
        --bin-dir)
            require_value "$@"
            BIN_DIR="$2"
            shift 2
            ;;
        --bin-dir=*)
            BIN_DIR="${1#--bin-dir=}"
            [ -n "$BIN_DIR" ] || die "option --bin-dir requires a non-empty value"
            shift
            ;;
        --from-dir)
            require_value "$@"
            FROM_DIR="$2"
            shift 2
            ;;
        --from-dir=*)
            FROM_DIR="${1#--from-dir=}"
            [ -n "$FROM_DIR" ] || die "option --from-dir requires a non-empty value"
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        --)
            shift
            break
            ;;
        *)
            die "unknown option: $1 (see --help)"
            ;;
    esac
done

[ "$#" -eq 0 ] || die "unexpected positional argument: $1 (see --help)"

validate_version "$VERSION"
validate_repo "$REPO"

PREFIX="$(strip_trailing_slash "$PREFIX")"
BIN_DIR="$(strip_trailing_slash "$BIN_DIR")"

case "$PREFIX" in
    /*) ;;
    "") ;;
    *) PREFIX="$(pwd)/${PREFIX#./}" ;;
esac
PREFIX="$(strip_trailing_slash "$PREFIX")"

case "$BIN_DIR" in
    /*) ;;
    "") ;;
    *) BIN_DIR="$(pwd)/${BIN_DIR#./}" ;;
esac
BIN_DIR="$(strip_trailing_slash "$BIN_DIR")"

if [ -z "$PREFIX" ] || [ "$PREFIX" = "/" ]; then
    die "refusing unsafe --prefix: ${PREFIX:-<empty>}"
fi
if [ -z "$BIN_DIR" ]; then
    die "refusing empty --bin-dir"
fi

# Detect supported OS and architecture.
RAW_OS="$(uname -s)"
case "$RAW_OS" in
    Linux) OS="linux" ;;
    *) die "unsupported OS '${RAW_OS}' (supported: Linux)" ;;
esac

RAW_ARCH="$(uname -m)"
case "$RAW_ARCH" in
    x86_64|amd64) ARCH="x86_64" ;;
    aarch64|arm64) ARCH="aarch64" ;;
    *) die "unsupported architecture '${RAW_ARCH}' (supported: x86_64, aarch64)" ;;
esac

command -v sha256sum >/dev/null 2>&1 || die "required tool 'sha256sum' not found"
command -v tar >/dev/null 2>&1 || die "required tool 'tar' not found"
command -v awk >/dev/null 2>&1 || die "required tool 'awk' not found"

TARBALL="bloodframe-${OS}-${ARCH}.tar.gz"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/bloodframe-install.XXXXXX")"
STAGE_DIR=""
BACKUP_DIR=""

cleanup() {
    if [ -n "$STAGE_DIR" ] && [ -e "$STAGE_DIR" ]; then
        rm -rf "$STAGE_DIR"
    fi
    if [ -n "$TMP_DIR" ] && [ -e "$TMP_DIR" ]; then
        rm -rf "$TMP_DIR"
    fi
}
trap cleanup EXIT HUP INT TERM

ARCHIVE_PATH="${TMP_DIR}/${TARBALL}"
SUMS_PATH="${TMP_DIR}/SHA256SUMS"

if [ -n "$FROM_DIR" ]; then
    FROM_DIR="$(strip_trailing_slash "$FROM_DIR")"
    [ -d "$FROM_DIR" ] || die "--from-dir does not exist or is not a directory: ${FROM_DIR}"
    [ -f "${FROM_DIR}/${TARBALL}" ] || die "missing tarball in --from-dir: ${FROM_DIR}/${TARBALL}"
    [ -f "${FROM_DIR}/SHA256SUMS" ] || die "missing SHA256SUMS in --from-dir: ${FROM_DIR}/SHA256SUMS"
    cp "${FROM_DIR}/${TARBALL}" "$ARCHIVE_PATH"
    cp "${FROM_DIR}/SHA256SUMS" "$SUMS_PATH"
    printf 'Using offline release directory: %s\n' "$FROM_DIR"
else
    if [ "$VERSION" = "latest" ]; then
        BASE_URL="https://github.com/${REPO}/releases/latest/download"
    else
        BASE_URL="https://github.com/${REPO}/releases/download/${VERSION}"
    fi
    printf 'Downloading %s (%s)...\n' "$TARBALL" "$VERSION"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --retry 3 -o "$ARCHIVE_PATH" "${BASE_URL}/${TARBALL}" \
            || die "failed to download ${BASE_URL}/${TARBALL}"
        curl -fsSL --retry 3 -o "$SUMS_PATH" "${BASE_URL}/SHA256SUMS" \
            || die "failed to download ${BASE_URL}/SHA256SUMS"
    elif command -v wget >/dev/null 2>&1; then
        wget -q -O "$ARCHIVE_PATH" "${BASE_URL}/${TARBALL}" \
            || die "failed to download ${BASE_URL}/${TARBALL}"
        wget -q -O "$SUMS_PATH" "${BASE_URL}/SHA256SUMS" \
            || die "failed to download ${BASE_URL}/SHA256SUMS"
    else
        die "neither 'curl' nor 'wget' is available to download release artifacts"
    fi
fi

# Verify SHA-256 strictly against SHA256SUMS before inspecting/extracting the archive.
EXPECTED_HASH="$(awk -v target="$TARBALL" '
    NF >= 2 {
        name = $2
        sub(/^\.\//, "", name)
        sub(/^\*/, "", name)
        if (name == target) {
            print tolower($1)
            found = 1
            exit 0
        }
    }
    END { if (!found) exit 1 }
' "$SUMS_PATH" || true)"

[ -n "$EXPECTED_HASH" ] || die "SHA256SUMS has no entry for ${TARBALL}"
if ! printf '%s\n' "$EXPECTED_HASH" | grep -Eq '^[0-9a-f]{64}$'; then
    die "malformed SHA-256 checksum for ${TARBALL} in SHA256SUMS"
fi

ACTUAL_HASH="$(sha256sum "$ARCHIVE_PATH" | awk '{print tolower($1)}')"
if [ "$ACTUAL_HASH" != "$EXPECTED_HASH" ]; then
    die "SHA-256 checksum mismatch for ${TARBALL} (expected ${EXPECTED_HASH}, got ${ACTUAL_HASH})"
fi
printf 'Verified SHA-256 for %s\n' "$TARBALL"

# Reject unsafe tar member names (absolute paths or parent directory traversal).
LIST_PATH="${TMP_DIR}/tar_members.txt"
tar -Ptzf "$ARCHIVE_PATH" > "$LIST_PATH" || die "failed to list archive ${TARBALL}"
if ! awk '
    {
        p = $0
        sub(/\r$/, "", p)
        if (p ~ /^\//) { exit 1 }
        n = split(p, parts, "/")
        for (i = 1; i <= n; i++) {
            if (parts[i] == "..") { exit 1 }
        }
    }
' "$LIST_PATH"; then
    die "refusing archive containing unsafe absolute or '..' path entries"
fi

# Also reject symlinks and hardlinks with absolute or parent-escaping targets.
VERBOSE_LIST="${TMP_DIR}/tar_verbose.txt"
tar -Ptvzf "$ARCHIVE_PATH" > "$VERBOSE_LIST" || die "failed to inspect archive ${TARBALL}"
if ! awk '
    function check_target(tgt,    n, i, parts) {
        sub(/\r$/, "", tgt)
        if (tgt == "" || tgt ~ /^\//) { exit 1 }
        n = split(tgt, parts, "/")
        for (i = 1; i <= n; i++) {
            if (parts[i] == "..") { exit 1 }
        }
    }
    substr($1, 1, 1) == "l" {
        idx = index($0, " -> ")
        if (idx == 0) { exit 1 }
        check_target(substr($0, idx + 4))
    }
    substr($1, 1, 1) == "h" {
        idx = index($0, " link to ")
        if (idx == 0) { exit 1 }
        check_target(substr($0, idx + 9))
    }
' "$VERBOSE_LIST"; then
    die "refusing archive containing unsafe symlink or hardlink targets"
fi

EXTRACT_DIR="${TMP_DIR}/extract"
mkdir -p "$EXTRACT_DIR"
tar -xzf "$ARCHIVE_PATH" -C "$EXTRACT_DIR" || die "failed to extract ${TARBALL}"

# Support either flat layout (./engine-bin) or single top-level directory (<pkg>/engine-bin).
SRC_ROOT="$EXTRACT_DIR"
if [ ! -f "${SRC_ROOT}/engine-bin" ]; then
    SINGLE_DIR=""
    DIR_COUNT=0
    for item in "$EXTRACT_DIR"/*; do
        if [ -d "$item" ]; then
            SINGLE_DIR="$item"
            DIR_COUNT=$((DIR_COUNT + 1))
        fi
    done
    if [ "$DIR_COUNT" -eq 1 ] && [ -f "${SINGLE_DIR}/engine-bin" ]; then
        SRC_ROOT="$SINGLE_DIR"
    fi
fi

[ -f "${SRC_ROOT}/engine-bin" ] || die "archive is missing required file 'engine-bin'"

# Stage installation beside PREFIX before replacing any existing installation.
PREFIX_PARENT="$(dirname "$PREFIX")"
mkdir -p "$PREFIX_PARENT"
STAGE_DIR="$(mktemp -d "${PREFIX_PARENT}/.bloodframe-stage.XXXXXX")"

cp "${SRC_ROOT}/engine-bin" "${STAGE_DIR}/engine-bin"
chmod 755 "${STAGE_DIR}/engine-bin"

if [ -f "${SRC_ROOT}/tools/text_bridge" ]; then
    mkdir -p "${STAGE_DIR}/tools"
    cp "${SRC_ROOT}/tools/text_bridge" "${STAGE_DIR}/tools/text_bridge"
    chmod 755 "${STAGE_DIR}/tools/text_bridge"
fi

if [ -d "${SRC_ROOT}/styles" ]; then
    cp -R "${SRC_ROOT}/styles" "${STAGE_DIR}/styles"
fi

if [ -d "${SRC_ROOT}/templates" ]; then
    cp -R "${SRC_ROOT}/templates" "${STAGE_DIR}/templates"
fi

if [ -e "$PREFIX" ] || [ -L "$PREFIX" ]; then
    BACKUP_DIR="${PREFIX_PARENT}/.bloodframe-old.$$"
    rm -rf "$BACKUP_DIR"
    mv "$PREFIX" "$BACKUP_DIR"
fi

if mv "$STAGE_DIR" "$PREFIX"; then
    STAGE_DIR=""
    if [ -n "$BACKUP_DIR" ] && [ -e "$BACKUP_DIR" ]; then
        rm -rf "$BACKUP_DIR"
        BACKUP_DIR=""
    fi
else
    if [ -n "$BACKUP_DIR" ] && [ -e "$BACKUP_DIR" ]; then
        mv "$BACKUP_DIR" "$PREFIX" || true
    fi
    die "failed to move staged installation into ${PREFIX}"
fi

mkdir -p "$BIN_DIR"
ln -sfn "${PREFIX}/engine-bin" "${BIN_DIR}/bloodframe"
ln -sfn "${PREFIX}/engine-bin" "${BIN_DIR}/engine-bin"

printf 'Installed BloodFrame (%s/%s) to %s\n' "$OS" "$ARCH" "$PREFIX"
printf 'Linked: %s/bloodframe -> %s/engine-bin\n' "$BIN_DIR" "$PREFIX"
printf 'Linked: %s/engine-bin -> %s/engine-bin\n' "$BIN_DIR" "$PREFIX"

case ":${PATH}:" in
    *":${BIN_DIR}:"*) ;;
    *) printf 'Note: add %s to PATH (e.g., export PATH="%s:$PATH")\n' "$BIN_DIR" "$BIN_DIR" ;;
esac

printf 'Uninstall: rm -rf "%s" && rm -f "%s/bloodframe" "%s/engine-bin"\n' \
    "$PREFIX" "$BIN_DIR" "$BIN_DIR"
