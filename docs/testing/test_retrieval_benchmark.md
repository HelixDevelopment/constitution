# test_retrieval_benchmark.sh — the `benchmarking` test-type entry point

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T23:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What it asserts](#what-it-asserts)
- [Measured baseline (2026-12-05, this checkout)](#measured-baseline-2026-12-05-this-checkout)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)
- [Last verified](#last-verified)

## Overview

`tests/bench/test_retrieval_benchmark.sh` is the `§11.4.27` **benchmarking** test-type entry point
(manifest row `sh entry heavy bash` — heavy because a full run is minutes, not seconds).

It is a thin, asserting wrapper around the repository's real benchmark harness,
`scripts/bench/retrieval_bench.py`, which measures three code-retrieval routes on a fixed question set:

| route | what it does | what it reports |
|---|---|---|
| `grep` | one `rg` call + one capped read of the top hit (what an agent really does) | calls, bytes, est. tokens, HIT/MISS |
| `codegraph` | one `codegraph query --json` call on the real index | calls, bytes, est. tokens, HIT/MISS/EMPTY |
| `lumen` | one `lumen search --summary` call on the semantic index | calls, bytes, HIT/MISS/BLOCKED |

The question set is the golden file that was ALREADY in tree:
`docs/qa/codegraph_lumen_2026-12-05/golden_questions.json` — 7 questions (4 structural, 3 semantic), each
declaring `q` (semantic route), `grep` (regex route), `cg` (symbol terms) and `gold` (the ground-truth
paths) BEFORE any route runs (§11.4.6). This entry point adds no questions and weakens none.

## Prerequisites

- `python3`, `rg`, and the `codegraph` binary — an absent one is **SKIP 77** with the reason (§11.4.3),
  never a FAIL and never a PASS.
- The golden file (`BENCH_GOLDEN`) must exist; a missing golden is also SKIP 77 — "a benchmark without
  declared ground truth measures nothing".
- `lumen` is OPTIONAL. When it cannot answer inside the per-query budget the route is recorded `BLOCKED`
  with the reason and remains in the table. Measured on this host: a real semantic index answers correctly
  but takes 20–84 s per query on a loaded 64-CPU box, so the route is `BLOCKED` at any sane budget.

## Usage

```bash
bash tests/bench/test_retrieval_benchmark.sh          # 0 PASS | 1 FAIL | 77 SKIP
bash tests/bench/test_retrieval_benchmark.sh --help

# knobs (all optional, all consumer DATA):
BENCH_N=3                 # determinism repeats (§11.4.50)
BENCH_LUMEN_TIMEOUT=20    # per-query Lumen budget, seconds
BENCH_MIN_CG_HITS=3       # CodeGraph regression floor (measured baseline 4)
BENCH_GOLDEN=/path/golden.json
BENCH_TEST_ROOT=/path/to/checkout
```

Fast smoke run (1 repeat, 1 s Lumen budget ≈ 18 s total):

```bash
BENCH_N=1 BENCH_LUMEN_TIMEOUT=1 bash tests/bench/test_retrieval_benchmark.sh
```

## What it asserts

1. `benchmarking.bench_exit` — the harness reached a verdict (rc 0 or 1); a crash or usage error is a FAIL.
2. `benchmarking.determinism` — `BENCH_N` repeats produced ONE canonical hash. A divergent run means the
   numbers are not evidence, so the entry point fails with it.
3. `benchmarking.table_complete` — **control needle** (§11.4.201(7)(b)): the results table holds exactly
   `questions × 3` rows. A zero-row or truncated table is a blind instrument, never a pass.
4. `benchmarking.grep_ground_truth` — the grep+read route found the declared gold answer for EVERY question.
   If this drops, either a gold path moved (the golden is stale) or the route regressed; the fix belongs in
   the same change that caused it.
5. `benchmarking.codegraph_floor` — CodeGraph answered at least `BENCH_MIN_CG_HITS` questions. Two of the 7
   questions deliberately target `.sh` files that the CodeGraph index does not cover, which is the
   documented limitation, not a regression — hence a floor below 7 rather than an exact count.
6. `benchmarking.lumen_reported` — the Lumen route reported a verdict for every question. `BLOCKED` is a
   reported non-measurement; silently dropping the route is not allowed.

The aggregates are echoed with the verdict so the claim carries its numbers (§11.4.262).

## Measured baseline (2026-12-05, this checkout)

```text
grep       questions=7 calls=14 bytes=5898512 est_tokens=1474628 hit=7 miss=0 empty=0 error=0 blocked=0
codegraph  questions=7 calls=7  bytes=28550   est_tokens=7137    hit=4 miss=2 empty=1 error=0 blocked=0
lumen      questions=7 calls=7  bytes=0       est_tokens=0       hit=0 miss=0 empty=0 error=0 blocked=7
```

Reading it honestly: grep+read answers 7/7 at ≈1.47 M estimated tokens; CodeGraph answers 4/7 at ≈7.1 k
estimated tokens and is structurally blind to `.sh`; Lumen produced NO measurement on this host (7 ×
BLOCKED), which is "could not measure", never "the route is useless" and never a miss.

## Edge cases

- **Out-dir placement** — the wrapper always writes into its own `mktemp -d` scratch. Never point the
  harness's `--out` inside the measured tree: the bench would match the results it just wrote (measured
  2026-12-05: grep bytes inflated 1.43 MB → 1.60 MB across repeats), i.e. observer contamination
  (§11.4.201(10)).
- **Evidence on failure** — the scratch is kept when an assertion fails and its path is printed; it holds
  `results.tsv`, `summary.txt`, `canonical.sha256` and the raw bytes of every route answer.
- **Concurrency** — the determinism check compares verdicts, calls and bytes; an edit to the tree during a
  run can legitimately change grep bytes between repeats. Run it on a quiescent tree.
- **A moved gold file** — the golden must travel with the refactor that moves it; otherwise assertion 4
  fails, which is the intended signal (§11.4.243 characterization discipline).

## Internal behaviour

A single `timeout`-bounded `python3 scripts/bench/retrieval_bench.py` invocation, then assertions parsed
from `summary.txt` (`agg` reads `key=value` for a route) and `results.tsv`. No mutation of the harness, no
re-implementation of its measurement, no threshold that duplicates what the harness already decides.

## Related

- `scripts/bench/retrieval_bench.py` (the measured harness, §11.4.275(D)/§11.4.274)
- `docs/qa/codegraph_lumen_2026-12-05/{README,MEASUREMENTS,APPLY}.md` (the original measurement and how the
  instrument was fixed three times before it was trustworthy)
- `docs/guides/TIERED_CODE_RETRIEVAL_POLICY.md` (the policy the measurement informs)
- `tests/test_type_coverage.sh` + `docs/notes/test-type-coverage.md` (the machine-checked §11.4.27 matrix)
- `docs/mission/v74/P4_test_gaps.md` (the measurement that found the type unregistered)

## Last verified

2026-12-05 — `BENCH_N=1 BENCH_LUMEN_TIMEOUT=1` → exit 0, 18 s, 6/6 assertions PASS; the registered heavy
run (`BENCH_N=3`, default Lumen budget) is recorded in `docs/mission/v74/P4_test_gaps.md` §3.
