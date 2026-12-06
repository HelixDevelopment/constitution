#!/usr/bin/env bash
# tests/prompts/lib.sh — shared helpers for the setup-prompt test suites.
#
# Sourced (never executed) by tests/prompts/test_*.sh. Provides:
#   REPO        absolute path of the constitution repository under test
#   ROTATE      absolute path of scripts/prompts/rotate_setup_prompt.sh
#   GATE        absolute path of scripts/gates/cm_setup_prompt_latest_present.sh
#   mk_sandbox  -> creates a mktemp -d sandbox inside the per-run dir (removed at exit), prints it
#   mk_setup_dir <root> -> creates <root>/docs/prompts/setup with 01_old.md,
#                  02_middle.md and a latest.md carrying a valid PROMPT block
#   prompt_doc <marker> -> prints a minimal valid prompt document whose PROMPT
#                  block contains <marker>
#   ok / no <label> / check <label> <cmd...> -> counters; summary prints
#                  "RESULT: <name> pass=N fail=M skip=K" and returns non-zero on any fail
#   skip <label>  -> an UNCONFIRMED / not-verifiable item: counted as skip, NEVER as pass
#
# Every sandbox lives under `mktemp -d` and is removed with safe_rm_rf
# (§11.4.287); nothing outside the sandbox is written. $HOME is never
# reassigned. No network, no LLM calls.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ROTATE="$REPO/scripts/prompts/rotate_setup_prompt.sh"
GATE="$REPO/scripts/gates/cm_setup_prompt_latest_present.sh"
# shellcheck source=../../scripts/lib/safe_rm.sh
. "$REPO/scripts/lib/safe_rm.sh"

PASS=0
FAIL=0
SKIP=0

# TMP-LEAK-01: sandboxes used to be registered in an array that mk_sandbox appended to INSIDE
# `S="$(mk_sandbox)"` (a subshell), so the registration was lost and nothing was removed.
# Now ONE per-run directory is created at source time (tmp_run_dir.sh), TMPDIR points at it,
# and every `mktemp -d` below lands inside it, whatever subshell makes the call. It is removed
# on EXIT, INT, TERM and HUP (a SIGKILL leaves this one directory, not one per sandbox).
# shellcheck source=../../scripts/lib/tmp_run_dir.sh
. "$REPO/scripts/lib/tmp_run_dir.sh"
tmp_run_dir_init prompts-tests

_cleanup_sandboxes() { tmp_run_dir_cleanup; }

mk_sandbox() {
  local s
  s="$(mktemp -d)" || { echo "mktemp failed" >&2; return 1; }
  printf '%s\n' "$s"
}

prompt_doc() {
  local marker="${1:-default}"
  printf '# Test prompt %s\n\nIntro.\n\n## PROMPT\n\n```\nYou are a test agent. Marker: %s\nDo nothing.\n```\n\n## After\n\ntext\n' \
    "$marker" "$marker"
}

mk_setup_dir() {
  local root="${1:?root}" d
  d="$root/docs/prompts/setup"
  mkdir -p "$d"
  prompt_doc old >"$d/01_old.md"
  prompt_doc middle >"$d/02_middle.md"
  prompt_doc current >"$d/latest.md"
  printf '%s\n' "$d"
}

ok() { PASS=$((PASS + 1)); printf 'PASS %s\n' "$1"; }
no() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }
skip() { SKIP=$((SKIP + 1)); printf 'SKIP UNCONFIRMED: %s\n' "$1"; }

# check <label> <command...> : PASS when the command exits 0
check() {
  local label="$1"; shift
  if "$@"; then ok "$label"; else no "$label"; fi
}

# expect_rc <label> <expected-rc> <command...>
expect_rc() {
  local label="$1" want="$2" rc; shift 2
  "$@" >/dev/null 2>&1; rc=$?
  if [ "$rc" -eq "$want" ]; then ok "$label (rc=$rc)"; else no "$label (rc=$rc want=$want)"; fi
}

# tree_digest <dir> : deterministic digest of names + contents (dotfiles included)
tree_digest() {
  ( cd "${1:?dir}" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum ) | sha256sum | cut -d' ' -f1
}

# summary NAME — print the tally; non-zero iff any assertion failed. T_MIN_ASSERTIONS (opt-in per suite,
# default 0 = off) is an assertion floor: a run that executes FEWER assertions than it declares has lost
# coverage and must FAIL, never print a green tally. A non-numeric value is a config error and fails loudly.
summary() {
  local _min="${T_MIN_ASSERTIONS:-0}" _ran=$((PASS + FAIL))
  case "$_min" in
    ''|*[!0-9]*) printf 'FAIL T_MIN_ASSERTIONS is not a non-negative integer: [%s]\n' "$_min"; FAIL=$((FAIL + 1)) ;;
    *) if [ "$_min" -gt 0 ] && [ "$_ran" -lt "$_min" ]; then
         printf 'FAIL assertion floor: %d assertion(s) ran, %d required (T_MIN_ASSERTIONS)\n' "$_ran" "$_min"
         FAIL=$((FAIL + 1))
       fi ;;
  esac
  printf 'RESULT: %s pass=%d fail=%d skip=%d\n' "${1:-suite}" "$PASS" "$FAIL" "$SKIP"
  [ "$FAIL" -eq 0 ]
}
