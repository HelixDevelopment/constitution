# con631_env_census_ambient_read_live.sh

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

The LIVE regression guard for CON-631. `scripts/gates/cm_issues_sync_pipeline_proof.sh`
read `DOCS_CHAIN_BIN` as a plain ambient environment variable (line 17), so the
gate env census classified the read `ambient`, the read was not routed through the
sanctioned `cm_gate_env_set` path, and `CM-GATE-ENV-READS-ALLOWLISTED` reported
`verdict FAIL uncovered=2` (the second row being `cm_release_tag_carry.sh`, proven
by CON-144's sibling guard). The fix routed the read through
`cm_gate_env_set … path` (line 23), which the census classifies `guarded`.

The defect is the REAL census module's decision on a REAL file, so the guard runs
`scripts/gates/lib/gate_env_census.py` as a real `python3` process over the
artifact and reads its own verdict rows. The pre-fix script looks like an ordinary
environment read; only the census's classification separates the two artifacts.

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
bash scripts/custody/guards/con631_env_census_ambient_read_live.sh

# grade the pre-fix blob (the RED direction)
git show e324a532^:scripts/gates/cm_issues_sync_pipeline_proof.sh > /tmp/pre_proof.sh
bash scripts/custody/guards/con631_env_census_ambient_read_live.sh --artifact /tmp/pre_proof.sh

# the recorded pair, through the live target
bash scripts/custody/record_custody_pairs.sh --item CON-631 --evidence-class runtime \
  --runtime-probe "env CUSTODY_LIVE_ITEM=CON-631 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

Measured polarity (2026-12-07): the pre-fix blob yields
`cm_issues_sync_pipeline_proof.sh  DOCS_CHAIN_BIN  ambient  17` (guard exit 1, on
both `A0` and `A1`); the current file yields
`cm_issues_sync_pipeline_proof.sh  DOCS_CHAIN_BIN  guarded  23` (guard exit 0).

## Edge cases

- The artifact no longer names `DOCS_CHAIN_BIN` → `E0` fails; the guard refuses to
  grade a file that is not the CON-631 subject.
- The census cannot emit `ambient` (positive needle `N0`) or cannot emit `guarded`
  (class needle `N1`) → the guard exits 2: a quiet artifact would mean nothing,
  and the class `A1` requires would not be reachable by any artifact.
- A fix that DELETES the read instead of guarding it → `A0` would pass vacuously,
  so `A1` fails with "no longer reads DOCS_CHAIN_BIN at all".
- The census arms everything (a literal assignment-then-read is reported) → `N2`
  fails (§11.4.201(1)).
- Two consecutive classifications disagree → `N3` fails (§11.4.50).

## Internal behaviour

1. Resolve the repository and the census module; install the artifact in a station
   under its OWN basename so the RED and the GREEN rows name the same file.
2. Positively needle the instrument twice: a plain environment read must be
   `ambient` (`N0`), a read routed through `cm_gate_env_set` must be `guarded`
   (`N1`).
3. Golden-FALSE carrier: a literal assignment followed by a read must produce no
   row (`N2`).
4. Classify the artifact and assert no `ambient` row anywhere in it (`A0` — the
   defect surface) AND that `DOCS_CHAIN_BIN` is still read and classified
   `guarded` (`A1` — the fix, not a deletion).
5. Re-run the classification and require identical rows (`N3`), then remove the
   station through `safe_rm_rf` and print `VERDICT: PASS` only when every
   assertion passed.

## Related scripts

- `scripts/gates/lib/gate_env_census.py` — the instrument this guard drives.
- `scripts/gates/cm_gate_env_reads_allowlisted.sh` — the gate that reported
  `uncovered=2` on main for this defect.
- `scripts/lib/gate_env_override.sh` — the sanctioned read path
  (`cm_gate_env_set`) whose use is what makes the read `guarded`.
- `scripts/custody/guards/con144_env_census_blk_read_order_live.sh` — the sibling
  census-class guard for the `read-before-assign` class.
- `scripts/custody/probes/live_artifact_probe.sh` and
  `scripts/custody/probes/live_items.tsv` — the live target driver and its
  per-item DATA row.
- `scripts/custody/record_custody_pairs.sh` — writes the RED/GREEN verdict pair.

## Last verified

2026-12-07 — current artifact `VERDICT: PASS (7 assertions)`, pre-fix blob
`e324a532^` `VERDICT: FAIL` on `A0` and `A1` with
`DOCS_CHAIN_BIN  ambient  17`; the recorded pair was observed through the live
target at class `runtime` with distinct fingerprints (`796c30ce` RED, `8a6244e3`
GREEN).
