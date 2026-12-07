# selftest_mutations.sh — guide

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T01:11:01Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [The cases](#the-cases)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Script: `scripts/pr/selftest_mutations.sh`. Case file: `tests/pr/test_pr_mutations.sh`. Companion:
[`selftest.sh`](selftest.md). Engine guide: [`pr_deliver.md`](pr_deliver.md), manual:
`docs/manuals/pr_delivery_engine_manual.md`.

## Overview

The paired mutation test (section 1.1) of the delivery engine. Each case runs the engine **twice against the
same replay fixture**: once as the real engine (which must refuse) and once as a MUTANT copy in which exactly
one load-bearing assertion has been removed (which must then do the wrong thing). A mutation the engine
survives proves the assertion was decoration; a killed mutant proves it was load-bearing.

## Prerequisites

The same as `scripts/pr/selftest.sh`: `bash >= 4`, `git`, `python3`, no network, no credentials. Mutants are
built as throwaway copies under `$TMPDIR`.

## Usage examples

```console
$ bash scripts/pr/selftest_mutations.sh
test_pr_mutations: 36 passed, 0 failed
RESULT: PASS (every mutant was killed)
```

```console
$ bash scripts/pr/selftest_mutations.sh --quiet
$ bash scripts/pr/selftest_mutations.sh --help
```

## The cases

| Case | Assertion removed from the mutant | Proves |
| --- | --- | --- |
| M1 | `create` no longer runs preflight | preflight gates the flow **before anything is created** |
| M2 | the GO record **and** the review quorum are dropped from `merge` | a merge requires a verified independent review |
| M3 | the read-back of the posted review is dropped | a review's exit status is not proof that it landed |
| M4 | `--match-head-commit` is dropped from the merge | the merge is pinned to the reviewed head |
| M5 | the parity proof before retirement is dropped | a branch is never retired with parity unproven |
| M6 | the created pull request's head is not read back | `create` does not believe its own report |
| M7 | an uninventoried reason code is emitted | the reason vocabulary is closed and checked statically |
| M9 | the `reviewer_is_author` independence check is dropped from `review` | a review by the pull request's own author is refused, never recorded as independent |
| M10 | `merge` counts every PASS verdict instead of the independent ones | a self-review never satisfies the merge quorum |
| M11 | the `--dry-run` guard is dropped from `review` | a dry run shows the payload and posts nothing |
| M8 | — (no mutant: a CONTROL NEEDLE) | the fixture really is being read: a value only the replay scenario carries reaches the output |

Eleven mutants across 36 assertions. M8 is deliberately not a mutation: without it, a suite in which the
fixtures silently stopped answering would look like a suite in which every mutant was killed.

## Edge cases

* A mutant that does not compile is a **harness error**, reported as such and never counted as a kill: a broken
  mutant proves nothing. `mutate()` runs `bash -n` over the whole mutant and aborts loudly.
* A mutation whose target text no longer exists aborts with the target quoted, so a refactor cannot silently
  turn a case into a no-op.
* Exit `1` (with `RESULT: FAIL`) means a mutant **survived**: the assertion it targets is not load-bearing and
  must be strengthened or the case retired.

## Internal behaviour

`mutate NAME PATCH` copies `scripts/pr`, applies one `(relpath, old, new)` replacement (or a list of them),
validates the mutant with `bash -n`, and prints the mutant's entry point. The case then runs the same fixture
through `pt_run` with `PT_UNDER_TEST` pointing at the mutant. Nothing outside `$TMPDIR` is touched.

## Related scripts

* [`selftest.sh`](selftest.md) — the honest-path suites.
* [`pr_deliver.md`](pr_deliver.md) — the engine under test.
* [`steps.md`](steps.md) — the state machine M1–M6 target.
* `scripts/gates/*_mutation_test.sh` — the same discipline applied to the repository's gates.

## Last verified

2026-12-04 — 24 assertions, 0 failures, every mutant killed.
