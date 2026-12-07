# test_guard_evidence_store_write — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:49:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Case classes](#case-classes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/hooks/test_guard_evidence_store_write.sh` (164 lines).
Tests under test: [`guard-evidence-store-write`](guard-evidence-store-write.md).

## Overview

The hermetic suite for the PreToolUse guard that refuses a **producer** writing the evidence /
verdict store (spec 002, FR-031 / FR-008 layer 1; §11.4.69 `feature: permission_grant`).

The suite restates the guard's honest boundary as its own premise (header lines 6-12): the guard is
best-effort prevention layered **under** the reader-side detection in
`scripts/lib/critical_blocker_gate.sh`. Research D-3 measured that one plain `>>` redirection forges
a satisfy row past the write matcher and is accepted with `rc=0`.

The critical consequence: **the suite asserts that this bypass still succeeds.** That assertion is
what makes the coverage claim a measured fact instead of a hope.

## Prerequisites

- `bash`, `jq`, a session-role registry fixture.
- The guard as a sibling file.

## Usage

```sh
bash scripts/hooks/test_guard_evidence_store_write.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case matched |
| `1` | at least one case disagreed |

## Case classes

| Case | Expected |
| --- | --- |
| producer session, `Write`/`Edit` into the store path class | `2` BLOCK |
| verifier/non-producer session, same target | `0` |
| any session, target outside the store class | `0` |
| non-matching tool | `0` |
| registry unreadable | `2` (fail closed) |
| the documented `>>` bypass | **succeeds** — asserted, not tolerated |

## Edge cases

- The bypass case is deliberate and must not be "fixed". Removing it would let a future
  contributor believe the hook is a boundary and delete the reader-side check.
- A `2` from the registry-unreadable case and a `2` from a producer block look identical in status;
  the cases distinguish them by seeding different registries, and the refusal message names which
  condition fired.
- Path classification is prefix/class based; a target that merely contains the store name in a
  non-store location must allow, or every documentation edit about the store is refused.

## Internal behaviour

Seed a registry → build a PreToolUse payload per case → invoke the guard → compare status → report.

## Related scripts

- [`guard-evidence-store-write`](guard-evidence-store-write.md) — the guard.
- `scripts/lib/critical_blocker_gate.sh` — the reader-side guarantee the hook sits under.
- [`test_guard_work_track_binding`](test_guard_work_track_binding.md) — the sibling suite for
  another delegation-based guard.

## Last verified date

2026-12-05 — header premise, case classes and the deliberate bypass assertion read at this
revision. Not executed.
