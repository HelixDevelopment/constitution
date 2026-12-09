#!/usr/bin/env bash
# install.sh — tiny forwarder: runs scripts/setup.sh in BOOTSTRAP mode with the same arguments.
#
# Why it exists: many tools are installed with `curl -fsSL .../install.sh | bash`. This file keeps that
# convention while scripts/setup.sh stays the single implementation (docs/guides/setup_script.md).
#
# ── Usage ─────────────────────────────────────────────────────────────────
#   bash scripts/install.sh [setup.sh flags]        # runs the setup.sh that sits next to this file
#   curl -fsSL <RAW_URL_OF_install.sh> | bash -s -- [setup.sh flags]
#       (no setup.sh next to it: the SAME base URL is used to download setup.sh into a private temp
#        directory; the download must be complete (last line marker) and parse (bash -n) before it runs)
#
# ── Environment ───────────────────────────────────────────────────────────
#   HELIX_SETUP_BASE_URL   directory URL that serves setup.sh
#                          (default: https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/main/scripts)
#                          `file://` URLs work (tests, mirrors).
#
# ── Exit codes ────────────────────────────────────────────────────────────
#   Those of setup.sh (0 ok · 1 failure · 2 usage · 3 blocked · 5 verification failed, a failing hook installer included), plus
#   64 when the entry sentinel is missing (truncated download of this file), 66 no downloader (curl or wget),
#   67 download failed or incomplete/invalid.
#
# Everything is inside functions and the last line calls the entry point with a sentinel argument, so a
# truncated download executes nothing. Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -euo pipefail

# m2: a TERM / INT that reaches this script is forwarded to the running setup.sh, and the private temp directory (the downloaded setup.sh)
# is removed on every way out, signal included. Only a plain pid greater than 1 is ever signalled (section 11.4.263).
HI_TMPD=""; HI_CHILD=""
hi_cleanup() { if [ -n "$HI_TMPD" ]; then rm -f -- "${HI_TMPD:?}/setup.sh"; rmdir -- "${HI_TMPD:?}" 2>/dev/null || true; HI_TMPD=""; fi; }
hi_on_signal() {
  local c="$HI_CHILD"
  trap '' INT TERM
  case "$c" in ''|*[!0-9]*|0|1) ;; *) kill -TERM "$c" 2>/dev/null || true; wait "$c" 2>/dev/null || true ;; esac
  hi_cleanup
  exit "$1"
}
# hi_run SCRIPT ARGS... — run setup.sh as a waited-for child (so a forwarded signal can reach it); sets HI_RC
HI_RC=0
hi_run() {
  local s="$1"; shift
  HI_RC=0
  HELIX_SETUP_INTERNAL_MODE=bootstrap bash "$s" "$@" </dev/null &
  HI_CHILD=$!
  wait "$HI_CHILD" || HI_RC=$?
  HI_CHILD=""
}

hi_forward_main() {
  [ "${1:-}" = "__HELIX_INSTALL_RUN__" ] || { printf 'install.sh: refusing to run without the entry sentinel (truncated script); nothing was done\n' >&2; return 64; }
  shift
  local src="${BASH_SOURCE[0]:-}" dir="" base tmpd rc=0 dl
  trap 'hi_on_signal 130' INT
  trap 'hi_on_signal 143' TERM
  # n2: a bare shell name is what stdin-fed shells may report; a file of that name in the cwd is not this script
  case "$src" in bash|sh|dash|-bash|-sh) src="" ;; esac
  if [ -n "$src" ] && [ -f "$src" ]; then
    dir="$(cd "$(dirname "$src")" && pwd)"
    if [ -f "$dir/setup.sh" ]; then
      hi_run "$dir/setup.sh" "$@"
      return "$HI_RC"
    fi
  fi
  base="${HELIX_SETUP_BASE_URL:-https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/main/scripts}"
  base="${base%/}"
  tmpd="$(mktemp -d "${TMPDIR:-/tmp}/helix-setup.XXXXXX")" || { printf 'install.sh: cannot create a temporary directory\n' >&2; return 67; }
  HI_TMPD="$tmpd"
  dl="$tmpd/setup.sh"
  if command -v curl >/dev/null 2>&1; then curl -fsSL --retry 2 --connect-timeout 15 -o "$dl" "$base/setup.sh" </dev/null || rc=$?
  elif command -v wget >/dev/null 2>&1; then wget -q -O "$dl" "$base/setup.sh" </dev/null || rc=$?
  else printf 'install.sh: neither curl nor wget is available\n' >&2; rm -f -- "${dl:?}"; rmdir -- "${tmpd:?}" 2>/dev/null || true; return 66; fi
  if [ "$rc" -ne 0 ] || [ ! -s "$dl" ] \
     || [ "$(tail -n 1 "$dl" 2>/dev/null | cut -c1-24)" != "# __HELIX_SETUP_SH_END__" ] \
     || ! bash -n "$dl" 2>/dev/null; then
    printf 'install.sh: download of %s/setup.sh failed or is incomplete; nothing was run\n' "$base" >&2
    hi_cleanup
    return 67
  fi
  hi_run "$dl" "$@"
  hi_cleanup
  return "$HI_RC"
}

# One compound command: a cut anywhere inside it is a syntax error, so nothing partial ever runs.
if [ "${HELIX_INSTALL_NO_RUN:-0}" != 1 ]; then
  hi_forward_rc=0
  hi_forward_main __HELIX_INSTALL_RUN__ "$@" || hi_forward_rc=$?
  # drain the unread rest only when this script came in on a PIPE, never on a terminal (`bash -c "$(curl ...)"`), bounded
  if ! [ -f "${BASH_SOURCE[0]:-}" ] && [ -p /dev/stdin ] && command -v timeout >/dev/null 2>&1; then timeout 2 cat >/dev/null 2>&1 || true; fi
  exit "$hi_forward_rc"
fi
