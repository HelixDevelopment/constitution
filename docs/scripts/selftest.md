# selftest.sh — guide

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T01:07:52Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Script: `scripts/pr/selftest.sh`. Companion: [`selftest_mutations.sh`](selftest_mutations.md). Engine guide:
[`pr_deliver.md`](pr_deliver.md), manual: `docs/manuals/pr_delivery_engine_manual.md`, task guide:
`docs/guides/pr_delivery_task_guide.md`.

## Overview

Runs every test suite of the pull-request delivery engine and prints one summary line per suite plus a total.
It is the single command a consumer wires into its pre-build sweep, so the engine's whole evidence base is one
exit status away.

## Prerequisites

`bash >= 4`, `git`, `python3` (the replay shims are Python), and the coreutils the suites use. **No network and
no credentials**: the provider command lines are replay shims driven by JSON scenarios, and the "provider
repository" is a local bare repository reached through a `url.<path>.insteadOf` rewrite.

## Usage examples

```console
$ bash scripts/pr/selftest.sh
suite config       43 passed, 0 failed
suite preflight    77 passed, 0 failed
suite lifecycle    76 passed, 0 failed
suite recovery     45 passed, 0 failed
suite edge_cases   38 passed, 0 failed
suite independence 44 passed, 0 failed
TOTAL: 323 passed, 0 failed
RESULT: PASS
```

```console
$ bash scripts/pr/selftest.sh --suite preflight     # one suite
$ bash scripts/pr/selftest.sh --quiet               # totals only
$ bash scripts/pr/selftest.sh --help                # the in-source block
```

## Edge cases

* An unknown `--suite` value exits `2` and names the value.
* A missing suite file is counted as one failure and named on the `FAILED SUITES:` line, so a deleted suite can
  never be mistaken for a pass.
* A suite that crashes before printing its summary is reported with `0 passed, 1 failed` — an unreadable result
  is never read as a pass (§11.4.201(6)).
* `--quiet` does not re-run anything: each suite runs exactly ONCE, its output is captured once and then both
  printed and parsed. Running a suite twice (once to display, once to parse) doubled the wall clock and
  re-ran stateful cases for no gain.

## Internal behaviour

Each suite is an independent `tests/pr/test_pr_*.sh` that sources `tests/pr/lib.sh`, builds its own `mktemp`
sandbox under `$TMPDIR`, and removes it through its own `EXIT` trap (the trap deletes only a `prtest.??????`
child of `$TMPDIR`). `scripts/pr/selftest.sh` never changes repository state and never creates a branch, commit,
push or pull request.

## Related scripts

* [`selftest_mutations.sh`](selftest_mutations.md) — the paired mutation test (§1.1) of the same engine.
* [`pr_deliver.md`](pr_deliver.md) — the engine under test and its contract.
* [`steps.md`](steps.md) / [`preflight.md`](preflight.md) — the code the lifecycle and preflight suites exercise.
* `tests/forge/test_*.sh` — the same harness shape, applied to the release tool.

## Last verified

2026-12-04 — 323 assertions, 0 failures.
