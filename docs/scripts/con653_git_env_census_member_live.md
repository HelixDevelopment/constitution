# con653_git_env_census_member_live.sh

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

The LIVE regression guard for CON-653. The git-env census did not PASS on main because files
that run git carried no effective file-level scrub of the 14 repository-locating git variables.
The closing commit `5996ae61e` scrubbed the real git users one by one; the guard grades one of
them, `scripts/release/lib/evidence_census.py`.

The guard runs the real census (`scripts/validation/git_env_class_census.py --tsv`) as a
`python3` process over a one-file closed world (the artifact, the real canonical list, an empty
exemption list) and reads the census row for the artifact: `UNSCRUBBED` is the defect.
Scope note: this guards the UNSCRUBBED-member symptom on a representative fixed member, not the
item's separate root-cause claim that no seam runs the census (tracked as UNCONFIRMED).
Recorded at `runtime` class.

## Prerequisites

- `bash`, `python3` (3.9+), `git`, `sha256sum`, `mktemp`.
- The repository it belongs to, for the census, `scripts/lib/constitution_layout.sh` and
  `scripts/lib/safe_rm.sh`; resolved through `scripts/custody/guards/lib/guard_paths.sh`.

## Usage examples

```bash
# grade this repository's own file (the GREEN direction)
bash scripts/custody/guards/con653_git_env_census_member_live.sh

# grade the pre-fix blob (the RED direction)
git show 5996ae61e^:scripts/release/lib/evidence_census.py > /tmp/pre_census.py
bash scripts/custody/guards/con653_git_env_census_member_live.sh --artifact /tmp/pre_census.py

# the recorded pair, through the live target
bash scripts/custody/record_custody_pairs.sh --item CON-653 --evidence-class runtime \
  --runtime-probe "env CUSTODY_LIVE_ITEM=CON-653 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

## Edge cases

- The artifact never names git → `E0` fails (it is not a member of the class).
- The census reports the unscrubbed needle as anything but `UNSCRUBBED` (`N0`) or the scrubbed
  needle as anything but `HERMETIC` (`N1`) → the guard fails.
- The census exits BLIND or with a usage error → the guard exits 2.

## Internal behaviour

1. Build a git-repository station: the artifact at its repository path, the real canonical list, an empty exemption list, and two needles (git with no scrub; git after the canonical scrub).
2. Run the census with `--tsv`; require `UNSCRUBBED` for the first needle (`N0`) and `HERMETIC` for the second (`N1`).
3. Require the artifact's row to be `HERMETIC` or `EXEMPT` (`A0`).
4. Repeat (`N2`, §11.4.50); remove the station through `safe_rm_rf`.

## Related scripts

- `scripts/validation/git_env_class_census.py` — the instrument this guard drives.
- `tests/test_git_env_class.sh` — the census's own test.
- `scripts/custody/guards/con402_release_tag_git_env_live.sh` — the behaviour-side guard of the class.
- `scripts/custody/probes/live_artifact_probe.sh` and
  `scripts/custody/probes/live_items.tsv` — the live target driver and its
  per-item DATA row.
- `scripts/custody/record_custody_pairs.sh` — writes the RED/GREEN verdict pair.

## Last verified

2027-01-01 — current artifact `VERDICT: PASS (5 assertions)`; pre-fix blob `5996ae61e^` `VERDICT: FAIL` on `A0`; `record_custody_pairs.sh --check` observed red_rc=1, ctl_rc=0, green 3x exit 0 at class `runtime` with distinct fingerprints (`5c755ad2` RED, `7f5cdd80` GREEN).
