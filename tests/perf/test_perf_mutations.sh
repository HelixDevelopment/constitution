#!/usr/bin/env bash
# tests/perf/test_perf_mutations.sh — the paired §1.1 mutation test for the §11.4.27 `performance` type.
#
# Purpose
#   `docs/notes/test-type-coverage.md` records `performance` as COVERED on the strength of six rows
#   (`tests/toon/test_perf.py`, `tests/sync/test_perf.sh`, four `test_stress_perf.sh`). A row count does
#   not prove those suites can FAIL, and `tests/test_type_coverage.sh` refuses a COVERED claim with no
#   proof artefact. This file supplies the proof: it injects the pathology the performance suite exists
#   to catch — an accidental quadratic re-encode loop — into a COPY of the encoder and requires the REAL,
#   UNMODIFIED `tests/toon/test_perf.py` to FAIL against it (§1.1).
#
#   WHY THIS MUTATION. `tests/toon/test_perf.py`'s own header states the bound is there "to catch a
#   PATHOLOGICAL encoder (quadratic behaviour, an accidental re-encode loop, a verification step that
#   doubles an already-slow path)". The mutation is exactly that: `to_toon` re-serialises the whole
#   payload once per row, so cost grows with rows^2. It is injected into the encoder, never into the
#   test, so the assertions under test are byte-for-byte the registered ones.
#
#   THE SEAM. `tests/toon/toon_testlib.py` imports `toon_payload` from `TOON_MODULE_DIR` when set
#   ("for mutation runs" — its own words); that is the documented seam this file uses, so no file in the
#   repository is modified.
#
#   CASES
#     perf.control         unmutated encoder, same budget            -> exit 0 (the baseline; without it a
#                          FAIL below could be an environment artefact, §11.4.201(1))
#     perf.mutation_applied the mutant parses and differs from the encoder
#     perf.mutation_killed  the real suite, same budget, mutant      -> non-zero exit AND the
#                          `absolute:large-under-budget` assertion FAILs
#
# Usage
#   bash tests/perf/test_perf_mutations.sh            # 0 all cases held, 1 a case failed, 77 subject SKIP
#   bash tests/perf/test_perf_mutations.sh --help     # this block
#   Environment: PERF_MUTATIONS_ROOT (repo-root override), PERF_MUTATIONS_BUDGET_MS (budget used for BOTH
#   runs; default 200 — it must be a budget the UNMUTATED encoder meets comfortably, which the control
#   case proves on every run rather than assuming).
#
# Inputs
#   tests/toon/test_perf.py, tests/toon/toon_testlib.py   (the registered entry point — RUN, never edited)
#   scripts/toon/toon_payload.py                          (the subject — copied, then mutated in the copy)
#   docs/findings/zero_findings_ledger.jsonl              (the real payload the suite times)
#   python3 with the official `toon_format` package (the suite self-SKIPs at 77 without it).
#
# Outputs
#   stdout: `PASS <case>` / `FAIL <case> ...` per case, the mutant run's failing assertions indented under
#           the FAIL, then `perf-mutations: PASS=n FAIL=n`.
#   Exit codes: 0 every case held; 1 a case failed; 77 the subject SKIPped (§11.4.3 — never a pass).
#
# Side-effects
#   Writes ONLY inside one mktemp -d scratch under $TMPDIR, removed by an EXIT trap through
#   scripts/lib/safe_rm.sh (§11.4.287). No repository, $HOME or network writes.
#
# Dependencies
#   bash >= 4, python3 + toon_format, coreutils. No network, no device.
#
# Determinism
#   The mutation is textual and the injected work is linear in rows, so the verdict is stable; the mutant
#   run is dominated by the injected cost and costs ~25 s, the control ~1 s (§11.4.50: two consecutive
#   runs return the same PASS/FAIL set).
#
# Cross-references
#   §1.1      the paired-mutation requirement this file satisfies
#   §11.4.27  test-type breadth; `performance` is the type whose coverage this proves
#   §11.4.115 the mutant run IS the observed RED for this type
#   §11.4.201 / §11.4.201(1) the gate asserts the real condition and refuses a healthy subject
#   §11.4.289 LIVE vs GATE-LOGIC; the payload and the encoder are the real ones, never a fixture
#   §11.4.18  this documentation block
#   docs/notes/test-type-coverage.md  the matrix row whose COVERED claim names this file
#
# Classification: universal (§11.4.17) — encoder path, budget and mutation anchor are consumer DATA.
set -uo pipefail

ROOT="${PERF_MUTATIONS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
SUBJECT="$ROOT/tests/toon/test_perf.py"
ENCODER="$ROOT/scripts/toon/toon_payload.py"
BUDGET="${PERF_MUTATIONS_BUDGET_MS:-200}"

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  sed -n '2,60p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit 0
fi

die() { echo "FAIL setup $*" >&2; exit 1; }

