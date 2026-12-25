# scripts/context/footprint.py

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
Measures the always-loaded footprint of the delivery layers (WP2): bytes and a token proxy (`ceil(bytes/4)`, not a tokenizer count) of L0 `progressive/core.md`, L1 `progressive/index.md`, L2 `progressive/cards.json`, of the `core` and `cards` forms, and of each carrier as shipped and its full text. It writes the measurement as a machine-written JSON file and judges it against `config/context/layer_limits.json`.

## Prerequisites
`python3`; a checkout holding `Constitution.md`, `progressive/`, `config/context/` and `scripts/context/build_layers.py`.

## Usage examples
```bash
nice -n 15 python3 -I scripts/context/footprint.py --out /path/to/measurement.json
nice -n 15 python3 -I scripts/context/footprint.py --root /path/to/checkout --builder /path/to/build_layers.py
```

## Output and exit codes
Exit 0 PASS; 1 FAIL (L0 over its budget, core form or cards form or L1 over its limit, a rule of `config/context/core_required.json` with no line in `core.md` or no longer saying its required phrases, required text missing, a date, host path or project-specific path in `core.md`, or a layer stale versus canon); 2 BLIND (a layer file missing or empty, limits or the core oracle `core_required.json` unreadable, the builder crashed with a traceback, any crash of the instrument itself, canon unreadable, builder missing or crashed, or a control needle failed). The JSON holds `verdict`, `layers`, `forms`, `limits`, `carriers`, `controls`, `blind`, `fail`; it has no clock, so two runs give the same bytes.

## Edge cases
Absent is never zero: an unreadable file is `status: absent`. Two control needles run first through the same function (a 4,000-byte file must give 4,000 B and 1,000 tokens; a missing path must be absent); either failing makes the whole run BLIND. A builder exit other than 0 or 1 is BLIND. Carrier rows are informational (WP9 flips them); they never decide the verdict.

## Internal behaviour
One implementation of staleness: it runs `build_layers.py --check` (which regenerates every layer in memory and compares byte for byte) and does not re-derive anything. The footprint checks run even when the builder reports drift, so one run names every problem.

## Related scripts
[build_layers](build_layers.md), [cm_context_footprint_budget](cm_context_footprint_budget.md), [cm_context_footprint_budget_mutation_test](cm_context_footprint_budget_mutation_test.md).

## Last verified
2026-12-25: see `docs/qa/ctx_wp2/README.md`.
