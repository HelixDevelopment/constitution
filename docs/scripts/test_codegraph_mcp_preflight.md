# test_codegraph_mcp_preflight — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:18:00Z |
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

Source: `constitution/scripts/codegraph/tests/test_codegraph_mcp_preflight.sh` (240 lines).
Tests under test: [`codegraph_mcp_preflight`](../codegraph_mcp_preflight.md).

## Overview

Proves the preflight PASSes a correct wiring and FAILs each wiring defect **with the specific reason**.
From the header:

| Fixture | Expectation |
| --- | --- |
| F1 correct `.mcp.json` | exit 0; P1/P2/P4/P5/P6 PASS |
| F2 stock `codegraph` command | P1 FAIL |
| F3 no codegraph server | P1 FAIL |
| … | (one fixture per check) |

## Prerequisites

- `bash`, `jq`, `python3`; the preflight and the launch-target classifier as siblings.

## Usage

```sh
bash scripts/codegraph/tests/test_codegraph_mcp_preflight.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every fixture matched, including the reason code |
| `1` | at least one disagreed |

**Asserting the reason, not just the exit code, is the contract.** A preflight that fails everything
for one generic reason (`P1 FAIL`) would satisfy an exit-code-only suite while its other checks were
dead. Naming P1/P2/P3/P5/P6/P7 per fixture is what keeps each check individually falsifiable.

## Edge cases

- **F15 is the over-correction guard**: a mention-only entry must PASS. Without it, a classifier
  tightened to catch one more stock shape starts refusing legitimate entries, and the preflight
  becomes the obstruction it was written to prevent.
- A malformed `.mcp.json` must FAIL with the parse reason, not crash. A crashing preflight reads as
  "nothing found" wherever the caller only checks for non-zero.
- The suite runs on fixtures in `$TMPDIR`; it never reads the operator's real `.mcp.json`, whose
  contents would make the result depend on the host.

## Internal behaviour

Per fixture: write a `.mcp.json` into a temp dir, run the preflight, capture the check line(s), compare
verdict and reason → report per fixture.

## Related scripts

- [`codegraph_mcp_preflight`](../codegraph_mcp_preflight.md) — the preflight.
- [`test_codegraph_mcp_preflight_mutations`](test_codegraph_mcp_preflight_mutations.md) — the
  falsifiability proof (Y1-Y12).
- [`test_codegraph_launch_class`](test_codegraph_launch_class.md) — the classifier's own tests.

## Last verified date

2026-12-05 — the whole file's header fixture list read at this revision. Not executed.
