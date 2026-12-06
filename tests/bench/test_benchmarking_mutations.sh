#!/usr/bin/env bash
# tests/bench/test_benchmarking_mutations.sh — the paired §1.1 mutation test for the §11.4.27
# `benchmarking` type.
#
# Purpose
#   `docs/notes/test-type-coverage.md` records `benchmarking` as COVERED on the strength of
#   `tests/bench/test_retrieval_benchmark.sh`. A row count and a green run do not prove that suite can
#   FAIL, and `tests/test_type_coverage.sh` refuses a COVERED claim with no proof artefact. This file
#   supplies the proof: it runs the REAL, UNMODIFIED benchmark entry point twice — once against the real
#   golden question set and once against a MUTATED one — and requires its ground-truth assertion to
#   distinguish them (§1.1).
#
#   WHY THIS MUTATION. The entry point exists to prove a retrieval route still finds the DECLARED gold
#   answer; its own words: "if it drops, the golden has gone stale (a renamed file) or the route broke —
#   both are real signals". The mutation declares a gold answer that does not exist in the repository
#   (negative control: this file checks the needle really is absent), which is precisely a stale golden.
#   The mutation is applied to the golden DATA the suite declares its ground truth in — never to the
#   suite's assertions, which run byte-for-byte as registered.
#
#   BUDGET. Both runs use `BENCH_N=1` and `BENCH_LUMEN_TIMEOUT=1` (both are consumer DATA the entry point
#   documents for exactly this purpose) so the proof costs ~35 s instead of ~15 min. The reduced N is not a
#   weakened bar: the assertion this file proves load-bearing (`grep_ground_truth`) is independent of N,
#   and the control case re-proves on every run that the suite is GREEN at this setting.
#
#   CASES
#     benchmarking.control          real golden, same settings   -> exit 0 (baseline, §11.4.201(1))
#     benchmarking.mutation_applied  the mutated golden differs AND its needle is absent from the repo
#     benchmarking.mutation_killed   mutated golden              -> non-zero exit AND a
#                                    `benchmarking.grep_ground_truth` FAIL line
#
# Usage
#   bash tests/bench/test_benchmarking_mutations.sh           # 0 all cases held, 1 failed, 77 SKIP
#   bash tests/bench/test_benchmarking_mutations.sh --help    # this block
#   Environment: BENCH_MUTATIONS_ROOT (repo-root override; default = this file's repository),
#                BENCH_MUTATIONS_N (repeats for both runs, default 1),
#                BENCH_MUTATIONS_LUMEN_TIMEOUT (per-query Lumen budget for both runs, default 1).
#
# Inputs
#   tests/bench/test_retrieval_benchmark.sh            (the registered entry point — RUN, never edited)
#   docs/qa/codegraph_lumen_2026-12-05/golden_questions.json  (copied, then mutated in the copy)
#   scripts/bench/retrieval_bench.py                   (the real harness the entry point drives)
#   python3, rg, codegraph (the entry point SKIPs at 77 when a prerequisite is absent).
#
# Outputs
#   stdout: `PASS <case>` / `FAIL <case> ...` per case, the entry point's failing lines indented under the
#           FAIL, then `benchmarking-mutations: PASS=n FAIL=n`.
#   Exit codes: 0 every case held; 1 a case failed; 77 the subject could not run (§11.4.3 — never a pass).
#
# Side-effects
#   Writes ONLY inside one mktemp -d scratch under $TMPDIR, removed by an EXIT trap through
#   scripts/lib/safe_rm.sh (§11.4.287). Read-only on the repository; no network egress (grep+read and the
#   local CodeGraph/Lumen routes only).
#
# Dependencies
#   bash >= 4, python3, rg, codegraph, coreutils.
#
# Determinism
#   Two runs with fixed expectations; the decision reads exit status and an assertion label, never a
#   measurement, so host load cannot change the verdict (§11.4.50).
#
# Cross-references
#   §1.1      the paired-mutation requirement this file satisfies
#   §11.4.27  test-type breadth; `benchmarking` is the type whose coverage this proves
#   §11.4.115 the mutant run IS the observed RED for this type
#   §11.4.201 / §11.4.201(1) the gate asserts the real condition and refuses a healthy subject
#   §11.4.289 the real harness, the real golden set and the real routes are exercised; only the declared
#             ground truth degrades
#   §11.4.18  this documentation block
#   docs/notes/test-type-coverage.md  the matrix row whose COVERED claim names this file
#
# Classification: universal (§11.4.17) — subject path, golden path and mutation are consumer DATA.
set -uo pipefail

ROOT="${BENCH_MUTATIONS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
SUBJECT="$ROOT/tests/bench/test_retrieval_benchmark.sh"
GOLDEN="$ROOT/docs/qa/codegraph_lumen_2026-12-05/golden_questions.json"
N="${BENCH_MUTATIONS_N:-1}"
LT="${BENCH_MUTATIONS_LUMEN_TIMEOUT:-1}"
NEEDLE="scripts/ZZZ-BENCH-MUTATION-NEEDLE-ABSENT-ZZZ.py"

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  sed -n '2,62p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit 0
fi

