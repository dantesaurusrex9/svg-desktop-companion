#!/usr/bin/env bash
set -euo pipefail

# ── DesktopCompanion installer ──────────────────────────────────────────────
# Downloads the repo, builds the app with `make app`, and installs it into
# /Applications. Requires: macOS 13+, git, swift (Xcode Command Line Tools).
# ────────────────────────────────────────────────────────────────────────────

PREFIX="[DesktopCompanion]"
REPO_URL="https://github.com/dantesaurusrex9/svg-desktop-companion.git"
APP_NAME="DesktopCompanion"
APP_BUNDLE="${APP_NAME}.app"
BUILD_OUTPUT=".build/app/${APP_BUNDLE}"
INSTALL_DIR="/Applications"
INSTALL_PATH="${INSTALL_DIR}/${APP_BUNDLE}"

# ── Helpers ──────────────────────────────────────────────────────────────────

info()  { echo "${PREFIX} $*"; }
error() { echo "${PREFIX} ERROR: $*" >&2; }
die()   { error "$*"; exit 1; }

# ── Prerequisite checks ──────────────────────────────────────────────────────

info "Checking prerequisites…"

# macOS only
if [[ "$(uname)" != "Darwin" ]]; then
  die "DesktopCompanion requires macOS. Detected: $(uname)"
fi

# git
if ! command -v git >/dev/null 2>&1; then
  die "git is required but was not found. Install Xcode Command Line Tools: xcode-select --install"
fi

# swift
if ! command -v swift >/dev/null 2>&1; then
  die "swift is required but was not found. Run: xcode-select --install"
fi

info "Prerequisites satisfied."

# ── Temp directory with cleanup trap ─────────────────────────────────────────

WORK_DIR="$(mktemp -d)"
cleanup() { rm -rf "${WORK_DIR}"; }
trap cleanup EXIT

# ── Clone ─────────────────────────────────────────────────────────────────────

info "Cloning repository (depth 1)…"
git clone --depth 1 "${REPO_URL}" "${WORK_DIR}/repo"

# ── Build ─────────────────────────────────────────────────────────────────────

info "Building app (this may take a minute)…"
make -C "${WORK_DIR}/repo" app

# ── Install ──────────────────────────────────────────────────────────────────

if [[ -d "${INSTALL_PATH}" ]]; then
  info "Removing existing ${INSTALL_PATH}…"
  rm -rf "${INSTALL_PATH}"
fi

info "Installing ${APP_BUNDLE} into ${INSTALL_DIR}…"
cp -R "${WORK_DIR}/repo/${BUILD_OUTPUT}" "${INSTALL_PATH}"

# ── Done ─────────────────────────────────────────────────────────────────────

info "Done! ${APP_BUNDLE} is installed."
info ""
info "  Launch:  open '${INSTALL_PATH}'"
info ""
info "  NOTE: macOS will prompt for Accessibility permission on first launch."
info "        Grant it in System Settings → Privacy & Security → Accessibility."
