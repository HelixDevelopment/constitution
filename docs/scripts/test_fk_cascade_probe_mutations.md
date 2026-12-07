# test_fk_cascade_probe_mutations — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:42:00Z |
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

Source: `constitution/scripts/codegraph/tests/test_fk_cascade_probe_mutations.sh` (180 lines).
Tests under test: [`test_fk_cascade_probe`](test_fk_cascade_probe.md).

## Overview

The paired §1.1 mutation harness for the FK-cascade hazard probe: "prove
`test_fk_cascade_probe.py` is load-bearing, not decoration (§1.1 / §11.4.115(F)): the GOLDEN tool
passes the suite; each MUTANT (one exactly-once edit of a COPY of the tool that breaks a real
behaviour — static rules, …) [must be killed]".

## Prerequisites

- `bash`, `python3`.

## Usage

```sh
bash scripts/codegraph/tests/test_fk_cascade_probe_mutations.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | golden passes and every mutant is killed |
| non-zero | the golden failed, or a mutant survived |

**Both halves are the contract.** Running only the mutants would not establish that the unmutated tool
passes — an always-failing tool kills every mutant and proves nothing.

## Edge cases

- The golden run must precede the mutants in the same invocation, so a broken tool cannot be reported
  as a perfect mutation score.
- Each mutant edits the patch copy **exactly once**; a non-unique anchor is a harness refusal, not a
  kill.
- Mutants must break **rules** (verdict logic, shape detection), not syntax: a module that fails to
  import fails every case for the wrong reason.
- Because the probe's verdicts are three-valued, at least one mutant must collapse the third state
  into `SAFE` — otherwise `CANNOT_EVALUATE` remains untested by mutation even though a case asserts it.

## Internal behaviour

Run the golden tool against the suite, require PASS → for each mutant: copy, apply, run, require FAIL,
record → summary.

## Related scripts

- [`test_fk_cascade_probe`](test_fk_cascade_probe.md) — the oracle.
- [`stub_probe_tool`](stub_probe_tool.md) — the unit-level stub (a different scope: branches, not
  verdicts).
- [`test_unit_safe`](test_unit_safe.md) — where `CANNOT_EVALUATE` is acted on.

## Last verified date

2026-12-05 — the whole file's header purpose read at this revision. Not executed.
