# prove_prompt_delta_mutations.sh — §1.1 mutation proof for the delta-only label context (WP6)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-24 |
| Last modified | 2026-12-24T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Mutants](#mutants)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Copies the label-sync tree, the canonical labeler and `test_label_sync_prompt_delta.sh` into a scratch root,
runs the suite unmutated (control, must pass), then applies ONE mutant per fresh copy and requires the suite to
FAIL. A mutant the suite does not catch is reported `SURVIVED` and fails the run; a mutation whose text was not
found is `NOT-APPLIED` (exit 2, never a pass). The real tree is never edited.

## Prerequisites

`bash`, `jq`, `python3`, `git`, and `go` unless `LS_TEST_BIN` points at a built `labelctl` directory.

## Usage examples

```bash
nice -n 15 bash scripts/label-sync/prove_prompt_delta_mutations.sh
bash scripts/label-sync/prove_prompt_delta_mutations.sh --list
```

## Exit codes

`0` control green and every mutant killed; `1` a survivor or the control failed; `2` environment problem or a
mutation did not apply.

## Mutants

always_emit, never_emit_once_recorded, skip_ledger_write, shared_state_across_sessions, session_start_no_record,
prompt_no_record, session_start_keeps_record (F1), symlink_check_removed, umask_022, unreadable_suppresses,
failed_write_keeps_record (F4), session_end_keeps_record (F5), mv_without_T (F6). Measured 2026-12-24: 13/13 killed.

## Edge cases

A mutant's old text is matched exactly; editing the hook source without updating this table gives `NOT-APPLIED`.

## Related scripts

`scripts/hooks/test_label_sync_prompt_delta.sh`, `docs/scripts/test_label_sync_prompt_delta.md`.

## Last verified

2026-12-24: control green, 13/13 killed.
