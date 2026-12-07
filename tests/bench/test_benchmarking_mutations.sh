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
#   BUDGET. Both golden runs use `BENCH_N=1` and `BENCH_LUMEN_TIMEOUT=1` (both are consumer DATA the
#   entry point documents for exactly this purpose) so the proof costs ~35 s instead of ~15 min. The
#   determinism cases bypass Lumen entirely (`--lumen-bin ''` => BLOCKED, 0 s) and read no file bodies
#   (`--no-read`), so they add a few seconds. The reduced N is not a weakened bar: the assertions these
#   cases prove load-bearing (`grep_ground_truth`, the repeat comparison) are independent of the budget,
#   and the control cases re-prove on every run that the subject is GREEN at these settings.
#
#   CASES
#     benchmarking.control          real golden, same settings   -> exit 0 (baseline, §11.4.201(1))
#     benchmarking.mutation_applied  the mutated golden differs AND its needle is absent from the repo
#     benchmarking.mutation_killed   mutated golden              -> non-zero exit AND a
#                                    `benchmarking.grep_ground_truth` FAIL line
#     benchmarking.determinism_killed  a route whose VERDICT changes between repeats -> the harness
#                                    exits 1 and reports `determinism: DIVERGED`
#     benchmarking.determinism_control the same stub, held stable -> exit 0 and `determinism: IDENTICAL`
#                                    (§11.4.201(1): the divergence is attributed to the input change, not
#                                    to the stub being present)
#     benchmarking.volume_not_asserted the same verdicts but a DIFFERENT byte length per repeat -> exit 0
#                                    with `volume: VOLATILE`; this is the regression case for the
#                                    2026-12-06 defect, so it FAILS on the pre-fix harness (which hashed
#                                    `bytes` into the canonical form and reported DIVERGED)
#
#   WHY THE DETERMINISM CASES DRIVE THE HARNESS DIRECTLY. The registered entry point exposes no
#   `--codegraph-bin` seam, so a route cannot be made to change its answer through it. The harness is the
#   real, unmodified script the entry point drives; the injection is in the HARNESS'S OWN documented
#   binary seam (`--codegraph-bin`) and the divergence is in the ANSWER a route gives, never in an
#   assertion. `--no-read` plus `--lumen-bin ''` (falsy => the route reports BLOCKED, calls=0) keep the
#   three cases at a few seconds and remove every route that is not under test from the comparison.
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
#   scripts/bench/retrieval_bench.py                   (the real harness: the determinism cases drive it
#                                                       directly through its documented --codegraph-bin seam)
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
HARNESS="$ROOT/scripts/bench/retrieval_bench.py"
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

# ---- determinism cases: the repeat comparison must be able to FAIL, and must NOT fail on tree churn -----
# The three cases below vary ONLY the answer a route gives, through the harness's documented
# `--codegraph-bin` seam. `--no-read` and `--lumen-bin ''` (falsy => the route reports BLOCKED, calls=0)
# remove the real file-read and Lumen legs from the comparison, so each case costs a couple of rg calls.
[ -f "$HARNESS" ] || die "harness missing: $HARNESS"
SUB2="$SB/golden_two.json"
if ! python3 - "$GOLDEN" "$SUB2" <<'PY'
import json
import sys

src, out = sys.argv[1:3]
questions = json.load(open(src, encoding="utf-8"))
if not isinstance(questions, list) or len(questions) < 2:
    sys.exit("the golden set needs at least 2 questions for the determinism cases")
json.dump(questions[:2], open(out, "w", encoding="utf-8"), indent=1)
PY
then
  fail "benchmarking.determinism_killed the 2-question golden subset could not be built from the declared set"
  finish
  exit 1
fi

STUB="$SB/codegraph-stub"
cat >"$STUB" <<'STUBEOF'
#!/usr/bin/env bash
# Stand-in for the `codegraph query --json` route, injected through the harness's own --codegraph-bin
# seam. The answer is chosen by a per-invocation COUNTER, never by timing, so the repeat sequence is
# decided by data: the only thing that varies between repeats is the answer this route gives.
n_file="${STUB_COUNTER:?}"
n=0
[ -f "$n_file" ] && n="$(cat "$n_file")"
n=$((n + 1))
printf '%s' "$n" >"$n_file"
case "${STUB_MODE:-stable}" in
  alternate)
    if [ "$n" -le "${STUB_SPLIT:-2}" ]; then printf '[]'
    else printf '[{"node":{"filePath":"README.md"}}]'; fi ;;
  same_verdict_other_bytes)
    if [ "$n" -le "${STUB_SPLIT:-2}" ]; then printf '[]'
    else printf '[  ]            '; fi ;;
  *) printf '[]' ;;
