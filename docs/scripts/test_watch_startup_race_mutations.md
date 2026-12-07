# test_watch_startup_race_mutations — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T12:27:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/test_watch_startup_race_mutations.sh` (79 lines).
Tests under test: [`test_watch_startup_race`](test_watch_startup_race.md).

## Overview

The paired §1.1 mutation proof for the `index_watch.py` cold-start-grace fix: "Golden must PASS; each
mutant must be KILLED (`test_watch_startup_race.py` must exit non-zero against it) — otherwise the
RED-test is a **tautology** that only agrees with the code it was written against (§11.4.115(F))."

That sentence is the reason this file exists at all: a RED test written against a bug, then kept as the
GREEN proof, is a test of the fix's own shape rather than of the behaviour.

## Prerequisites

- `bash`, `python3`; the watcher and the race test.

## Usage

```sh
bash scripts/codegraph/tests/test_watch_startup_race_mutations.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | golden passes (with `set -euo pipefail`) and every mutant is killed |
| non-zero | the golden failed, or a survivor |

## Edge cases

- `set -euo pipefail` is on: a mutant application failure aborts the run rather than continuing with an
  unmutated tree, which would otherwise be scored as a kill.
- Mutants remove the **grace** (the fix), not the surrounding logging: a mutant that makes the module
  unimportable produces a false kill.
- The killed signal must be the race test's own non-zero exit, not a harness error; the harness must
  distinguish "the test failed" from "the test could not run".
- The test is timing-bounded, so the mutation run needs the same bound — otherwise a mutant that hangs
  looks like a kill after the timeout.

## Internal behaviour

Run the golden watcher test, require PASS → for each mutant: copy the watcher, apply, run the race
test, require non-zero, record → summary.

## Related scripts

- [`test_watch_startup_race`](test_watch_startup_race.md) — the oracle.
- [`index_watch`](../index_watch.md) — the watcher under mutation.
- [`test_fk_cascade_probe_mutations`](test_fk_cascade_probe_mutations.md) — the same
  golden-then-mutants shape.

## Last verified date

2026-12-05 — the whole file (79 lines) header read at this revision. Not executed.
