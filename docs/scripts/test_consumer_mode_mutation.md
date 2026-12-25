# tests/context/test_consumer_mode_mutation.sh — paired mutation runner for WP12

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T15:00:00Z |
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

Applies the one-edit mutants of `tests/context/fixtures/consumer_mutants.py` / `consumer_mutants_rows.py` (backup hash unchecked, write status ignored, size or byte checks removed, post-check removed, restore-failure exit, in-place write, settings.local.json ignored, evidence not bound to project/time, comment hook accepted, `disableAllHooks` ignored, unknown carrier form read as full, fence skipped, BOM dropped, quoting dropped, normalisation removed, setup/update/hook wiring and timeouts, and the original nine) to copies placed next to the originals, runs the matching suites on each (consumer_mode + safety, setup, update wiring, hook step) and requires every one to fail.

## Prerequisites

`bash`, `python3`, `nice`.

## Usage examples

```bash
bash tests/context/test_consumer_mode_mutation.sh [mutant-name ...]
```

## Exit codes

`0` all killed; `1` a mutant survived or an edit did not apply; `2` environment.

## Edge cases

Each mutant copy must parse (`bash -n`) and the edit must apply exactly once, otherwise BAD-MUTANT. Mutant copies are removed by a guarded trap. Equivalent mutants are not listed (a removed first guard in `opt-in` is subsumed by the next check).

## Related scripts

`tests/context/test_consumer_mode.sh`, `tests/context/test_consumer_mode_safety.sh`, `tests/context/test_consumer_hook_step.sh`, `tests/context/test_consumer_setup_bytes.sh`, `tests/context/test_consumer_update_wiring.sh`.

## Last verified

2026-12-25: evidence under `docs/qa/ctx_wp12/` (RED and GREEN runs, mutation run). PROVISIONAL: independent review owed; no live agent session was run.
Round 3 adds mutants n3, n15 to n25 (fence character, length, info string, inline span, list-item fence; hook operator cutting and the true/echo rule; state-write failure; missing evidence file; the STEP 4h and setup timeout branches).
