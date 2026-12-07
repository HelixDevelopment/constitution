# test_guard_branch_consistency — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:47:00Z |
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

Source: `constitution/scripts/hooks/test_guard_branch_consistency.sh` (144 lines).
Tests under test: [`guard-branch-consistency`](guard-branch-consistency.md).

## Overview

The hermetic suite for the §11.4.181 create-time guard. It is written as an anti-bluff proof
(header lines 4-8): the suite proves the hook **BLOCKS** a manual feature-branch create with an
**unregistered** name (`exit 2`), **ALLOWS** a registered name / the mint helper / a documented
exception / a delete / a non-feature branch / a non-git / a non-Bash call (`exit 0`), and
**FAILS CLOSED** (`exit 2`) when the registry cannot be read — "so the enforcement itself provably
cannot bluff".

Both directions matter equally. A hook that blocks everything satisfies "blocks the defect" and
breaks the project; a hook that allows everything satisfies "allows the happy path" and protects
nothing.

## Prerequisites

- `bash`, `jq`, `python3`, and a workable-items registry fixture (the suite builds one in a temp
  directory).
- The guard as a sibling file.

## Usage

```sh
bash scripts/hooks/test_guard_branch_consistency.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case PASSed |
| `1` | at least one case FAILed |

## Case classes

| Class | Expected |
| --- | --- |
| unregistered `feature/x` create (spaced, glued, `=`) | `2` |
| registered destination name | `0` |
| the mint helper's create path | `0` |
| documented exception (audited bypass) | `0` |
| `git branch -d/-D`, bare-src refspec delete, plain list | `0` |
| non-feature branch, non-git command, non-Bash tool | `0` |
| registry unreadable | `2` (fail closed) |

## Edge cases

- The **delete** carve-out is a case, not an omission: reconciliation merges and deletes, so a suite
  that expected a delete to block would encode a rule the constitution does not have.
- The **registry-unreadable** case is the one that catches the "guard that cannot fail" regression.
  If a refactor makes the registry read infallible-looking but silently empty, this case fails while
  every allow case still passes — which is exactly the signal wanted.
- A create whose name is a command substitution must fail closed; a same-segment variable containing
  `feature/` likewise. Cross-segment variables are **not** covered and the guard's guide says so; do
  not add a case here claiming they are.

## Internal behaviour

Build a temp registry → for each case construct a PreToolUse payload → invoke the guard → compare
status → count PASS/FAIL.

## Related scripts

- [`guard-branch-consistency`](guard-branch-consistency.md) — the guard.
- [`test_guard_work_track_binding`](test_guard_work_track_binding.md) — the sibling suite for the
  file-placement guard.
- Gate `CM-BRANCH-NAME-CONSISTENCY` — the detective layer this hook complements.

## Last verified date

2026-12-05 — header, case list and the fail-closed case read at this revision. Not executed.
