# fixtures/stub_patch_tool — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T11:02:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Why this file exists and why it is allowed here](#why-this-file-exists-and-why-it-is-allowed-here)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/codegraph/tests/fixtures/stub_patch_tool.sh` (11 lines).
Used by: [`test_unit_safe`](test_unit_safe.md).

## Overview

A **unit-test stub only** (§11.4.27) standing in for `fk_index_patch.py`. It answers exactly as the
real tool's contract allows:

| `STUB_PATCH_RC` | Behaviour |
| --- | --- |
| `0` | ready — prints `$STUB_RUNNER_BIN` for `--print-bin` |
| `2` | REFUSED |
| `3` | NOT_NEEDED |

It appends its argv to `$STUB_CALL_LOG` when that variable is set, so a case can assert **which tool
was invoked with which arguments**, not merely the exit status.

## Prerequisites

- `sh`; nothing else.

## Usage

Set by the test, not by a human. `STUB_RC`/`STUB_CALL_LOG` in the environment drive it.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` / `2` / `3` | the three documented contract outcomes |

Deliberately no other status: the real tool documents exactly these, and a stub that could return
anything else would let a launcher branch be tested against a state production cannot produce.

## Why this file exists and why it is allowed here

`codegraph_safe.sh`'s routing decisions are pure: given the real patch tool's answer it either uses
the patched runner or refuses. Exercising every branch of that decision against the real tool would
require many real codegraph builds, so the branch logic is tested with a stub — and the *integration*
(tool → real runner) is tested elsewhere with the real binary.

This is the narrow, sanctioned use of a fake: a unit test of branch logic. Using it to claim the
indexer works would violate §11.4.27 and §11.4.289.

## Edge cases

- The stub is `#!/bin/sh`, not bash: it must run on a minimal host to keep the unit suite cheap, and it
  must not depend on the launcher's own environment assumptions.
- `STUB_CALL_LOG` appends with `>>`; a case that needs ordering gets it from the append order.
- An unset `STUB_PATCH_RC` is `0` (ready) — the default is the happy path so a case that only wants a
  call recorded does not have to configure anything.

## Related scripts

- [`stub_probe_tool`](stub_probe_tool.md) — the sibling stub for `fk_cascade_probe.py`.
- [`test_unit_safe`](test_unit_safe.md) — the suite that drives both.
- `fk_index_patch.py` — the real tool this stands in for.

## Last verified date

2026-12-05 — the whole file (11 lines) read at this revision. Not executed.