[ -f "$SUBJECT" ] || die "subject missing: $SUBJECT"
[ -f "$ENCODER" ] || die "encoder (the mutated subject) missing: $ENCODER"
command -v python3 >/dev/null 2>&1 || {
  echo "SKIP perf_mutations python3 is not installed (reason topology_unsupported)"
  echo "perf-mutations: PASS=0 FAIL=0 SKIP=1"
  exit 77
}

TMPBASE="${TMPDIR:-/tmp}"
SB="$(mktemp -d "$TMPBASE/perf-mutations.XXXXXX")" || die "mktemp failed"
: "${SB:?scratch root empty}"
case "$SB" in "$TMPBASE"/perf-mutations.*) ;; *) echo "scratch outside temp base: $SB" >&2; exit 2 ;; esac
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
  echo "perf-mutations: PASS=$PASS_N FAIL=$FAIL_N"
  [ "$FAIL_N" -eq 0 ]
}

# ---- control: the unmutated encoder meets the budget the mutation run uses ------------------------
# The control IS the budget's justification: if the real encoder could not meet this budget, a FAIL in
# the mutation case would say nothing about the mutation.
TOON_PERF_BUDGET_MS="$BUDGET" python3 "$SUBJECT" >"$SB/control.log" 2>&1
CTL_RC=$?
if [ "$CTL_RC" -eq 0 ]; then
  pass "perf.control the real tests/toon/test_perf.py exits 0 on the unmodified encoder at a ${BUDGET} ms budget ($(grep -cE '^perf: PASS' "$SB/control.log" >/dev/null 2>&1; tail -1 "$SB/control.log"))"
elif [ "$CTL_RC" -eq 77 ]; then
  echo "SKIP perf_mutations the subject SKIPped (exit 77: the official toon_format package is not importable) — nothing to mutate (reason artifact_not_yet_built)"
  echo "perf-mutations: PASS=$PASS_N FAIL=$FAIL_N SKIP=1"
  exit 77
else
  fail "perf.control the real test_perf.py exits $CTL_RC on the UNMODIFIED encoder at a ${BUDGET} ms budget — the baseline is not green, so a mutation result proves nothing; tail:"
  tail -6 "$SB/control.log" | sed 's/^/    /'
  finish
  exit 1
fi

# ---- the mutation: an accidental quadratic re-encode loop ----------------------------------------
# `to_toon` re-serialises the whole payload once per row. Cost becomes ~rows^2, which is the pathology
# the suite's ABSOLUTE budget exists to catch. Injected into the encoder COPY only.
MUT="$SB/toon_payload.py"
cp "$ENCODER" "$MUT" || die "could not copy the encoder"
if ! python3 - "$MUT" <<'PY'
import ast
import sys

path = sys.argv[1]
src = open(path, encoding="utf-8").read()
anchor = "\ndef to_toon("
if anchor not in src:
    sys.exit("mutation anchor not found: to_toon() moved or was renamed; re-anchor this mutation "
             "rather than deleting the case")
head, tail = src.split(anchor, 1)
first_nl = tail.index("\n") + 1
mutation = (
    "\n    # MUTATION (test_perf_mutations.sh): re-serialise the whole payload once per row -> the\n"
    "    # accidental quadratic re-encode loop the ABSOLUTE budget exists to catch.\n"
    "    if isinstance(value, list):\n"
    "        for _mut_row in range(len(value)):\n"
    "            json.dumps(value, separators=(\",\", \":\"), ensure_ascii=False, allow_nan=False)\n"
)
mutated = head + anchor + tail[:first_nl] + mutation + tail[first_nl:]
ast.parse(mutated)  # a mutant that does not parse proves nothing about the assertions
open(path, "w", encoding="utf-8").write(mutated)
PY
then
  fail "perf.mutation_applied the mutation could not be applied (anchor moved or the mutant does not parse) — re-anchor it; never delete the case"
  finish
  exit 1
fi
if cmp -s "$ENCODER" "$MUT"; then
  fail "perf.mutation_applied the 'mutant' is byte-identical to the encoder — nothing was mutated"
else
  pass "perf.mutation_applied the mutant parses and differs from scripts/toon/toon_payload.py (quadratic re-encode loop injected)"
fi

# ---- the mutation must be KILLED by the real, unmodified suite -----------------------------------
TOON_MODULE_DIR="$SB" TOON_PERF_BUDGET_MS="$BUDGET" python3 "$SUBJECT" >"$SB/mutant.log" 2>&1
MUT_RC=$?
sig=0
grep -qE '^FAIL perf: absolute:large-under-budget' "$SB/mutant.log" && sig=1
if [ "$MUT_RC" -ne 0 ] && [ "$sig" = 1 ]; then
  pass "perf.mutation_killed the real test_perf.py exits $MUT_RC and FAILs 'absolute:large-under-budget' against the quadratic mutant — the performance assertions are load-bearing (§1.1)"
else
  fail "perf.mutation_killed expected a non-zero exit AND 'absolute:large-under-budget' to fail; measured exit=$MUT_RC signature=$sig — the budget is decoration; tail:"
  tail -8 "$SB/mutant.log" | sed 's/^/    /'
fi

finish
