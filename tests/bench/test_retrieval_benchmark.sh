#!/usr/bin/env bash
# tests/bench/test_retrieval_benchmark.sh — the §11.4.27 `benchmarking` test-type entry point.
#
# Purpose
#   Give the `benchmarking` test type a real, runnable entry point with a captured verdict. The
#   repository already ships a deterministic route benchmark — scripts/bench/retrieval_bench.py measures
#   grep+read vs CodeGraph vs Lumen per declared question (calls, bytes, est. tokens, hit/miss) and only
#   exits 0 when N repeats are byte-identical — and a golden question set exists IN TREE at
#   docs/qa/codegraph_lumen_2026-12-05/golden_questions.json. What was missing was registration: the type
#   had ZERO rows in config/full_suite_manifest.tsv, so the full suite never ran a benchmark (§11.4.27
#   breadth claimed, unexercised). This file is that entry point: it runs the real bench against the real
#   golden and turns its numbers into pass/fail assertions with a regression floor.
#
# Usage
#   bash tests/bench/test_retrieval_benchmark.sh          # 0 PASS, 1 FAIL, 77 SKIP (dependency absent)
#   bash tests/bench/test_retrieval_benchmark.sh --help   # this block
#   Environment (all optional):
#     BENCH_GOLDEN          golden question set (default: docs/qa/codegraph_lumen_2026-12-05/golden_questions.json)
#     BENCH_N               determinism repeats (default 3, §11.4.50)
#     BENCH_LUMEN_TIMEOUT   per-query Lumen budget in seconds (default 20)
#     BENCH_MIN_CG_HITS     regression floor for CodeGraph hits (default 3; measured baseline 4)
#     BENCH_TEST_ROOT       repo-root override (default: this file's repository)
#
# Inputs
#   scripts/bench/retrieval_bench.py     the benchmark harness (READ ONLY)
#   docs/qa/codegraph_lumen_2026-12-05/golden_questions.json   the golden question set (declared BEFORE
#                                        any route runs, §11.4.6; its `gold` paths are the ground truth)
#   rg, codegraph binaries; python3; the repository's own CodeGraph index (.codegraph/codegraph.db)
#
# Outputs
#   stdout: one PASS/FAIL line per assertion, the bench's own aggregate lines, and a final
#           `benchmarking: PASS=n FAIL=n` line. The full machine evidence (per-question, per-route TSV,
#           raw bytes of every route answer, canonical.sha256) is kept in a mktemp -d scratch that is
#           preserved on FAIL and removed on PASS.
#   Exit codes: 0 every assertion held; 1 an assertion failed (incl. non-determinism, which makes the
#   numbers non-evidence); 77 SKIP — a declared dependency (python3/rg/codegraph/golden) is absent, so
#   nothing could be measured (§11.4.3: a SKIP is never a PASS).
#
# Side-effects
#   Read-only on the repository: the bench runs rg/codegraph/lumen queries and writes ONLY into this
#   script's mktemp -d scratch (never into the measured tree — an out dir inside the project makes the
#   bench match the results it just wrote, i.e. observer contamination, §11.4.201(10)). Removal goes
#   through scripts/lib/safe_rm.sh (§11.4.287). No network egress is required by the asserted routes; the
#   Lumen route may contact a local embedding backend.
#
# Dependencies
#   python3, rg, codegraph, bash >= 4, mktemp. Lumen is OPTIONAL: when it cannot answer inside the
#   per-query budget the route is recorded BLOCKED with the reason (measured on this host: a real
#   semantic index answers correctly but takes 20-84 s per query, so the route is BLOCKED at any sane
#   budget) and that is reported honestly rather than counted as a miss or dropped from the table.
#
# Determinism
#   The verdict of this entry point is the bench's own determinism check: BENCH_N repeats must produce
#   one canonical hash (§11.4.50). The hash covers the STABLE projection only — id, kind, class, route,
#   verdict, calls — because bytes/est_tokens are measured over a LIVE, MUTABLE working tree and are
#   therefore not deterministic by construction (measured 2026-12-06: three consecutive repeats of the
#   same query returned 190346 B / 191417 B / 192586 B while 89 files of this repository changed during
#   the run). Timing is excluded from the hash and reported separately, and the volume columns are
#   reported per repeat (summary.txt `volume:` line) but never asserted — see the harness's DETERMINISM
#   block for why pinning the input is not available for the CodeGraph/Lumen routes.
#
# Cross-references
#   §11.4.27  test-type breadth — this file is the `benchmarking` type's entry point
#   §11.4.275(D) deterministic benchmark: reduction computed only over both-correct answers, wrong
#             answers listed by id — the bench implements that and this wrapper only asserts its verdict
#   §11.4.289 LIVE vs GATE-LOGIC; the routes here are measured against the REAL repository, not a fixture
#   §11.4.3   SKIP-with-reason for an absent dependency
#   §11.4.50  determinism (N repeats, one canonical hash)
#   §11.4.201(7)(b) control needle: a results table with ZERO rows is a blind instrument, never a pass
#   §11.4.18  this documentation block; external guide: docs/testing/test_retrieval_benchmark.md
#   docs/notes/test-type-coverage.md     the recorded matrix this entry point keeps truthful
#   docs/qa/codegraph_lumen_2026-12-05/  the golden set + the previous measurement (lineage, not evidence)
#
# Classification: universal (§11.4.17) — no project literal in the logic; golden path, floors and budgets
# are consumer DATA via the environment.
set -uo pipefail

