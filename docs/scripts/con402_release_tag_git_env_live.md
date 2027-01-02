# con402_release_tag_git_env_live.sh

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

The LIVE regression guard for CON-402. A script that runs a writing git command under a
caller that set `GIT_DIR` wrote into the caller's repository. `scripts/release_tag.sh`
runs `git tag -a` in the current directory, so under an ambient `GIT_DIR` the release tag
landed in a foreign repository. The fix (`3281d92ef`) clears the 14-name class at file
level before the first git call.

The guard runs the deployed script from a throwaway target repository with `GIT_DIR`
aimed at a throwaway sentinel repository and reads BOTH repositories afterwards. It never
greps for the scrub line. Layer (§11.4.226(1)): a `Bug` whose defect is a real bash
process's effect on two real repositories, recorded at `runtime` class.

## Prerequisites

- `bash`, `git`, `sha256sum`, `mktemp`.
- The repository it belongs to, for `scripts/release_prefix.sh` and `scripts/lib/safe_rm.sh`;
  resolved through `scripts/custody/guards/lib/guard_paths.sh`.

## Usage examples

```bash
# grade this repository's own file (the GREEN direction)
bash scripts/custody/guards/con402_release_tag_git_env_live.sh

# grade the pre-fix blob (the RED direction)
git show 3281d92ef^:scripts/release_tag.sh > /tmp/pre_tag.sh
bash scripts/custody/guards/con402_release_tag_git_env_live.sh --artifact /tmp/pre_tag.sh

# the recorded pair, through the live target
bash scripts/custody/record_custody_pairs.sh --item CON-402 --evidence-class runtime \
  --runtime-probe "env CUSTODY_LIVE_ITEM=CON-402 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

## Edge cases

- The artifact does not run `git tag -a` through `release_prefix.sh` → `E0` fails.
- The control run without `GIT_DIR` does not tag the target cleanly → `C0` fails (broken station).
- A plain `git tag` under `GIT_DIR` does not land in the sentinel → `N0` fails (the station cannot see the class).

## Internal behaviour

1. Build a target and a sentinel repository (one commit each); install the artifact and the real `release_prefix.sh` in the target.
2. Control run with no ambient variable (`C0`); positive needle with a bare `git tag` under `GIT_DIR` (`N0`).
3. Run the artifact under `GIT_DIR=<sentinel>/.git`; require the tag in the target and none in the sentinel (`A0`).
4. Repeat in a fresh pair (`N2`, §11.4.50); remove the station through `safe_rm_rf`.

## Related scripts

- `scripts/release_tag.sh` — the subject; `scripts/release_prefix.sh` — its prefix resolver.
- `scripts/validation/git_env_class_census.py` — the closed-world census of the class.
- `scripts/custody/guards/con653_git_env_census_member_live.sh` — the census-side guard of the same class.
- `scripts/custody/probes/live_artifact_probe.sh` and
  `scripts/custody/probes/live_items.tsv` — the live target driver and its
  per-item DATA row.
- `scripts/custody/record_custody_pairs.sh` — writes the RED/GREEN verdict pair.

## Last verified

2027-01-01 — current artifact `VERDICT: PASS (5 assertions)`; pre-fix blob `3281d92ef^` `VERDICT: FAIL` on `A0` (`target=[] sentinel=[custody-1.2.3 ]`); `record_custody_pairs.sh --check` observed red_rc=1, ctl_rc=0, green 3x exit 0 at class `runtime` with distinct fingerprints (`79c3969b` RED, `8a4a6b86` GREEN).
