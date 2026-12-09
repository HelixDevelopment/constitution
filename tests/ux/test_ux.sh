#!/usr/bin/env bash
# tests/ux/test_ux.sh — the hermetic §11.4.27 `ux` test-type entry point.
#
# Purpose
#   Give the `ux` test type a runnable entry point in the default full suite. The repository HAS a real
#   UX harness — tests/jev_live/run_matrix.sh owns three ux-tagged checks (ux.status_snapshot GATE-LOGIC,
#   ux.credits_line LIVE, ux.session_banner GATE-LOGIC) — but before this file the type had ZERO rows in
#   config/full_suite_manifest.tsv, so §11.4.27 breadth was claimed while UX was never exercised by the
#   suite. Measured 2026-12-06 on the pre-change driver: `--only ux` exits 1 with 1 PASS / 1 FAIL / 1 SKIP,
#   the FAIL being `ux.credits_line` reporting a genuinely overspent OpenRouter account (-0.2). That is an
#   ENVIRONMENT condition, not a product defect (§11.4.289: never reported as a product FAIL), and it made
#   the type unregistrable: a default-tier row would have been permanently red for a reason the code cannot
#   fix. This entry point therefore drives the driver with `--skip-live`, which turns every key-dependent
#   leg into an honest SKIP-with-reason (§11.4.3) and leaves the key-free UX assertion running.
#
# Usage
#   bash tests/ux/test_ux.sh          # 0 PASS, 1 FAIL, 77 SKIP (a declared dependency is absent)
#   bash tests/ux/test_ux.sh --help   # this block
#   Environment: UX_TEST_ROOT (repo-root override; default = this file's repository).
#
# Inputs
#   tests/jev_live/run_matrix.sh + tests/jev_live/lib.sh  (the real ux harness being driven)
#   scripts/jev/jev-status.sh, scripts/jev/jev-banner.sh  (the user-visible surfaces the ux legs read)
#   jq, curl                                             (the driver exits 2 without them)
#
# Outputs
#   stdout: one `PASS <id>` / `SKIP <id> <reason>` / `FAIL <id> <reason>` line per ux leg, then a
#           `ux: PASS=n FAIL=n SKIP=n determinism=<IDENTICAL|DIVERGED>` summary line.
#   The driver's own machine evidence lands in its gitignored evidence directory
#   (tests/jev_live/evidence/<run-id>/, one verdict JSON per leg with a sha256 + timestamp).
#   Exit codes: 0 every asserted leg held and no leg FAILed; 1 a leg FAILed, the driver crashed, or the
#   two runs disagreed; 77 SKIP — jq or curl is absent, so the harness cannot run at all (§11.4.3).
#
# Side-effects
#   Read-only on the repository. The driver builds its own mktemp -d sandbox HOME and removes it on exit
#   (§11.4.287); this script adds one mktemp -d scratch for the captured logs, removed by an EXIT trap
#   through scripts/lib/safe_rm.sh. No network egress: `--skip-live` withholds the provider key.
#
# Dependencies
#   bash >= 4, jq, curl, mktemp. No provider key, no device, no network.
#
# Determinism
#   The driver is run TWICE and the two verdict signatures (leg id + verdict, in id order) must be
#   byte-identical (§11.4.50). Timestamps, run ids and evidence paths are excluded from the signature.
#
# Cross-references
#   §11.4.27  test-type breadth — this file is the `ux` type's entry point
#   §11.4.169 test-type taxonomy (ux as its own layer)
#   §11.4.289 LIVE vs GATE-LOGIC evidence classes; a SKIP is never a PASS
#   §11.4.3   SKIP-with-reason as a legitimate terminal outcome
#   §11.4.50  determinism (N=2 identical verdict signatures)
#   §11.4.201(7)(b) the control needle: a run that produced ZERO verdict rows is a blind instrument, never
#             a pass, so "no ux leg reported anything" FAILs instead of passing vacuously
#   §11.4.18  this documentation block; external guide: docs/testing/test_ux.md
#   docs/notes/test-type-coverage.md  the recorded matrix this entry point keeps truthful
#
# Classification: universal (§11.4.17) — no project literal; the harness path is consumer DATA.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

ROOT="${UX_TEST_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
DRIVER="$ROOT/tests/jev_live/run_matrix.sh"

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  sed -n '2,58p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit 0
fi

die() { echo "FAIL setup $*" >&2; exit 1; }

[ -x "$DRIVER" ] || [ -f "$DRIVER" ] || die "ux driver missing: $DRIVER"

# A declared dependency that is genuinely absent is a SKIP (§11.4.3), never a FAIL and never a PASS.
for dep in jq curl; do
  command -v "$dep" >/dev/null 2>&1 || { echo "SKIP ux.driver required tool '$dep' is not installed — the harness cannot run (§11.4.3), never counted as PASS"; echo "ux: PASS=0 FAIL=0 SKIP=1 determinism=n/a"; exit 77; }
done

