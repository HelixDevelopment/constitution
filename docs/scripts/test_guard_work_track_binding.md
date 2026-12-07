# test_guard_work_track_binding — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:51:00Z |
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

Source: `constitution/scripts/hooks/test_guard_work_track_binding.sh` (545 lines).
Tests under test: [`guard-work-track-binding`](guard-work-track-binding.md) and its shared resolver
`multitrack_work_binding.sh`.

## Overview

The hermetic suite for the §11.4.191 binding guard. It proves both the block and the allow
directions (header lines 5-11):

- **BLOCKS** (`exit 2`) a mis-track **COMMIT** (a logic group's file staged on the wrong branch) and
  a mis-track **DISPATCH** (an `ATM` ticket dispatched onto the wrong `(track, branch)`).
- **ALLOWS** (`exit 0`) a correctly-placed commit or dispatch, an **unclassified** path, an
  **unticketed** dispatch, a documented `# guardrails:allow` exception, and the fail-open-free
  passthroughs the guard documents.

Both halves are needed. A guard that blocks on every unknown path would refuse ordinary work in a
repository whose registry is incomplete; a guard that allows every unknown path never blocks the
defect it was written for.

## Prerequisites

- `bash`, `jq`, `python3`.
- A registry fixture with logic groups, `group_paths`, and `destination` rows; the resolver is
  exercised through the same fixture so the guard and the resolver cannot drift.

## Usage

```sh
bash scripts/hooks/test_guard_work_track_binding.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case PASSed |
| `1` | at least one case FAILed |

## Case classes

| Case | Expected |
| --- | --- |
| group-owned file staged on a non-canonical branch (commit) | `2` |
| ticket's group canonical `(branch, track)` ≠ dispatch's label | `2` |
| registry unreadable / scope ambiguous | `2` (fail closed, via the resolver) |
| correctly placed commit / dispatch | `0` |
| unclassified path (not owned by any group) | `0` |
| unticketed dispatch | `0` — format is the label hook's job |
| `# guardrails:allow <reason>` audited exception | `0`, reason recorded |

## Edge cases

- The suite drives **both entry points** (Bash commit path and dispatch path) against **one**
  resolver. A green dispatch suite with a red commit suite means the resolver is fine and the
  extraction differs — the distinction the split exists to expose.
- The `exit 0` on an unticketed dispatch is deliberate and documented: duplicating label-format
  enforcement here would make two hooks refuse one defect and produce contradictory messages.
- Files outside every `group_paths` manifest must pass. Closing that gap by treating an unowned file
  as a violation converts every new file into a refusal.

## Internal behaviour

Create a temp git repository and a temp registry → stage a file / build a dispatch payload per case
→ invoke the guard → compare status → count PASS/FAIL. The resolver is called directly in the cases
that need to prove the shared decision path, and through the guard in the integration cases.

## Related scripts

- [`guard-work-track-binding`](guard-work-track-binding.md) — the guard.
- [`test_guard_branch_consistency`](test_guard_branch_consistency.md) — the create-time sibling.
- [`test_guard_track_branch_label`](test_guard_track_branch_label.md) — the label-format suite.
- `scripts/multitrack/multitrack_work_binding.sh` — the shared resolver.

## Last verified date

2026-12-05 — header, case classes and the two documented allow classes read at this revision. Not
executed.
