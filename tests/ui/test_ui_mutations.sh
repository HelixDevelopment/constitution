#!/usr/bin/env bash
# tests/ui/test_ui_mutations.sh — the paired §1.1 mutation test for the §11.4.27 `ui` test type.
#
# Purpose
#   `docs/notes/test-type-coverage.md` records the `ui` type as COVERED on the strength of
#   `tests/wizard_ui/test_ui.sh` and `tests/sync/test_ui.sh`. A row count does not prove that those
#   suites can FAIL, and `tests/test_type_coverage.sh` therefore refuses a COVERED claim with no
#   proof artefact. This file supplies the proof for `ui`: it MUTATES the subject under test — a copy
#   of `scripts/lib/wizard_ui.sh`, the output convention `test_ui.sh` asserts — and requires the REAL,
#   UNMODIFIED `tests/wizard_ui/test_ui.sh` to FAIL against it. A mutation that survived would prove the
#   assertions are decoration (§1.1).
#
#   WHY THE LIBRARY AND NOT THE TEST: §1.1 mutates the CONDITION a suite asserts, never the suite's own
#   assertions. The library is the subject; the test is run byte-for-byte as registered. The test harness
#   supports this natively — `tests/wizard_ui/lib.sh` sources `${WIZ_OVERRIDE:-$WIZ}`, the seam this file
#   uses (the same seam `tests/wizard_ui/test_mutations.sh` uses).
#
#   CASES
#     ui.control          unmodified library + the real test -> exit 0 (the baseline the mutation is
#                         measured against; without it a FAIL below could be an environment artefact)
#     ui.mutation_applied  the mutant differs from the original by exactly the injected edit
#     ui.mutation_killed   the real test run with WIZ_OVERRIDE=<mutant> exits non-zero AND reports a
#                         `no ESC bytes off a TTY` failure — the mutation (colour forced on regardless of
#                         the stream) is what the assertion catches, not something incidental
#
# Usage
#   bash tests/ui/test_ui_mutations.sh            # 0 every case held, 1 a case failed, 77 subject SKIP
#   bash tests/ui/test_ui_mutations.sh --help     # this block
#   Environment: UI_MUTATIONS_ROOT (repo-root override; default = this file's repository)
#
# Inputs
#   tests/wizard_ui/test_ui.sh   (the registered `ui` entry point — RUN, never modified)
#   scripts/lib/wizard_ui.sh     (the subject — copied into scratch, then mutated in the copy)
#   bash, python3 (the one-shot textual edit), coreutils.
#
# Outputs
#   stdout: one `PASS <case>` / `FAIL <case> ...` line per case, the mutant run's failing assertion
#           lines indented under the FAIL, then a `ui-mutations: PASS=n FAIL=n` summary.
#   Exit codes: 0 every case held; 1 at least one case failed; 77 the subject could not run at all
#           (§11.4.3 SKIP-with-reason — never counted as a pass).
#
# Side-effects
#   Writes ONLY inside one mktemp -d scratch under $TMPDIR, removed by an EXIT trap through
#   scripts/lib/safe_rm.sh (§11.4.287). The repository, $HOME and the real library are never written.
#
# Dependencies
#   bash >= 4, python3, mktemp, grep. No network, no device, no LLM.
#
# Determinism
#   Both runs are held to a fixed expectation (0 and non-zero) and the mutation edit is textual, so two
#   runs return the same verdict. The run costs ~2 s (§11.4.50 does not apply to a boolean verdict).
#
# Cross-references
#   §1.1      the paired-mutation requirement this file satisfies
#   §11.4.27  test-type breadth; `ui` is the type whose coverage this proves
#   §11.4.115 RED observed before GREEN: the mutant run IS the observed RED for this type
#   §11.4.201 the gate asserts the real condition (the real suite's exit status), never a claim
#   §11.4.201(7)(a) the failure signature is matched as the suite's own assertion label, not a carrier
#   §11.4.289 nothing here claims a live result; the subject is the real in-tree suite
#   §11.4.18  this documentation block
#   docs/notes/test-type-coverage.md  the matrix row whose COVERED claim names this file
#
# Classification: universal (§11.4.17) — the subject path and mutation anchor are consumer DATA.
set -uo pipefail

ROOT="${UI_MUTATIONS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
SUBJECT="$ROOT/tests/wizard_ui/test_ui.sh"
LIBRARY="$ROOT/scripts/lib/wizard_ui.sh"

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  sed -n '2,60p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit 0
fi

die() { echo "FAIL setup $*" >&2; exit 1; }
fail_setup() { echo "FAIL $*"; exit 1; }

