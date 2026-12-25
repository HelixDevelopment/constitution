# scripts/context/operator_trims.py

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T21:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Related scripts](#related-scripts)

## Overview
The engine behind `scripts/context/operator_trims.sh`. It is not run directly; use the wrapper. Interface, exit codes, safety
rules and behaviour are in [operator_trims.md](operator_trims.md). Standard library only. Functions: `plan` (read-only),
`do_apply` (backup, verify, temp file, rename, rollback), `do_undo` (hash checks, restore with mode), `do_list`.

## Related scripts
[operator_trims.md](operator_trims.md), `tests/context/test_operator_trims.sh`.
