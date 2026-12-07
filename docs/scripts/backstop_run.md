# backstop_run.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

`backstop_run.py` is the **full backstop lane**: it runs every gate named in `--manifest` with **no caching**
and **no `--affected` narrowing**, producing a fresh `verdicts/v1` document — the document
`backstop_compare.py --full` consumes.

"No cache" is a structural property here, not a flag: every result's `source` is always `"RUN"`, because this
code path never reads `verdict_cache.py` at all.

**Honest gap, stated by the tool itself:** this subcommand is *not* exercised end to end by the RED test.
`fixtures/backstop/README.md`'s "What this RED test does NOT cover" section says so plainly — the run
subcommand's actual full-corpus execution composes `gate_runner.sh` plus a real gate/mutation corpus, neither
constructed by the fixture-driven test. The file is genuinely functional; it is just not
RED-fixture-verified end to end, and reading "the backstop suite is green" as "the backstop run works" would
be exactly the inference the tool warns against.

Plan.md T-C10; tasks.md T077; FR-006, FR-022, SC-003.

## Prerequisites

- `python3`, a `--manifest` naming the gates, an optional `--config`.
- `scripts/fastcycle/host/host_guard.sh` if present — used to decide parallelism (see below).

## Usage examples

```bash
python3 scripts/fastcycle/gates/lib/backstop_run.py \
  --config fastcycle.yaml --manifest gates.json --no-cache --out full-verdicts.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every gate PASS. |
| `1` | At least one gate FAIL — a finding. |
| `2` | Usage/config error: missing `--config`, unreadable or malformed `--manifest`. |
| `4` | `BLIND` — `--manifest` names zero gates, or at least one gate could not be executed. |

When it **composes** `gate_runner.sh`, that tool's exit code is adopted **unchanged**
(`0`/`1`/`2`/`4` per `gate_runner_order.py`'s table). The rationale is §11.4.240: the composer must not
re-interpret the verifier's verdict.

`4` for "zero gates" matters: an empty manifest produces a full lane that trivially agrees with the fast lane,
so the drift comparison would pass while nothing ran.

## Internal behaviour

- **Parallelism is decided by `host_guard.sh`, and the default is serial.** When the guard is missing, cannot
  run, or prints no parseable `N=` line, the tool returns a "serialising (safest default)" note and runs one
  gate at a time. That is a deliberate conservative default (§11.4.201(4)) — a full lane is the expensive lane,
  and guessing a parallelism the host cannot support converts a slow run into a host-safety incident (§12).
- **`--determinism-check` is deliberately not offered.** Gate runs are not byte-for-byte reproducible, so a
  determinism flag here could never genuinely pass for a real corpus; offering one would be a bluff. C-003
  determinism is enforced on `compare` and `freshness-queue` instead, which are pure functions of fixed input
  files.
- Results keep `duration_ms`, so the full lane's cost is measurable rather than asserted.

## Edge cases

- **`--manifest` with one gate** is legal; the drift comparison is then one-vs-one.
- **A gate script that exits with a code outside the vocabulary** is treated as an execution failure (`4`), not
  as a PASS.
- **`--no-cache` is accepted but redundant** — there is no cached path to disable.
- **A host under heavy load** yields serial execution with the reason recorded in the output, not a silent
  slowdown.

## Related scripts

- `backstop_compare.py` — compares this lane's output against the fast lane's.
- `backstop_freshness.py` — the queue that says which guards need this lane at all.
- `scripts/fastcycle/gates/gate_runner.sh` — the composed runner whose exit code is adopted unchanged.
