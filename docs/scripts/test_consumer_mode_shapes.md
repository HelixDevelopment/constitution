# tests/context/test_consumer_mode_shapes.sh — table-driven hook and fence shape suite for consumer_mode (WP12 follow-up round 2)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-26 |
| Last modified | 2026-12-26T14:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Runs `scripts/context/consumer_mode.sh check` and `pin-full` over tables of shapes (`tests/context/fixtures/consumer_shapes_data.py`, runner `consumer_shapes.py`). Hook shapes (the 161 shapes of the PR 149 review plus own ones): each command is EXECUTED with bash against a fixture and the verdict is checked for soundness (never ok unless the hook ran) and precision (ok exactly when it ran AND matches an independent template regex). Fence shapes (36, decided by CommonMark): an import counts (`pin-full` exit 0) or is code (exit 2). Also exact-table cases (CRLF, missing final newline, FILE tied to COMMAND, `..`, absolute FILE), path cases (F2, `..`, `//`, a root with a space) and interpreter-fit cases (node is skipped when not on the sandbox PATH).

## Prerequisites

`bash`, `python3`, `jq`, `awk`, `nice`.

## Usage examples

```bash
bash tests/context/test_consumer_mode_shapes.sh [path-to-consumer_mode.sh]
```

## Exit codes

`0` all pass; `1` a case failed; `2` environment.

## Edge cases

Every run uses `env -i`, a fake HOME and a throwaway sandbox removed by a guarded trap. A mutant copy of the script may be given as the argument. The closed list refuses where unsure, so a shape that runs the hook but is not a declared form is expected to be refused.

## Related scripts

`scripts/context/consumer_mode.sh`, `tests/context/test_consumer_mode.sh`, `tests/context/test_consumer_mode_safety.sh`, `tests/context/test_consumer_mode_mutation.sh`.

## Last verified

2026-12-26: 258 passed, 0 failed on the follow-up branch. PROVISIONAL: independent review owed.
