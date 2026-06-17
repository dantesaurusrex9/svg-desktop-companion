#!/usr/bin/env bash
set -euo pipefail

# ── DesktopCompanion — companion installer ───────────────────────────────────
# Usage: install-companion.sh [-f|--force] <companion-id>
#
# Downloads a companion by ID from the web/public/companions catalog and
# installs it into:
#   ~/Library/Application Support/DesktopCompanion/Companions/<id>/
#
# Options:
#   -f, --force   Overwrite an existing companion directory.
# ────────────────────────────────────────────────────────────────────────────

PREFIX="[install-companion]"
RAW_BASE="https://raw.githubusercontent.com/dantesaurusrex9/svg-desktop-companion/main/web/public/companions"
SUPPORT_DIR="${HOME}/Library/Application Support/DesktopCompanion/Companions"

# ── Helpers ──────────────────────────────────────────────────────────────────

info()  { echo "${PREFIX} $*"; }
error() { echo "${PREFIX} ERROR: $*" >&2; }
die()   { error "$*"; exit 1; }

# ── Argument parsing ─────────────────────────────────────────────────────────

FORCE=false
COMPANION_ID=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    -f|--force)
      FORCE=true
      shift
      ;;
    -*)
      die "Unknown option: $1"
      ;;
    *)
      if [[ -n "${COMPANION_ID}" ]]; then
        die "Unexpected argument: $1 (companion id already set to '${COMPANION_ID}')"
      fi
      COMPANION_ID="$1"
      shift
      ;;
  esac
done

if [[ -z "${COMPANION_ID}" ]]; then
  error "Usage: install-companion.sh [-f|--force] <companion-id>"
  exit 64
fi

# ── Validate ID format ───────────────────────────────────────────────────────

if ! printf '%s' "${COMPANION_ID}" | grep -Eq '^[a-z0-9][a-z0-9-]*[a-z0-9]$|^[a-z0-9]$'; then
  die "Companion ID must contain only lowercase letters, numbers, and hyphens: '${COMPANION_ID}'"
fi

# ── Prerequisite: curl ────────────────────────────────────────────────────────

if ! command -v curl >/dev/null 2>&1; then
  die "curl is required but was not found."
fi

# ── Temp directory with cleanup trap ─────────────────────────────────────────

WORK_DIR="$(mktemp -d)"
cleanup() { rm -rf "${WORK_DIR}"; }
trap cleanup EXIT

# ── Fetch catalog and verify the id exists ───────────────────────────────────

CATALOG_URL="${RAW_BASE}/catalog.json"
CATALOG_FILE="${WORK_DIR}/catalog.json"

info "Fetching catalog…"
if ! curl -fsSL --retry 2 "${CATALOG_URL}" -o "${CATALOG_FILE}"; then
  die "Could not download catalog from ${CATALOG_URL}"
fi

# Use jq when available; fall back to grep for the minimal sanity check.
if command -v jq >/dev/null 2>&1; then
  FOUND="$(jq -r --arg id "${COMPANION_ID}" \
    '.companions // [] | map(select(.id == $id)) | length' \
    "${CATALOG_FILE}")"
  if [[ "${FOUND}" -eq 0 ]]; then
    die "Companion '${COMPANION_ID}' not found in catalog."
  fi
else
  if ! grep -q "\"id\": \"${COMPANION_ID}\"" "${CATALOG_FILE}"; then
    die "Companion '${COMPANION_ID}' not found in catalog."
  fi
fi

info "Companion '${COMPANION_ID}' found in catalog."

# ── Download companion files ──────────────────────────────────────────────────

COMPANION_JSON_URL="${RAW_BASE}/${COMPANION_ID}/companion.json"
COMPANION_SVG_URL="${RAW_BASE}/${COMPANION_ID}/companion.svg"
DL_DIR="${WORK_DIR}/${COMPANION_ID}"
mkdir -p "${DL_DIR}"

info "Downloading companion.json…"
if ! curl -fsSL --retry 2 "${COMPANION_JSON_URL}" -o "${DL_DIR}/companion.json"; then
  die "Could not download companion.json for '${COMPANION_ID}'"
fi

info "Downloading companion.svg…"
if ! curl -fsSL --retry 2 "${COMPANION_SVG_URL}" -o "${DL_DIR}/companion.svg"; then
  die "Could not download companion.svg for '${COMPANION_ID}'"
fi

# ── Sanity checks ─────────────────────────────────────────────────────────────

if ! grep -q '"id"' "${DL_DIR}/companion.json" || \
   ! grep -q "\"${COMPANION_ID}\"" "${DL_DIR}/companion.json"; then
  die "companion.json does not reference id '${COMPANION_ID}' — download may be corrupted."
fi

if ! grep -q 'viewBox="0 0 220 220"' "${DL_DIR}/companion.svg"; then
  die "companion.svg does not contain expected viewBox=\"0 0 220 220\" — file may be invalid."
fi

info "Files verified."

# ── Install ──────────────────────────────────────────────────────────────────

DEST="${SUPPORT_DIR}/${COMPANION_ID}"

if [[ -d "${DEST}" ]]; then
  if [[ "${FORCE}" == true ]]; then
    info "Overwriting existing companion at ${DEST}…"
    rm -rf "${DEST}"
  else
    die "Companion '${COMPANION_ID}' is already installed at ${DEST}. Use -f/--force to overwrite."
  fi
fi

mkdir -p "${DEST}"
cp "${DL_DIR}/companion.json" "${DEST}/companion.json"
cp "${DL_DIR}/companion.svg"  "${DEST}/companion.svg"

# ── Done ─────────────────────────────────────────────────────────────────────

info "Companion '${COMPANION_ID}' installed to ${DEST}"
info "Spawn it from the DesktopCompanion library window."
