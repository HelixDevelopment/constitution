#!/usr/bin/env bash
# tests/wizard_ui/lib.sh
#
# ── Purpose ──────────────────────────────────────────────────────────────────
#   Shared harness for the tests/wizard_ui suite (CON-651). It is deliberately
#   tiny and self-contained: these tests exercise the OUTPUT of a library and of
#   the install wizard, so they must not depend on the installer sandbox (which
#   clones repositories) except in the one integration test that explicitly wants
#   a real project.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   . tests/wizard_ui/lib.sh
#   wu_root                 # sets ROOT to the repository root
#   wu_run [args...]        # runs a snippet of bash with the library sourced,
#                           # capturing stdout/stderr/rc into WU_OUT/WU_ERR/WU_RC
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   ok/nok/eq/finish as used by every other suite in this repository.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Creates a mktemp -d work directory, removed by the EXIT trap. Nothing outside
#   it is written; $HOME is never touched.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   finish → 0 all passed · 1 at least one failed.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.4 four-layer coverage, §1.1 paired mutations (test_mutations.sh),
#   §11.4.50 determinism (each suite repeats its assertions three times),
#   §11.4.69 (a missing platform facility is a SKIP with a reason, never a pass).
#   Docs: docs/scripts/wizard_ui.md
# Classification: universal (§11.4.17).

set -uo pipefail

T_PASS=0
T_FAIL=0
T_SKIP=0
T_FAILED_NAMES=()

ok()   { T_PASS=$((T_PASS + 1)); printf '  ok   %s\n' "$*"; }
nok()  { T_FAIL=$((T_FAIL + 1)); T_FAILED_NAMES+=("$1"); printf '  FAIL %s\n' "$*"; }
skip() { T_SKIP=$((T_SKIP + 1)); printf '  skip %s\n' "$*"; }
eq() { # eq DESCRIPTION EXPECTED ACTUAL
  if [ "$2" = "$3" ]; then ok "$1"; else nok "$1 (expected [$2], got [$3])"; fi
}
contains() { # contains DESCRIPTION NEEDLE HAYSTACK
  case "$3" in *"$2"*) ok "$1" ;; *) nok "$1 (missing [$2])" ;; esac
}
lacks() { # lacks DESCRIPTION NEEDLE HAYSTACK
  case "$3" in *"$2"*) nok "$1 (found [$2])" ;; *) ok "$1" ;; esac
}
# finish — print the tally; non-zero iff any assertion failed. T_MIN_ASSERTIONS (opt-in per suite,
# default 0 = off) is an assertion floor: a suite that runs FEWER assertions than it declares has lost
# coverage and must FAIL, never print a green tally. A non-numeric value is a config error and fails loudly.
finish() {
  local _min="${T_MIN_ASSERTIONS:-0}" _ran=$((T_PASS + T_FAIL))
  case "$_min" in
    ''|*[!0-9]*) printf '  FAIL T_MIN_ASSERTIONS is not a non-negative integer: [%s]\n' "$_min"; T_FAIL=$((T_FAIL + 1)) ;;
    *) if [ "$_min" -gt 0 ] && [ "$_ran" -lt "$_min" ]; then
         printf '  FAIL assertion floor: %d assertion(s) ran, %d required (T_MIN_ASSERTIONS)\n' "$_ran" "$_min"
         T_FAIL=$((T_FAIL + 1))
       fi ;;
  esac
  printf '\n%s: %d passed, %d failed, %d skipped\n' "${0##*/}" "$T_PASS" "$T_FAIL" "$T_SKIP"
  [ "$T_FAIL" -eq 0 ] || { printf 'FAILED: %s\n' "${T_FAILED_NAMES[*]}"; return 1; }
  return 0
}

# wu_root — repository root, derived from this file, never from $PWD.
wu_root() {
  ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P) || exit 2
  WIZ="$ROOT/scripts/lib/wizard_ui.sh"
  SETUP="$ROOT/scripts/setup.sh"
  UPDATE="$ROOT/scripts/update.sh"
  [ -r "$WIZ" ]    || { echo "lib.sh: missing $WIZ" >&2; exit 2; }
  [ -r "$SETUP" ]  || { echo "lib.sh: missing $SETUP" >&2; exit 2; }
}

# wu_work — private work dir, removed on exit. Guarded so a bad variable can
# never widen the delete (scripts/lib/safe_rm.sh rules, §11.4.287).
wu_work() {
  WORK=$(mktemp -d "${TMPDIR:-/tmp}/helix-wizard-ui.XXXXXX") || exit 2
  trap 'wu_cleanup' EXIT
}
wu_cleanup() {
  [ -n "${WORK:-}" ] && [ -d "$WORK" ] || return 0
  case "$WORK" in */helix-wizard-ui.*) ;; *) return 0 ;; esac
  rm -rf -- "${WORK:?}"
}

# wu_sh SCRIPT — run SCRIPT (bash) with the library sourced, env passed through.
# Sets WU_OUT / WU_ERR / WU_RC.
wu_sh() {
  local script=$1 lib=${WIZ_OVERRIDE:-$WIZ}
  : >"$WORK/out"; : >"$WORK/err"
  WU_RC=0
  ( . "$lib"; eval "$script" ) >"$WORK/out" 2>"$WORK/err" || WU_RC=$?
  WU_OUT=$(cat "$WORK/out")
  WU_ERR=$(cat "$WORK/err")
}

# wu_has_esc TEXT — 0 when TEXT contains an ESC (0x1b) byte. The central
# assertion of the degradation tests: no escape sequence may reach a non-terminal.
wu_has_esc() { case "$1" in *$'\033'*) return 0 ;; *) return 1 ;; esac; }
# wu_has_cr TEXT — 0 when TEXT contains a carriage return.
wu_has_cr()  { case "$1" in *$'\r'*) return 0 ;; *) return 1 ;; esac; }

# wu_have_pty — 0 when this platform can give us a pseudo-terminal via `script`.
wu_have_pty() { command -v script >/dev/null 2>&1; }
# wu_on_pty SCRIPT — run SCRIPT under a pty so `[ -t 1 ]` is true. Sets WU_OUT.
# TERM=xterm is forced: under `env -i` (the full-suite retest) TERM is unset, bash then defaults it to dumb and the banner correctly degrades to one line.
wu_on_pty() {
  local script=$1 rc=0
  WU_OUT=$(TERM=xterm script -qec "bash -c '. \"$WIZ\"; eval \"\$(cat $WORK/snippet)\"'" /dev/null 2>/dev/null) || rc=$?
  WU_RC=$rc
}
