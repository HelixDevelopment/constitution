# tests/context/test_consumer_mode_mutation.sh — paired mutation runner for WP12

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T00:00:00Z |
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

Applies nine one-edit mutants (thin import without hooks passes; opt-in without the live hook check, or without evidence; pin to a missing path; pin without heading; the old `hs_has_inherit`; setup replacing a pin; installer accepting only the thin line; update wiring removed) to copies placed next to the originals, runs the matching suite on each and requires it to fail.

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

`tests/context/test_consumer_mode.sh`, `tests/context/test_consumer_setup_bytes.sh`, `tests/context/test_consumer_update_wiring.sh`.

## Last verified

2026-12-25: evidence under `docs/qa/ctx_wp12/` (RED and GREEN runs, mutation run). PROVISIONAL: independent review owed; no live agent session was run.