ROOT="${BENCH_TEST_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
BENCH="$ROOT/scripts/bench/retrieval_bench.py"
GOLDEN="${BENCH_GOLDEN:-$ROOT/docs/qa/codegraph_lumen_2026-12-05/golden_questions.json}"
N="${BENCH_N:-3}"
LT="${BENCH_LUMEN_TIMEOUT:-20}"
MIN_CG="${BENCH_MIN_CG_HITS:-3}"

if [ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ]; then
  sed -n '2,74p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
  exit 0
fi

skip() { echo "SKIP benchmarking $*"; echo "benchmarking: PASS=0 FAIL=0 SKIP=1"; exit 77; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

# ---- declared dependencies: absent means SKIP (§11.4.3), never PASS and never a product FAIL.
[ -f "$BENCH" ] || skip "benchmark harness missing: $BENCH"
[ -f "$GOLDEN" ] || skip "golden question set missing: $GOLDEN (a benchmark without declared ground truth measures nothing)"
command -v python3 >/dev/null 2>&1 || skip "python3 not installed"
command -v rg >/dev/null 2>&1 || skip "rg (ripgrep) not installed — the grep+read route cannot be measured"
command -v codegraph >/dev/null 2>&1 || skip "codegraph not installed — the structural route cannot be measured"
case "$N" in ''|*[!0-9]*) echo "CONFIG ERROR: BENCH_N must be a positive integer (got '$N')" >&2; exit 1 ;; esac
[ "$N" -ge 1 ] || { echo "CONFIG ERROR: BENCH_N must be >= 1" >&2; exit 1; }

TMPBASE="${TMPDIR:-/tmp}"
SB="$(mktemp -d "$TMPBASE/test-bench.XXXXXX")" || { echo "FAIL benchmark mktemp failed"; exit 1; }
case "$SB" in "$TMPBASE"/test-bench.*) ;; *) echo "scratch outside temp base: $SB" >&2; exit 1 ;; esac
FAILS=0
cleanup() {
  if [ "${FAILS:-0}" -eq 0 ] && [ -n "${SB:-}" ]; then
    if [ -r "$ROOT/scripts/lib/safe_rm.sh" ]; then
      SAFE_RM_ALLOWED_ROOTS="$TMPBASE" bash -c 'source "$1/scripts/lib/safe_rm.sh" && safe_rm_rf "$2"' _ "$ROOT" "$SB" >/dev/null 2>&1
    else
      rm -rf -- "${SB:?}"
    fi
  elif [ -n "${SB:-}" ]; then
    echo "# evidence kept for the failing run: $SB"
  fi
}
trap cleanup EXIT

OUT="$SB/out"
s=$(date +%s)
timeout -k 15 $(( N * 60 + 600 )) python3 "$BENCH" --project "$ROOT" --golden "$GOLDEN" \
  --out "$OUT" --n "$N" --lumen-timeout "$LT" >"$SB/bench.log" 2>&1
RC=$?
e=$(date +%s)

# ---- assertion 1: the harness reached a verdict at all.
if [ "$RC" -eq 0 ] || [ "$RC" -eq 1 ]; then
  echo "PASS benchmarking.bench_exit the harness reached a verdict (rc=$RC, ${N} repeat(s), $((e - s))s)"
else
  fail "benchmarking.bench_exit the harness could not complete (rc=$RC, $((e - s))s); tail of its log:"
  sed -n '1,15p' "$SB/bench.log" | sed 's/^/    /'
fi

# ---- assertion 2: determinism (§11.4.50) — the harness exits 0 only when every repeat's canonical hash
# is identical over the STABLE columns. The volume columns are reported next to it, never asserted: their
# input is the live tree, so asserting them would make the verdict a property of tree churn, not of the
# instrument (the measured root cause is in the harness's DETERMINISM block).
if [ "$RC" -eq 0 ]; then
  echo "PASS benchmarking.determinism $N repeat(s) produced one canonical hash over the stable columns (id,kind,class,route,verdict,calls): $(head -1 "$OUT/canonical.sha256" 2>/dev/null)"
  grep -m1 '^volume: ' "$OUT/summary.txt" 2>/dev/null | sed 's/^/# /'
