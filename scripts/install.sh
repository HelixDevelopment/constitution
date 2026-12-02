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
set -euo pipefail

hi_forward_main() {
  [ "${1:-}" = "__HELIX_INSTALL_RUN__" ] || { printf 'install.sh: refusing to run without the entry sentinel (truncated script); nothing was done\n' >&2; return 64; }
  shift
  local src="${BASH_SOURCE[0]:-}" dir="" base tmpd rc=0 dl
  if [ -n "$src" ] && [ -f "$src" ]; then
    dir="$(cd "$(dirname "$src")" && pwd)"
    if [ -f "$dir/setup.sh" ]; then
      HELIX_SETUP_INTERNAL_MODE=bootstrap bash "$dir/setup.sh" "$@" </dev/null || rc=$?
      return "$rc"
    fi
  fi
  base="${HELIX_SETUP_BASE_URL:-https://raw.githubusercontent.com/HelixDevelopment/HelixConstitution/main/scripts}"
  base="${base%/}"
  tmpd="$(mktemp -d "${TMPDIR:-/tmp}/helix-setup.XXXXXX")" || { printf 'install.sh: cannot create a temporary directory\n' >&2; return 67; }
  dl="$tmpd/setup.sh"
  if command -v curl >/dev/null 2>&1; then curl -fsSL --retry 2 --connect-timeout 15 -o "$dl" "$base/setup.sh" </dev/null || rc=$?
  elif command -v wget >/dev/null 2>&1; then wget -q -O "$dl" "$base/setup.sh" </dev/null || rc=$?
  else printf 'install.sh: neither curl nor wget is available\n' >&2; rm -f -- "${dl:?}"; rmdir -- "${tmpd:?}" 2>/dev/null || true; return 66; fi
  if [ "$rc" -ne 0 ] || [ ! -s "$dl" ] \
     || [ "$(tail -n 1 "$dl" 2>/dev/null | cut -c1-24)" != "# __HELIX_SETUP_SH_END__" ] \
     || ! bash -n "$dl" 2>/dev/null; then
    printf 'install.sh: download of %s/setup.sh failed or is incomplete; nothing was run\n' "$base" >&2
    rm -f -- "${dl:?}"; rmdir -- "${tmpd:?}" 2>/dev/null || true
    return 67
  fi
  rc=0
  HELIX_SETUP_INTERNAL_MODE=bootstrap bash "$dl" "$@" </dev/null || rc=$?
  rm -f -- "${dl:?}"; rmdir -- "${tmpd:?}" 2>/dev/null || true
  return "$rc"
}

# One compound command: a cut anywhere inside it is a syntax error, so nothing partial ever runs.
if [ "${HELIX_INSTALL_NO_RUN:-0}" != 1 ]; then
  hi_forward_rc=0
  hi_forward_main __HELIX_INSTALL_RUN__ "$@" || hi_forward_rc=$?
  # drain the unread rest only when this script came in on a PIPE, never on a terminal (`bash -c "$(curl ...)"`), bounded
  if ! [ -f "${BASH_SOURCE[0]:-}" ] && [ -p /dev/stdin ] && command -v timeout >/dev/null 2>&1; then timeout 2 cat >/dev/null 2>&1 || true; fi
  exit "$hi_forward_rc"
fi
