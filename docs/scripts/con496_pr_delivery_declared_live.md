# con496_pr_delivery_declared_live.sh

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

The LIVE regression guard for CON-496. The repository must declare pull-request delivery (§11.4.297(A)) in a tracked `config/delivery.conf` with `mode=pr` and every §11.4.297(A) key. Host-only, source-class evidence: the item is a Task, so its floor is `source` (§11.4.226(1)) and the guard claims nothing about runtime behaviour.

## Prerequisites

- `bash`, `python3` (3.9+) and the repository checkout (resolved through `guard_paths.sh`, `$CUSTODY_GUARD_REPO` first).

## Usage examples

```bash
# the working-tree artifact (GREEN / control polarity)
bash scripts/custody/guards/con496_pr_delivery_declared_live.sh

# the pre-fix artifact the custody sandbox materialises for the RED polarity
sed 's/^mode=pr$/mode=direct/' config/delivery.conf > /tmp/mutant.conf
bash scripts/custody/guards/con496_pr_delivery_declared_live.sh --artifact /tmp/mutant.conf   # FAIL A1

# through the custody harness (--check observes only; without it the pair is written)
bash scripts/custody/record_custody_pairs.sh --check --item CON-496
```

## Edge cases

- **Blind instrument.** A control needle (`N0`/`E0`) must see the item's assertions before a zero-failure result counts as a pass.
- **Exit 2** means the artifact, the repository or a prerequisite is unusable, never a pass.

## Internal behaviour

One python3 read of the declaration with the grammar the account-name gate reads: 22 assertions (every required key present, `mode` exactly `pr`, closed sets for `landing_form`, `merger`, `direct_push_guard`, a non-empty reviewer list) plus the needles. The fix added the file (its parent has none), so the RED artifact is the catalogued mutant `CON496-mode-direct` (`mode=pr` back to the §11.4.297(A) default `direct`). Output carries case ids and a `VERDICT:` line with no path or timing, so the harness's three GREEN iterations are verdict-identical (§11.4.50).

## Related scripts

- `scripts/custody/record_custody_pairs.sh` — runs both polarities and writes the §11.4.115(F) pair.
- `scripts/custody/custody_sweep.py` — Seam B, which re-checks the chain.
- `docs/qa/docs_lane_2026_12_06/check.sh` — the assertions the docs-lane guards grade (CON-008, CON-252, CON-271, CON-399).

## Last verified

2027-01-01 — RED on the mutant (`FAIL A1`, exit 1); control and GREEN on `config/delivery.conf` (22 assertions, exit 0).