esac
STUBEOF
chmod +x "$STUB"

# run_stub_case <mode> <counter> <outdir> -> prints the harness's exit code
run_stub_case() {
  local mode="$1" counter="$2" out="$3"
  : >"$counter"
  STUB_MODE="$mode" STUB_SPLIT=2 STUB_COUNTER="$counter" \
    python3 "$HARNESS" --project "$ROOT" --golden "$SUB2" --out "$out" --n 2 \
      --no-read --lumen-bin "" --codegraph-bin "$STUB" >"$out.log" 2>&1
  echo "$?"
}

# CASE A (control, §11.4.201(1)): a stable injected route must still produce IDENTICAL repeats, so the
# divergence in CASE B is attributable to the changed ANSWER and not to the stub being present at all.
OUTD="$SB/det-stable"
RCS="$(run_stub_case stable "$SB/counter-stable" "$OUTD")"
if [ "$RCS" -eq 0 ] && grep -q '^determinism: IDENTICAL' "$OUTD/summary.txt" 2>/dev/null; then
  pass "benchmarking.determinism_control two repeats over an injected route with a CONSTANT answer are IDENTICAL (exit 0) — the comparison does not fire on a healthy sequence"
else
  fail "benchmarking.determinism_control expected exit 0 and 'determinism: IDENTICAL' for a constant injected answer; measured exit=$RCS summary=$(grep -m1 '^determinism:' "$OUTD/summary.txt" 2>/dev/null)"
fi

# CASE B (mutation): the answer CHANGES between repeats, so a STABLE column (verdict) differs. The harness
# must notice: exit 1 and a DIVERGED verdict. If this case passes with exit 0 the repeat comparison is
# decoration and every "n repeats agreed" claim in this repository is worthless.
OUTD="$SB/det-alternate"
RCA="$(run_stub_case alternate "$SB/counter-alternate" "$OUTD")"
if [ "$RCA" -eq 1 ] && grep -q '^determinism: DIVERGED' "$OUTD/summary.txt" 2>/dev/null; then
  pass "benchmarking.determinism_killed a route whose verdict changes between repeats exits 1 with 'determinism: DIVERGED' — the repeat comparison is load-bearing (§1.1, §11.4.50)"
else
  fail "benchmarking.determinism_killed expected exit 1 and 'determinism: DIVERGED' when a verdict changes between repeats; measured exit=$RCA summary=$(grep -m1 '^determinism:' "$OUTD/summary.txt" 2>/dev/null)"
fi

# CASE C (the 2026-12-06 defect itself): the same verdicts, a DIFFERENT byte length per repeat. That is
# exactly the measured live-tree churn (190346/191417/192586 B). It must be REPORTED (`volume: VOLATILE`)
# and must NOT fail the run — on the pre-fix harness, which hashed `bytes` into the canonical form, this
# case reads DIVERGED and exits 1.
OUTD="$SB/det-volume"
RCV="$(run_stub_case same_verdict_other_bytes "$SB/counter-volume" "$OUTD")"
if [ "$RCV" -eq 0 ] && grep -q '^determinism: IDENTICAL' "$OUTD/summary.txt" 2>/dev/null \
   && grep -q '^volume: VOLATILE' "$OUTD/summary.txt" 2>/dev/null; then
  pass "benchmarking.volume_not_asserted identical verdicts with different byte lengths stay IDENTICAL and report 'volume: VOLATILE' (exit 0) — tree churn is reported, never turned into a flake"
else
  fail "benchmarking.volume_not_asserted expected exit 0, 'determinism: IDENTICAL' and 'volume: VOLATILE' when only the reported bytes differ; measured exit=$RCV determinism=$(grep -m1 '^determinism:' "$OUTD/summary.txt" 2>/dev/null) volume=$(grep -m1 '^volume:' "$OUTD/summary.txt" 2>/dev/null)"
fi

finish
