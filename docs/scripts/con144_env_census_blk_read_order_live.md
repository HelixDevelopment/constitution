# con144_env_census_blk_read_order_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T01:15:49Z |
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

The LIVE regression guard for CON-144. `scripts/gates/cm_release_gate_anchor_wired.sh`
(and its sibling `cm_pr_delivery_anchor_wired.sh`) read `$BLK` inside
`names_cm_gate_in_block()`, a helper DEFINED above the top-level `BLK=`
assignment, so the gate env census classified the read
`BLK  read-before-assign` and `CM-GATE-ENV-READS-ALLOWLISTED` reported
`verdict FAIL uncovered=2` on main. The fix gave the helper the canon block file
as an argument, so the census sees an ordered read.

The defect is the REAL census module's decision on a REAL file, so the guard runs
`scripts/gates/lib/gate_env_census.py` as a real `python3` process over the
artifact and reads its own verdict row. A grep of the source text cannot
distinguish the two artifacts: the pre-fix helper reads perfectly reasonable, and
only the census's order analysis separates them.

Layer (§11.4.226(1)): a `Bug` whose defect is a static classification's verdict,
observed through a real process on a real file — recorded at `runtime` class
because the artifact is deployed by a live target and fingerprinted there
(§11.4.289(D)).

## Prerequisites

- `bash`, `python3` (3.9+), `mktemp`, `sha256sum`, `grep -P`.
- The repository it belongs to, for `scripts/gates/lib/gate_env_census.py` and
  `scripts/lib/safe_rm.sh`; resolved through
  `scripts/custody/guards/lib/guard_paths.sh`.

## Usage examples

```bash
# grade this repository's own file (the GREEN direction)
bash scripts/custody/guards/con144_env_census_blk_read_order_live.sh

# grade the pre-fix blob (the RED direction)
git show 77553d02^:scripts/gates/cm_release_gate_anchor_wired.sh > /tmp/pre_gate.sh
bash scripts/custody/guards/con144_env_census_blk_read_order_live.sh --artifact /tmp/pre_gate.sh

# the recorded pair, through the live target
bash scripts/custody/record_custody_pairs.sh --item CON-144 --evidence-class runtime \
  --runtime-probe "env CUSTODY_LIVE_ITEM=CON-144 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

Measured polarity (2026-12-07): the pre-fix blob yields
`cm_release_gate_anchor_wired.sh  BLK  read-before-assign  118` (guard exit 1);
the current file yields no row (guard exit 0).

## Edge cases

- The artifact no longer declares `names_cm_gate_in_block` → `E0` fails; the guard
  refuses to grade a file that is not the CON-144 subject.
- The census cannot see the class at all — the positive needle (`N0`) is not
  reported `read-before-assign` → the guard exits 2, because a quiet artifact
  would then mean nothing (§11.4.201(6)).
- The census arms everything — the ordered needle (`N1`) is reported → `N1` fails
  (§11.4.201(1)).
- The census exits non-zero on a needle or on the artifact → the guard exits 2
  rather than reporting a polarity it did not observe.

## Internal behaviour

1. Resolve the repository and the census module; install the artifact in a station
   under its OWN basename so the RED and the GREEN rows name the same file.
2. Run the census on a positive needle (a function that reads a variable above its
   assignment) and require a `read-before-assign` row.
3. Run the census on an ordered needle (assign, then read) and require no row.
4. Run the census on the artifact and require no `read-before-assign` row (`A0` —
   the defect surface), then run it a second time and require identical rows
   (`N2`, §11.4.50).
5. Remove the station through `safe_rm_rf`; print `VERDICT: PASS` only when every
   assertion passed.

## Related scripts

- `scripts/gates/lib/gate_env_census.py` — the instrument this guard drives.
- `scripts/gates/cm_gate_env_reads_allowlisted.sh` — the gate that reported
  `uncovered=2` on main for this defect.
- `tests/gates/test_con144_blk_read_order.sh` — the item's own regression test in
  the gate suite.
- `scripts/custody/guards/con631_env_census_ambient_read_live.sh` — the sibling
  census-class guard for the `ambient` read class.
- `scripts/custody/probes/live_artifact_probe.sh` and
  `scripts/custody/probes/live_items.tsv` — the live target driver and its
  per-item DATA row.
- `scripts/custody/record_custody_pairs.sh` — writes the RED/GREEN verdict pair.

## Last verified

2026-12-07 — current artifact `VERDICT: PASS (5 assertions)`, pre-fix blob
`77553d02^` `VERDICT: FAIL` on `A0` with
`BLK  read-before-assign  118`; the recorded pair was observed through the live
target at class `runtime` with distinct fingerprints (`cfb033e0` RED, `b77c9362`
GREEN).