TMPBASE="${TMPDIR:-/tmp}"
SB="$(mktemp -d "$TMPBASE/test-ux.XXXXXX")" || die "mktemp failed"
case "$SB" in "$TMPBASE"/test-ux.*) ;; *) echo "scratch outside temp base: $SB" >&2; exit 1 ;; esac
# shellcheck disable=SC2329  # invoked indirectly: `trap cleanup EXIT` below
cleanup() {
  [ -n "${SB:-}" ] || return 0
  if [ -r "$ROOT/scripts/lib/safe_rm.sh" ]; then
    SAFE_RM_ALLOWED_ROOTS="$TMPBASE" bash -c 'source "$1/scripts/lib/safe_rm.sh" && safe_rm_rf "$2"' _ "$ROOT" "$SB" >/dev/null 2>&1
  else
    rm -rf -- "${SB:?}"
  fi
}
trap cleanup EXIT

# signature <log> — the deterministic part of a run: "<leg id>\t<verdict>" in id order.
# The driver prints "%-9s %-14s %-11s %-22s %s" => $1 verdict, $2 type, $3 evidence class, $4 leg id.
signature() {
  grep -E '^(PASS|FAIL|SKIP)[[:space:]]+ux[[:space:]]' "$1" 2>/dev/null \
    | awk '{print $4 "\t" $1}' | LC_ALL=C sort
}

run_once() { # run_once <n> -> writes $SB/run<n>.log, echoes the driver exit code
  local n="$1" rc
  timeout -k 10 300 bash "$DRIVER" --only ux --skip-live >"$SB/run$n.log" 2>&1
  rc=$?
  echo "$rc"
}

RC1="$(run_once 1)"
RC2="$(run_once 2)"

FAILS=0
sig1="$(signature "$SB/run1.log")"; sig2="$(signature "$SB/run2.log")"
rows1="$(printf '%s\n' "$sig1" | grep -c . || true)"

# ---- assertion 1: the driver exited cleanly on both runs (a crash is a FAIL, never a silent SKIP).
if [ "$RC1" = 0 ] && [ "$RC2" = 0 ]; then
  echo "PASS ux.driver_exit the ux driver exited 0 on both runs (--only ux --skip-live)"
else
  echo "FAIL ux.driver_exit the ux driver exited rc1=$RC1 rc2=$RC2 (want 0/0); driver stderr:"; sed -n '1,20p' "$SB/run1.log" | sed 's/^/    /'
  FAILS=$((FAILS + 1))
fi

# ---- assertion 2: CONTROL NEEDLE (§11.4.201(7)(b)) — a run that produced ZERO ux verdict rows means the
# instrument could not see, not that UX is fine. Without this, an empty log would pass vacuously.
if [ "${rows1:-0}" -ge 1 ]; then
  echo "PASS ux.verdicts_present the driver really reported ux verdict rows (control needle: $rows1 row(s): $(printf '%s' "$sig1" | awk -F'\t' '{printf "%s=%s ", $1, $2}'))"
else
  echo "FAIL ux.verdicts_present the driver emitted ZERO ux verdict rows — the instrument is blind, which is never a PASS (§11.4.201(7)(b))"
  FAILS=$((FAILS + 1))
fi

# ---- assertion 3: the hermetic UX assertion itself ran and held. `ux.status_snapshot` reads the
# user-visible status surface (title / Mode / Endpoints sections) and needs no key; if it is missing from
# the selection, or SKIPped, the type is not covered.
if printf '%s\n' "$sig1" | grep -qx $'ux.status_snapshot\tPASS'; then
  echo "PASS ux.status_snapshot the user-visible status surface was asserted and holds (title/Mode/Endpoints sections present)"
else
  echo "FAIL ux.status_snapshot expected PASS for the hermetic status-surface assertion; got '$(printf '%s\n' "$sig1" | awk -F'\t' '$1=="ux.status_snapshot"{print $2}')'"
  FAILS=$((FAILS + 1))
fi

# ---- assertion 4: no leg FAILed in either run. A FAIL is a real product signal and must never be hidden
# behind the type-level verdict; the per-key environment legs SKIP instead (§11.4.3/§11.4.289).
for n in 1 2; do
  f="$(signature "$SB/run$n.log" | awk -F'\t' '$2=="FAIL"{print $1}' | tr '\n' ' ')"
  if [ -z "$f" ]; then
    echo "PASS ux.no_fails run$n reported no FAIL leg"
  else
    echo "FAIL ux.no_fails run$n reported FAIL on: $f"
    FAILS=$((FAILS + 1))
  fi
done

# ---- assertion 5: determinism (§11.4.50) — two runs, identical verdict signature.
if [ -n "$sig1" ] && [ "$sig1" = "$sig2" ]; then
  echo "PASS ux.determinism two runs produced identical verdict signatures ($rows1 leg(s))"
else
  echo "FAIL ux.determinism the two runs DIVERGED (non-deterministic measurement is not evidence)"
  diff <(printf '%s\n' "$sig1") <(printf '%s\n' "$sig2") | sed -n '1,10p' | sed 's/^/    /'
  FAILS=$((FAILS + 1))
fi

new_fail="$(signature "$SB/run1.log" | awk -F'\t' '$2=="FAIL"' | wc -l | tr -d ' ')"
skip_n="$(signature "$SB/run1.log" | awk -F'\t' '$2=="SKIP"' | wc -l | tr -d ' ')"
pass_n="$(signature "$SB/run1.log" | awk -F'\t' '$2=="PASS"' | wc -l | tr -d ' ')"
echo "ux: PASS=$pass_n FAIL=$new_fail SKIP=$skip_n determinism=$([ "$sig1" = "$sig2" ] && echo IDENTICAL || echo DIVERGED)"
[ "$FAILS" -eq 0 ]
