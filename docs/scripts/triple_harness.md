# triple_harness.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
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

`triple_harness.sh` is the **self-validation triple runner** (spec 004, C-005, FR-022, SC-003). It runs a tool
over three fixture classes — golden-good, golden-bad (plus extra per-failure-class variants) and
negative-control — and emits one JSON verdict line per fixture.

It is POSIX `sh` (shebang `#!/bin/sh`), unlike most of the fastcycle library. Its stated role in tasks.md
(T007/T008/T010) is *shared C-001..C-007 machinery* — code that **exercises and checks other tools'**
conformance, not a contract tool whose own output C-002 governs.

## Prerequisites

- POSIX `sh`, `awk`.
- A `<fixtures>/` directory containing `golden-good/input`, `golden-bad/input` + `golden-bad/expected`, and
  `negative-control/input`; optional extra classes as `golden-bad-*/input` + `golden-bad-*/expected`
  (C-005: one golden-bad per failure class).
- The tool under test, passed as `--tool <exe>`.

## Usage examples

```bash
sh scripts/fastcycle/tests/lib/triple_harness.sh --tool ./gates/verdict_cache.py --fixtures fixtures/verdict_cache
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every fixture's verdict matched its expected class. |
| `1` | At least one fixture diverged (emitted by the awk contract check and the per-fixture comparison). |
| `2` | Setup/harness error: a missing `golden-bad/*/input`, missing `expected` file, a tool error (a code other than 0 or 1), or a `HUP`/`INT`/`TERM` signal (the trap kills the tool's process group, reaps jobs, then `exit 2`). |

Note the contract detail that surprises callers: **a tool exiting with anything other than 0 or 1 is a
*harness* error (`2`), not a fixture verdict**. That is deliberate — C-001 reserves codes `2`/`3`/`4` for
usage, self-test and BLIND, none of which are a normal result, so the harness refuses to score them.

## Internal behaviour

- **Output is one JSON verdict line per fixture**, with fields
  `{"actual":N,"class":"..","expected":"0|1","fixture":"..","ok":bool}`.
- **It is explicitly NOT a C-002 canonical document, and the header argues the exemption at length.** C-002's
  canonical-JSON-with-`schema`-and-`body_hash` requirement binds *tools that implement one of the 12 named
  contracts*; this file is absent from both the contract "Tool map" table and the "no contract yet" list. Its
  per-fixture line is an ephemeral in-process self-test verdict, never persisted to `qa-results/`, never cited
  by an `EvidencePath`, and never given a `schema: <tool>/vN` of its own. The header also notes the RED test
  (`tests/test_triple_harness_red.sh`, "Exact JSON contract") locks in *this exact shape* — bare-int `actual`,
  quoted-string `expected`, no schema/body_hash — as byte-for-byte correct, so widening it to full C-002 shape
  would break that test.
- **`golden-bad/*/expected` is REQUIRED** and holds strings the tool's stdout must contain: the tool must
  **name** the offending record, not merely exit non-zero.
- **`golden-good/expected` is OPTIONAL**: when present it is the **exact stdout body** the tool must print
  (trailing newlines ignored; present-but-empty means the body must be empty); absent means an rc-only check.
- **Process-group discipline**: the tool runs in its own group so a signal to the harness does not leave
  orphans; `kill_group` + `reap_jobs` run in the trap.

## Edge cases

- **The awk check `exit 1`** occurs when a required `expected` string was not found in the tool's stdout,
  so a tool that passes by exit code but prints nothing still fails.
- **A tool that exits `2`** (e.g. a legitimate BLIND) is a harness error here; the harness has no BLIND class,
  which is an honest limitation of the triple shape rather than an oversight.
- **`golden-good/expected` present but empty** asserts empty stdout — an easy way to accidentally fail a tool
  that prints a harmless summary line.
- **Not covered:** repeated runs for determinism (§11.4.50) and C-002 document shape are both out of scope.

## Related scripts

- `golden_triplet_fixture.sh` — a differently-shaped fixture library built on the **real** harness and golden
  test; deliberately not this file.
- `test_dispatch_stamp.sh` — a suite that ruled this harness out as a drop-in because it invokes tools by
  CLI-arg and hardcodes golden-bad at exit `1`, while that hook is stdin-JSON with exit `0`/`2`.
- `scripts/fastcycle/lib/fc_common.py` — the canonical emit path this harness deliberately does not use.
