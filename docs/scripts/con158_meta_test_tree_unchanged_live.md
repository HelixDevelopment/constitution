# con158_meta_test_tree_unchanged_live.sh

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

The LIVE regression guard for CON-158. `scripts/validation/meta_test_verification.sh` renamed the real
`submodules/verification` directory in place and ran `sed -i` on the tracked
`run_verification.sh` with no trap, so the checked tree was not the committed tree
between a change and its restore. The fix (`5b34751b0`) mutates a scratch root
under `$TMPDIR` only.

The guard runs the deployed meta-test on a throwaway constitution tree and polls
that tree every 10 ms; the defect is the tree ever being seen not pristine. It
never greps the source, because the pre-fix and the fixed file mention the same
mutations. Layer (§11.4.226(1)): a `Bug` whose defect is a real process's effect on
a real tree, recorded at `runtime` class.

## Prerequisites

- `bash`, `git`, `timeout`, `cmp`, `sha256sum`, `mktemp`.
- The repository it belongs to, for `scripts/validation/run_verification.sh` and
  `scripts/lib/safe_rm.sh`; resolved through `scripts/custody/guards/lib/guard_paths.sh`.

## Usage examples

```bash
# grade this repository's own file (the GREEN direction)
bash scripts/custody/guards/con158_meta_test_tree_unchanged_live.sh

# grade the pre-fix blob (the RED direction)
git show 5b34751b0^:scripts/validation/meta_test_verification.sh > /tmp/pre_meta.sh
bash scripts/custody/guards/con158_meta_test_tree_unchanged_live.sh --artifact /tmp/pre_meta.sh

# the recorded pair, through the live target
bash scripts/custody/record_custody_pairs.sh --item CON-158 --evidence-class runtime \
  --runtime-probe "env CUSTODY_LIVE_ITEM=CON-158 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

## Edge cases

- The artifact names neither `run_verification.sh` nor `submodules` → `E0` fails.
- The fake tree's own gate fails before any mutation → `C0` fails (the sandbox is broken).
- The watcher cannot see a renamed submodule (`N0`) or flags an untouched tree (`N1`) → the
  guard fails rather than report a polarity it could not observe.
- A non-zero exit of the meta-test on the fake tree → `A0a` fails.

## Internal behaviour

1. Build a fake constitution tree (git repo, the real gate, one directory per required submodule) and install the artifact in it.
2. Check the gate passes in it (`C0`), and that the watcher calls an untouched tree pristine (`N1`) and a tree with a renamed submodule not pristine (`N0`).
3. Run the artifact in the background with `TMPDIR` in the station; poll the tree every 10 ms and record whether it was ever not pristine (`A0b`); require exit 0 (`A0a`).
4. Repeat once (`N2`, §11.4.50); remove the station through `safe_rm_rf`.

## Related scripts

- `scripts/validation/meta_test_verification.sh` — the subject.
- `scripts/validation/run_verification.sh` — the gate it exercises.
- `scripts/validation/test_meta_test_verification_r1_regression.sh` — the item's own regression test.
- `scripts/custody/probes/live_artifact_probe.sh` and
  `scripts/custody/probes/live_items.tsv` — the live target driver and its
  per-item DATA row.
- `scripts/custody/record_custody_pairs.sh` — writes the RED/GREEN verdict pair.

## Last verified

2027-01-01 — current artifact `VERDICT: PASS (7 assertions)`; pre-fix blob `5b34751b0^` `VERDICT: FAIL` on `A0b`; `record_custody_pairs.sh --check` observed red_rc=1, ctl_rc=0, green 3x exit 0 at class `runtime` with distinct fingerprints (`5586ac56` RED, `fd3d73a3` GREEN).
