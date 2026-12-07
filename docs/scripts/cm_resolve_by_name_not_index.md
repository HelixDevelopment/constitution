# cm_resolve_by_name_not_index.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Declared NOT-CHECKED](#declared-not-checked)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The `CM-RESOLVE-BY-NAME-NOT-INDEX` gate for **§11.4.111**: a target is resolved by its STABLE NAME (serial, UUID,
stable id), never by its position in an enumeration. The anchor's operative failure is the one §11.4.200 records — a
tool that could not address a specific target *"AUTO-SELECTED a device from the bus"* by position, wrote the image to
the wrong board, printed SUCCESS, and left every downstream test validating a target that never received the artifact.
An enumeration ordinal is not an identity: attaching a second device renumbers every later position.

| Id | Asserts |
| --- | --- |
| `C0` | control needle: a positional selection is flagged; serial-resolved and list-only forms are accepted |
| `C1` | a non-empty `.sh`/`.bash`/`.py` set was enumerated (zero files ⇒ BLIND) |
| `C2` | no in-scope file selects a target by enumeration position |

Closed pattern set: an enumeration command (`adb devices`, `fastboot devices`, `hdc list targets`, `idevice_id -l`,
or the python list form `["adb", "devices"]`) whose output is piped on the same line into a positional selector
(`head -1` / `head -n 1`, `sed -n '2p'`, `awk … NR==2`, `tail -n +2 | head -1`), or — in python — a bracket
index/slice applied to the enumeration result on the same or the adjacent line.

## Prerequisites
- `bash`, `python3`, `git` (optional), `mktemp`.

## Usage examples
```bash
scripts/gates/cm_resolve_by_name_not_index.sh
scripts/gates/cm_resolve_by_name_not_index.sh --root /path/to/project --quiet
```

## Edge cases
- **Listing devices is not the defect** — the corpus lists devices in 21 legitimate places; the gate flags only the
  SELECTION by position.
- **Empty tree** — BLIND (exit 2), never a vacuous PASS.
- **Not a git repository** — the enumeration falls back to `find`, so scratch trees in the mutation harness behave
  identically to a real checkout.

## Internal behaviour
A line scanner over a closed pattern set: for each line containing an enumeration command, the text AFTER it is tested
for a positional selector; python files additionally accept an ordinal on the adjacent line. Read-only; the needle
tree is a `mktemp -d`.

## Declared NOT-CHECKED
1. An ordinal carried ACROSS lines through a variable (`d=$(adb devices | sed -n 2p)` then a later `-s "$d"`) — a
   §11.4.142 review obligation.
2. A non-shell, non-python implementation (Go device selection).
3. A literal serial written into a script is not an ordinal and is not flagged here (whether it is a portable choice
   is a different question).

## Related scripts
- `cm_resolve_by_name_not_index_mutation_test.sh` — the paired §1.1 mutation test (9 cases).
- `cm_flash_target_isolated_and_verified.sh` — the §11.4.200 sibling that verifies the deployed identity per target.

## Last verified
2026-12-07 — gate PASS over 2345 shell/python files (0 positional selections); mutation test 9/9 GREEN.
