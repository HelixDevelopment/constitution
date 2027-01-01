# con673_gate_env_reads_routed_live.sh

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

The LIVE regression guard for CON-673: the verdict-steering ambient environment reads of the gates were not routed through `cm_gate_env_set`, and CM-GATE-ENV-READS-ALLOWLISTED reported `uncovered=136`. The guard grades one routed gate, `scripts/gates/cm_closure.sh`: it runs the real `cm_gate_env_reads_allowlisted.sh` over a station holding the artifact and requires `VERDICT: PASS` with `uncovered=0` and a positive `guarded` count. The fix is `0c27ed16a`.

Layer (§11.4.226(1)): a `Bug` whose defect is a real gate's verdict on a real file, recorded at `runtime` class (§11.4.289(D)).

## Prerequisites

- `bash`, `python3` (3.9+), `mktemp`, `sha256sum`, `scripts/lib/safe_rm.sh`.
- The repository's env-read gate, its census module, `scripts/lib` and `config/gate_env_allowlist.tsv`.

## Usage examples

```bash
# grade this repository's own file (the GREEN direction)
bash scripts/custody/guards/con673_gate_env_reads_routed_live.sh

# grade the pre-fix blob (the RED direction)
git show 0c27ed16a^:scripts/gates/cm_closure.sh > /tmp/pre_artifact
bash scripts/custody/guards/con673_gate_env_reads_routed_live.sh --artifact /tmp/pre_artifact

# observe the pair without writing anything (the recorded run omits --check)
bash scripts/custody/record_custody_pairs.sh --check --item CON-673 --evidence-class runtime \
  --runtime-probe "env CUSTODY_LIVE_ITEM=CON-673 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

## Edge cases

- The artifact no longer names `CM_CLOSURE_ROOT` → `E0` fails.
- A plain ambient read is not flagged (`N0`) → the gate is blind, the guard fails.
- A routed read is flagged (`N1`) → the gate arms everything, the guard fails.
- The reads were deleted instead of routed → `A1` fails (guarded count zero).

## Internal behaviour

1. Build stations that hold `scripts/lib` and the gate files under test; the allowlist holds only the rows of `scripts/lib/gate_env_override.sh`.
2. `N0`/`N1`: an ambient-read needle must FAIL with `uncovered=1`, a routed needle must PASS.
3. Install the artifact as `scripts/gates/cm_closure.sh`, run the gate, require PASS, `uncovered=0`, `needle=ok` (`A0`) and `guarded` greater than 0 (`A1`).
4. Repeat (`N2`).

## Related scripts

- `scripts/gates/cm_gate_env_reads_allowlisted.sh` and `scripts/gates/lib/gate_env_census.py` — the instrument.
- `scripts/lib/gate_env_override.sh` — the sanctioned read path.
- `scripts/custody/guards/con631_env_census_ambient_read_live.sh` — the sibling census guard.
- `scripts/custody/probes/live_artifact_probe.sh` and `scripts/custody/probes/live_items.tsv` — the live target driver and its per-item DATA row.
- `scripts/custody/record_custody_pairs.sh` — writes the RED/GREEN verdict pair.
- `scripts/custody/guards/lib/guard_paths.sh` — the shared repository resolver.

## Last verified

2027-01-01 — the current gate `VERDICT: PASS (6 assertions)`; the pre-fix blob `0c27ed16a^` reports `guarded=0 uncovered=7` and fails `A0` and `A1`; observed through the live target at class `runtime`.
