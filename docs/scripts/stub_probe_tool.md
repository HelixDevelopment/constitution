# fixtures/stub_probe_tool — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:04:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why `CANNOT_EVALUATE` is a first-class verdict](#why-cannot_evaluate-is-a-first-class-verdict)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/fixtures/stub_probe_tool.sh` (7 lines).
Used by: [`test_unit_safe`](test_unit_safe.md).

## Overview

A **unit-test stub only** (§11.4.27) standing in for `fk_cascade_probe.py`. It prints one JSON verdict
chosen by `STUB_PROBE_RC`:

| `STUB_PROBE_RC` | Verdict |
| --- | --- |
| `0` (and anything not 0/1) | `SAFE` |
| `1` | `HAZARD` |
| other non-`0`/`1` | `CANNOT_EVALUATE` |

It appends its argv to `$STUB_CALL_LOG` when set.

## Prerequisites

- `sh`.

## Usage

Set by the test: `STUB_PROBE_RC` selects the verdict.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | the stub answered (its own status is always 0; the verdict is in the JSON) |

The launcher reads the **verdict**, not the stub's status — which is why the stub returns 0 with a JSON
body rather than encoding the verdict in its exit code. That mirrors the real probe, whose contract is
a JSON document on stdout.

## Why `CANNOT_EVALUATE` is a first-class verdict

The probe answers whether a bulk-index window can drop the only index the resolver depends on. On an
unrecognised build it cannot tell, and the honest answer is `CANNOT_EVALUATE` — never `SAFE`. The
launcher's handling of that third state is a branch worth testing, and a two-valued stub could not
produce it.

## Edge cases

- The stub's catch-all maps every unexpected value to `CANNOT_EVALUATE`, so a typo in a test's
  environment produces the *conservative* verdict rather than a silent `SAFE`.
- No filesystem, no network: the whole stub is one `printf`.
- Because it is `sh` and 7 lines, it starts in milliseconds — the unit suite runs dozens of these.

## Related scripts

- [`stub_patch_tool`](stub_patch_tool.md) — the sibling stub.
- [`test_unit_safe`](test_unit_safe.md) — the suite that drives both.
- [`test_fk_cascade_probe`](test_fk_cascade_probe.md) — the **real** probe's own (non-stub) tests.

## Last verified date

2026-12-05 — the whole file (7 lines) read at this revision. Not executed.