else
  sed -n 's/^\(determinism:.*\)/# \1/p' "$OUT/summary.txt" 2>/dev/null | head -1
  grep -m1 '^volume: BLIND' "$OUT/summary.txt" 2>/dev/null | sed 's/^/# /'
  fail "benchmarking.determinism the $N repeat(s) DIVERGED over the stable columns, or the volume metric was blind — a non-deterministic measurement is not evidence"
fi

# ---- assertion 3: CONTROL NEEDLE (§11.4.201(7)(b)) — the table must really contain one row per declared
# question and route. A zero-row or truncated table is a blind instrument, never a pass.
QCOUNT="$(python3 -c 'import json,sys;print(len(json.load(open(sys.argv[1]))))' "$GOLDEN" 2>/dev/null || echo 0)"
ROWS=$(( $(wc -l < "$OUT/results.tsv" 2>/dev/null || echo 1) - 1 ))
if [ "${QCOUNT:-0}" -ge 1 ] && [ "$ROWS" -eq $(( QCOUNT * 3 )) ]; then
  echo "PASS benchmarking.table_complete the results table holds $ROWS row(s) = $QCOUNT question(s) x 3 route(s) (control needle)"
else
  fail "benchmarking.table_complete expected $(( QCOUNT * 3 )) result row(s) ($QCOUNT questions x 3 routes), got $ROWS — the instrument is blind or partial"
fi

agg() { awk -v r="$1" -v k="$2" '$1==r{for(i=1;i<=NF;i++){split($i,a,"="); if(a[1]==k){print a[2]; exit}}}' "$OUT/summary.txt" 2>/dev/null; }
grep_hits="$(agg grep hit)"; cg_hits="$(agg codegraph hit)"; lumen_rows="$(awk -F'\t' '$4=="lumen"' "$OUT/results.tsv" 2>/dev/null | wc -l | tr -d ' ')"
q_kind="$(awk -F'\t' 'NR>1 && $4=="grep"{n++} END{print n+0}' "$OUT/results.tsv" 2>/dev/null)"

# ---- assertion 4: the grep+read route must find the declared gold answer for EVERY question. This is the
# ground-truth anchor: if it drops, the golden has gone stale (a renamed file) or the route broke — both
# are real signals that must be fixed in the same change that caused them, never silently tolerated.
if [ "$grep_hits" = "$q_kind" ] && [ "$q_kind" -gt 0 ]; then
  echo "PASS benchmarking.grep_ground_truth grep+read found the gold answer on all $q_kind question(s)"
else
  fail "benchmarking.grep_ground_truth grep+read hit $grep_hits of $q_kind question(s) — the golden is stale (a gold path moved) or the route regressed; update the golden in the same change that moved the file"
fi

# ---- assertion 5: the structural route must remain alive above a declared floor (measured baseline 4 of
# 7; two questions deliberately target `.sh` files the CodeGraph index does not cover, which is the
# documented limitation, not a regression).
if [ "${cg_hits:-0}" -ge "$MIN_CG" ]; then
  echo "PASS benchmarking.codegraph_floor CodeGraph answered $cg_hits question(s) (floor $MIN_CG)"
else
  fail "benchmarking.codegraph_floor CodeGraph answered $cg_hits question(s), below the floor of $MIN_CG (index missing or stale?)"
fi

# ---- assertion 6: the Lumen route is REPORTED, never silently dropped. Its verdict may be BLOCKED (an
# honest "could not measure"); what may not happen is the route vanishing from the table.
if [ "$lumen_rows" -eq "$QCOUNT" ] && [ "$QCOUNT" -gt 0 ]; then
  echo "PASS benchmarking.lumen_reported the Lumen route reported a verdict for all $QCOUNT question(s) (blocked=$(awk -F'\t' '$4=="lumen" && $5=="BLOCKED"' "$OUT/results.tsv" | wc -l | tr -d ' ') — BLOCKED is a reported non-measurement, never a miss)"
else
  fail "benchmarking.lumen_reported the Lumen route reported $lumen_rows of $QCOUNT question(s) — a route may not silently disappear from the measurement"
fi

# ---- the aggregates, quoted so the verdict carries its numbers (§11.4.262).
echo "# aggregates (from $GOLDEN, n=$N, lumen budget ${LT}s):"
grep -E '^(grep|codegraph|lumen)[[:space:]]' "$OUT/summary.txt" 2>/dev/null | sed 's/^/#   /'

echo "benchmarking: PASS=$(( 6 - FAILS )) FAIL=$FAILS"
[ "$FAILS" -eq 0 ]