[ -f "$SUBJECT" ] || die "subject missing: $SUBJECT"
[ -f "$LIBRARY" ] || die "library (the mutated subject) missing: $LIBRARY"
command -v python3 >/dev/null 2>&1 || {
  echo "SKIP ui_mutations python3 is not installed, so the mutation cannot be applied (reason topology_unsupported)"
  echo "ui-mutations: PASS=0 FAIL=0 SKIP=1"
  exit 77
}

TMPBASE="${TMPDIR:-/tmp}"
SB="$(mktemp -d "$TMPBASE/ui-mutations.XXXXXX")" || die "mktemp failed"
: "${SB:?scratch root empty}"
case "$SB" in "$TMPBASE"/ui-mutations.*) ;; *) echo "scratch outside temp base: $SB" >&2; exit 2 ;; esac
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

PASS_N=0; FAIL_N=0
pass() { echo "PASS $*"; PASS_N=$((PASS_N + 1)); }
fail() { echo "FAIL $*"; FAIL_N=$((FAIL_N + 1)); }
finish() {
  echo "ui-mutations: PASS=$PASS_N FAIL=$FAIL_N"
  [ "$FAIL_N" -eq 0 ]
}

# ---- control: the unmodified library and the unmodified test must be GREEN -----------------------
# Without this the mutation case below could "pass" for an environmental reason (a suite that is red
# anyway would look like a killed mutation). This is the §11.4.201(1) attribution guard.
bash "$SUBJECT" >"$SB/control.log" 2>&1
CTL_RC=$?
if [ "$CTL_RC" -eq 0 ]; then
  pass "ui.control the real tests/wizard_ui/test_ui.sh exits 0 on the unmodified library ($(grep -c '^ok\|assertion' "$SB/control.log" >/dev/null 2>&1; tail -1 "$SB/control.log"))"
elif [ "$CTL_RC" -eq 77 ]; then
  echo "SKIP ui_mutations the subject SKIPped (exit 77) — its dependency is absent, so there is nothing to mutate (reason artifact_not_yet_built)"
  echo "ui-mutations: PASS=$PASS_N FAIL=$FAIL_N SKIP=1"
  exit 77
else
  fail "ui.control the real test_ui.sh exits $CTL_RC on the UNMODIFIED library — the baseline is not green, so a mutation result proves nothing; tail:"
  tail -5 "$SB/control.log" | sed 's/^/    /'
  finish
  exit 1
fi

# ---- the mutation: force colour on regardless of the stream --------------------------------------
# Anchor is the colour decision inside ui__use_colour: `local on=0` -> `local on=1`, so every prefix
# carries ESC bytes even into a pipe. `tests/wizard_ui/test_ui.sh` asserts the opposite.
MUT="$SB/mutant_wizard_ui.sh"
cp "$LIBRARY" "$MUT" || die "could not copy the library"
if ! python3 - "$MUT" <<'PY'
import sys

path = sys.argv[1]
src = open(path, encoding="utf-8").read()
old = "local on=0\n  if [ -t 1 ]; then WU_TTY=1; fi"
new = "local on=1\n  if [ -t 1 ]; then WU_TTY=1; fi"
if old not in src:
    sys.exit("mutation anchor not found: the colour decision moved; re-anchor this mutation rather "
             "than deleting the case")
open(path, "w", encoding="utf-8").write(src.replace(old, new, 1))
PY
then
  fail "ui.mutation_applied the mutation anchor is gone from scripts/lib/wizard_ui.sh — the case cannot be applied (re-anchor it; never delete it)"
  finish
  exit 1
fi
if cmp -s "$LIBRARY" "$MUT"; then
  fail "ui.mutation_applied the 'mutant' is byte-identical to the library — nothing was mutated"
else
  pass "ui.mutation_applied the mutant differs from scripts/lib/wizard_ui.sh (colour forced on regardless of the stream)"
fi

# ---- the mutation must be KILLED by the real, unmodified test ------------------------------------
WIZ_OVERRIDE="$MUT" bash "$SUBJECT" >"$SB/mutant.log" 2>&1
MUT_RC=$?
sig=0
grep -q 'no ESC bytes off a TTY' "$SB/mutant.log" && sig=1
if [ "$MUT_RC" -ne 0 ] && [ "$sig" = 1 ]; then
  pass "ui.mutation_killed the real test_ui.sh exits $MUT_RC and reports 'no ESC bytes off a TTY' against the mutant — the ui assertions are load-bearing (§1.1)"
else
  fail "ui.mutation_killed expected a non-zero exit AND the 'no ESC bytes off a TTY' assertion to fail; measured exit=$MUT_RC signature=$sig — the assertion is decoration; tail:"
  tail -6 "$SB/mutant.log" | sed 's/^/    /'
fi

finish
