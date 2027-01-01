# con674_destructive_guard_home_guarded_expansion_live.sh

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

The LIVE regression guard for CON-674: the §11.4.287 destructive-path guard allowed class H not firing when the delete uses `${HOME:?}`. The defect is the guard's exit-code DECISION on a real hook payload, so this guard runs `scripts/hooks/guard-destructive-paths.py` as a real python3 process, feeds it PreToolUse JSON on stdin (assembled as data by `lib/destructive_guard_payloads.py`, never shell text, §11.4.287(D)) and reads exit 0 (allow) or 2 (block). The fix first blocks at `1aabae51`.

Layer (§11.4.226(1)): a `Bug` whose defect is a real process's decision on a real input, recorded at `runtime` class because the artifact is deployed by a live target and fingerprinted there (§11.4.289(D)).

## Prerequisites

- `bash`, `python3` (3.9+), `sha256sum`.
- The repository it belongs to, for `scripts/custody/guards/lib/destructive_guard_payloads.py`; resolved through `scripts/custody/guards/lib/guard_paths.sh`.

## Usage examples

```bash
# grade this repository's own file (the GREEN direction)
bash scripts/custody/guards/con674_destructive_guard_home_guarded_expansion_live.sh

# grade the pre-fix blob (the RED direction)
git show 1aabae51^:scripts/hooks/guard-destructive-paths.py > /tmp/pre_artifact
bash scripts/custody/guards/con674_destructive_guard_home_guarded_expansion_live.sh --artifact /tmp/pre_artifact

# observe the pair without writing anything (the recorded run omits --check)
bash scripts/custody/record_custody_pairs.sh --check --item CON-674 --evidence-class runtime \
  --runtime-probe "env CUSTODY_LIVE_ITEM=CON-674 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

## Edge cases

- The artifact does not name §11.4.287 → `E0` fails; the guard refuses to grade another file.
- The guard allows a plain recursive delete of the home root (`N0`) or blocks a harmless command (`N1`, `N2`) → the instrument is dead or arms everything; the case fails (§11.4.201).
- The guard cannot be run or answers a benign payload with neither 0 nor 2 → exit 2, never a PASS.
- Two consecutive observations disagree → `N3` fails (§11.4.50).

## Internal behaviour

1. Resolve the repository and the shared payload runner; refuse a missing artifact.
2. Check the identity needle `E0`.
3. Run `lib/destructive_guard_payloads.py --guard <artifact> --item 674`: it builds each payload from fragments, pipes JSON into `python3 -I <guard>` and compares the exit status with the expected one (controls `N0`, `N1`, `N2` plus the item's own cases).
4. Run it twice and require identical verdict lines (`N3`).
5. Print `VERDICT: PASS` only when every case passed; nothing is written, nothing is deleted.

## Related scripts

- `scripts/hooks/guard-destructive-paths.py` — the subject.
- `scripts/hooks/test_guard_destructive_paths.sh` — the guard's own suite.
- `scripts/custody/guards/lib/destructive_guard_payloads.py` — the shared payload runner.
- The sibling items CON-373 / CON-674 / CON-675 share that runner.
- `scripts/custody/probes/live_artifact_probe.sh` and `scripts/custody/probes/live_items.tsv` — the live target driver and its per-item DATA row.
- `scripts/custody/record_custody_pairs.sh` — writes the RED/GREEN verdict pair.
- `scripts/custody/guards/lib/guard_paths.sh` — the shared repository resolver.

## Last verified

2027-01-01 — the current guard blob `VERDICT: PASS`; the pre-fix blob `1aabae51^` `VERDICT: FAIL` on the item's own cases; `record_custody_pairs.sh --check` observed the pair through the live target at class `runtime` with distinct fingerprints and `red_rc=1 ctl_rc=0 green_rc=0x3`.