die() { echo "FAIL setup $*" >&2; exit 1; }

[ -f "$SUBJECT" ] || die "subject missing: $SUBJECT"
[ -f "$GOLDEN" ]  || die "golden question set missing: $GOLDEN"
command -v python3 >/dev/null 2>&1 || {
  echo "SKIP benchmarking_mutations python3 is not installed, so the mutation cannot be built (reason topology_unsupported)"
  echo "benchmarking-mutations: PASS=0 FAIL=0 SKIP=1"
  exit 77
}

TMPBASE="${TMPDIR:-/tmp}"
SB="$(mktemp -d "$TMPBASE/bench-mutations.XXXXXX")" || die "mktemp failed"
: "${SB:?scratch root empty}"
case "$SB" in "$TMPBASE"/bench-mutations.*) ;; *) echo "scratch outside temp base: $SB" >&2; exit 2 ;; esac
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
  echo "benchmarking-mutations: PASS=$PASS_N FAIL=$FAIL_N"
  [ "$FAIL_N" -eq 0 ]
}

# ---- control: the real golden, the same settings, must be GREEN ----------------------------------
BENCH_N="$N" BENCH_LUMEN_TIMEOUT="$LT" bash "$SUBJECT" >"$SB/control.log" 2>&1
CTL_RC=$?
if [ "$CTL_RC" -eq 0 ]; then
  pass "benchmarking.control the real tests/bench/test_retrieval_benchmark.sh exits 0 on the real golden set (n=$N, lumen budget ${LT}s: $(tail -1 "$SB/control.log"))"
elif [ "$CTL_RC" -eq 77 ]; then
  echo "SKIP benchmarking_mutations the subject SKIPped (exit 77: a declared dependency is absent) — nothing to mutate (reason artifact_not_yet_built)"
  echo "benchmarking-mutations: PASS=$PASS_N FAIL=$FAIL_N SKIP=1"
  exit 77
else
  fail "benchmarking.control the real benchmark entry point exits $CTL_RC on the REAL golden set — the baseline is not green, so a mutation result proves nothing; tail:"
  tail -8 "$SB/control.log" | sed 's/^/    /'
  finish
  exit 1
fi

# ---- the mutation: one declared gold answer does not exist in the repository ---------------------
MUTATED="$SB/golden_mutated.json"
if ! python3 - "$GOLDEN" "$MUTATED" "$NEEDLE" <<'PY'
import copy
import json
import sys

src, out, needle = sys.argv[1:4]
questions = json.load(open(src, encoding="utf-8"))
if not isinstance(questions, list) or not questions:
    sys.exit("golden question set is empty or not a list: nothing to mutate")
if "gold" not in questions[0]:
    sys.exit("mutation anchor not found: the first question has no 'gold' key; re-anchor this "
             "mutation rather than deleting the case")
mutated = copy.deepcopy(questions)
mutated[0]["gold"] = [needle]
json.dump(mutated, open(out, "w", encoding="utf-8"), indent=1)
PY
then
  fail "benchmarking.mutation_applied the mutated golden could not be built (anchor moved) — re-anchor it; never delete the case"
  finish
  exit 1
fi
# NEGATIVE CONTROL for the mutation's own discriminating power: the needle really is absent from this
# repository, so a FAIL below is attributable to the mutation, not to a gold answer that happened to exist.
if [ -e "$ROOT/$NEEDLE" ]; then
  fail "benchmarking.mutation_applied the fabricated gold path '$NEEDLE' already exists in this repository — the mutation cannot discriminate"
  finish
  exit 1
fi
if cmp -s "$GOLDEN" "$MUTATED"; then
  fail "benchmarking.mutation_applied the mutated golden is byte-identical to the real one — nothing was mutated"
  finish
  exit 1
fi
pass "benchmarking.mutation_applied the mutated golden differs from the declared set and its gold path '$NEEDLE' does not exist here (negative control)"

# ---- the mutation must be KILLED by the real, unmodified entry point ----------------------------
BENCH_GOLDEN="$MUTATED" BENCH_N="$N" BENCH_LUMEN_TIMEOUT="$LT" bash "$SUBJECT" >"$SB/mutant.log" 2>&1
MUT_RC=$?
sig=0
grep -q '^FAIL benchmarking.grep_ground_truth' "$SB/mutant.log" && sig=1
if [ "$MUT_RC" -ne 0 ] && [ "$sig" = 1 ]; then
  pass "benchmarking.mutation_killed the real entry point exits $MUT_RC and FAILs 'benchmarking.grep_ground_truth' against the stale golden — the ground-truth assertion is load-bearing (§1.1)"
else
  fail "benchmarking.mutation_killed expected a non-zero exit AND a 'FAIL benchmarking.grep_ground_truth' line; measured exit=$MUT_RC signature=$sig — the ground-truth assertion is decoration; tail:"
  tail -10 "$SB/mutant.log" | sed 's/^/    /'
fi

finish
