# test_benchmarking_mutations.sh — the paired §1.1 mutation proof for the `benchmarking` type

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What it proves](#what-it-proves)
- [Measured baseline](#measured-baseline)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)
- [Last verified](#last-verified)

## Overview

`docs/notes/test-type-coverage.md` records the `benchmarking` test type as COVERED on the strength of
`tests/bench/test_retrieval_benchmark.sh`. A row count and a green run do not prove that suite can fail,
and `tests/test_type_coverage.sh` refuses a COVERED claim with no proof artefact (§11.4.27 + §1.1). This
file supplies the proof, in two independent halves:

- **ground truth** — the entry point must FAIL when the declared gold answer is stale (the mutation is in
  the golden DATA, never in the suite's assertions, which run byte-for-byte as registered);
- **determinism** — the harness's repeat comparison must FAIL when a route's answer changes between
  repeats, and must NOT fail when only the *reported* volume columns move (the live-tree churn that used
  to make this suite flake, §11.4.50 + §11.4.248).

The second half is why this file also serves as the regression test for the 2026-12-06 determinism fix.

## Prerequisites

- `bash >= 4`, `python3`, `rg`, `codegraph` — an absent `python3` makes the mutation impossible and the
  file SKIPs at 77 with a reason (§11.4.3: a SKIP is never a PASS).
- The registered entry point (`tests/bench/test_retrieval_benchmark.sh`), the harness
  (`scripts/bench/retrieval_bench.py`) and the in-tree golden set
  (`docs/qa/codegraph_lumen_2026-12-05/golden_questions.json`) must all exist; each is a hard `die` at
  setup, because a mutation of a missing subject proves nothing.
- `lumen` is NOT required: the determinism cases pass `--lumen-bin ''`, which the harness records as
  `BLOCKED` with `calls=0` in zero seconds.

## Usage

```bash
bash tests/bench/test_benchmarking_mutations.sh          # 0 all cases held | 1 a case failed | 77 SKIP
bash tests/bench/test_benchmarking_mutations.sh --help    # the in-source documentation block

# knobs (consumer DATA):
BENCH_MUTATIONS_ROOT=/path/to/checkout   # repo-root override
BENCH_MUTATIONS_N=1                      # repeats for the two golden runs
BENCH_MUTATIONS_LUMEN_TIMEOUT=1          # per-query Lumen budget for the two golden runs
```

## What it proves

| case | injection | required outcome |
| --- | --- | --- |
| `benchmarking.control` | none — the real golden, real settings | exit 0 (a mutation result means nothing without a green baseline, §11.4.201(1)) |
| `benchmarking.mutation_applied` | the first question's `gold` replaced by a path that does not exist | the mutated file differs **and** the needle is absent from the repository (negative control) |
| `benchmarking.mutation_killed` | the mutated golden | non-zero exit **and** a `FAIL benchmarking.grep_ground_truth` line |
| `benchmarking.determinism_control` | `--codegraph-bin` stub with a CONSTANT answer, `--n 2` | exit 0 and `determinism: IDENTICAL` |
| `benchmarking.determinism_killed` | the same stub alternating its answer at the repeat boundary | exit 1 and `determinism: DIVERGED` |
| `benchmarking.volume_not_asserted` | the same verdicts, a different byte length per repeat | exit 0, `determinism: IDENTICAL` **and** `volume: VOLATILE` |

The determinism cases drive `scripts/bench/retrieval_bench.py` DIRECTLY, because the registered entry
point exposes no `--codegraph-bin` seam. The harness is the real, unmodified script the entry point
drives; the injection is in the harness's own documented binary seam, and what varies is the ANSWER a
route gives, never an assertion. `--no-read` and `--lumen-bin ''` remove the routes that are not under
test from the comparison, which is what keeps all three cases at a few seconds.

`benchmarking.volume_not_asserted` reads `DIVERGED` (exit 1) on the pre-fix harness, whose canonical hash
included `bytes`; it is therefore the RED-first record for the fix, not merely a passing test.

## Measured baseline

```text
2026-12-06, this checkout, default knobs (BENCH_MUTATIONS_N=1, BENCH_MUTATIONS_LUMEN_TIMEOUT=1):
benchmarking-mutations: PASS=6 FAIL=0            # 43.8 s wall (32 s of it the two golden runs)
```

The suite is registered `default` tier with an `override:` note recording that measurement, so the
default full-suite run executes the `benchmarking` type instead of skipping both of its rows as heavy.

## Edge cases

- **The subject SKIPs** (exit 77: an absent declared dependency) → this file SKIPs at 77 too, with the
  reason. A SKIP is never converted into a PASS.
- **The mutation anchor moves** — if the first golden question loses its `gold` key, `mutation_applied`
  FAILs and says to re-anchor the mutation rather than delete the case. Deleting a mutation case to get
  green is the bluff this file exists to prevent.
- **The stub is not a measurement** — it stands in for ONE route inside a mutation case only. No live
  claim in this repository may cite it (§11.4.289: a stand-in may never be the source of a live verdict).
- **Scratch** — everything is written under one `mktemp -d` and removed through `scripts/lib/safe_rm.sh`
  (§11.4.287); the repository is read-only for this file.
- **Determinism of the file itself** — the decision reads exit statuses and assertion labels, never a
  timing or a byte count, so host load cannot change the verdict.

## Internal behaviour

Two invocations of the registered entry point (control, then the mutated golden) with `BENCH_N` and
`BENCH_LUMEN_TIMEOUT` overridden, then three direct harness invocations over a 2-question subset of the
same golden set with an injected `codegraph` stub. Every case asserts on exit status plus a specific
output line; nothing is parsed out of a number.

## Related

- `tests/bench/test_retrieval_benchmark.sh` — the registered `benchmarking` entry point this file mutates
- `scripts/bench/retrieval_bench.py` — the harness (its `DETERMINISM` block states the column split)
- `docs/scripts/retrieval_bench.md` — the harness's §11.4.18 guide
- `docs/testing/test_retrieval_benchmark.md` — the entry point's guide
- `docs/notes/test-type-coverage.md` — the recorded matrix whose COVERED claim names this file
- `tests/test_type_coverage.sh` — the gate that refuses an unproven COVERED claim

## Last verified

2026-12-06 — `bash tests/bench/test_benchmarking_mutations.sh` → `PASS=6 FAIL=0`, 43.8 s, on this
checkout; the `benchmarking.volume_not_asserted` case was confirmed RED (exit 1, `DIVERGED`) against a
copy of the harness with the pre-fix canonical projection restored.
