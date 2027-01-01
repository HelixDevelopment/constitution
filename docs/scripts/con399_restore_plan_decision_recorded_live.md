# con399_restore_plan_decision_recorded_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The LIVE regression guard for CON-399. The restore-plan applier applies rows one by one, not atomically, and the limit stays documented in its header; the D-06 decision on it must be recorded in the round-2 follow-up register. The artifact under test is the register; the applier header (unchanged across the fix) is a staged support file. Host-only, source-class evidence: the item is a Task, so its floor is `source` (§11.4.226(1)) and the guard claims nothing about runtime behaviour.

## Prerequisites

- `bash`, `python3` (3.9+) and the repository checkout (resolved through `guard_paths.sh`, `$CUSTODY_GUARD_REPO` first).

## Usage examples

```bash
# the working-tree artifact (GREEN / control polarity)
bash scripts/custody/guards/con399_restore_plan_decision_recorded_live.sh

# the pre-fix artifact the custody sandbox materialises for the RED polarity
git show 'ff5f6e16^:docs/qa/engine_created_at_2026_11_13/round2/follow_up_register.md' > /tmp/pre.md
bash scripts/custody/guards/con399_restore_plan_decision_recorded_live.sh --artifact /tmp/pre.md   # FAIL con399-decision

# through the custody harness (--check observes only; without it the pair is written)
bash scripts/custody/record_custody_pairs.sh --check --item CON-399
```

## Edge cases

- **Blind instrument.** A control needle (`N0`/`E0`) must see the item's assertions before a zero-failure result counts as a pass.
- **Exit 2** means the artifact, the repository or a prerequisite is unusable, never a pass.

## Internal behaviour

The artifact is handed to the repository's real docs-lane check (`docs/qa/docs_lane_2026_12_06/check.sh`) on a station by `scripts/custody/guards/lib/docs_lane_item.sh`, and only that item's assertion lines are read, with an identity needle, an instrument-count needle and a repeatability check. Output carries case ids and a `VERDICT:` line with no path or timing, so the harness's three GREEN iterations are verdict-identical (§11.4.50).

## Related scripts

- `scripts/custody/record_custody_pairs.sh` — runs both polarities and writes the §11.4.115(F) pair.
- `scripts/custody/custody_sweep.py` — Seam B, which re-checks the chain.
- `docs/qa/docs_lane_2026_12_06/check.sh` — the assertions the docs-lane guards grade (CON-008, CON-252, CON-271, CON-399).

## Last verified

2027-01-01 — RED on `ff5f6e16^` of the register (`FAIL con399-decision`, exit 1); control and GREEN on the working tree (exit 0).
