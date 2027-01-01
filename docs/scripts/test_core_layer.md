# tests/context/test_core_layer.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T23:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Behaviour proof for the generated L0 core (WP2), written before the generator code: `progressive/core.md` is generated, reproducible, holds each core rule as verbatim canon, carries the router status check and the pointers, has no date, host path or project-specific path, fits L0 (6,144 B) and core form (12,288 B), and `--check` fails on a stale or hand-edited core and on bad core data. Round 2 added checks; the suite now has 43 checks after round 4: every core rule still holds its required phrases (oracle `config/context/core_required.json`), the status check names both statuses on line 1, long dates, slash dates, `~/`, `/opt/` and `/srv/` are refused, an invalid `core_anchors.json` is BLIND (2), and a date inside a card is refused after rendering.

## Prerequisites
`bash`, `python3`.

## Usage examples
```bash
nice -n 15 bash tests/context/test_core_layer.sh
```

## Output and exit codes
One PASS/FAIL line per check (22); exit 0 only when all pass.

## Edge cases
Scratch copies only; the committed files are never edited.

## Internal behaviour
Checks C0 to C13: existence, regeneration, determinism, verbatim text, the twelve required anchors, volatile-string scan, status text and pointers, sizes and limits record, stale canon, drift, bad data (unknown, duplicate, no status check, missing file, date), over-budget L0, unreadable canon.

## Related scripts
[build_layers](build_layers.md), [test_build_layers](test_build_layers.md).

## Last verified
2026-12-25: see `docs/qa/ctx_wp2/README.md`.
