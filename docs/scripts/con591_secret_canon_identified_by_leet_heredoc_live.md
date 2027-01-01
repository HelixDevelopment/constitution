# con591_secret_canon_identified_by_leet_heredoc_live.sh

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

The LIVE regression guard for CON-591: the shared credential primitive `scripts/workable-items/secret_canon.py` missed secrets because an unquoted `IDENTIFIED BY` value, heredoc values and leet or rot13 key names were not read. The defect is the primitive's own `hits()` decision, so this guard loads the artifact as a real python3 module through `lib/secret_canon_cases.py` and reads `hits()` on obviously fake values assembled from fragments. The fix is in `a576b2c6`.

Layer (§11.4.226(1)): a `Bug` whose defect is a false negative of a real decision, recorded at `runtime` class because the artifact is deployed by a live target and fingerprinted there (§11.4.289(D)).

## Prerequisites

- `bash`, `python3` (3.9+), `sha256sum`.
- The repository it belongs to, for `scripts/custody/guards/lib/secret_canon_cases.py`.

## Usage examples

```bash
# grade this repository's own file (the GREEN direction)
bash scripts/custody/guards/con591_secret_canon_identified_by_leet_heredoc_live.sh

# grade the pre-fix blob (the RED direction)
git show a576b2c6^:scripts/workable-items/secret_canon.py > /tmp/pre_artifact
bash scripts/custody/guards/con591_secret_canon_identified_by_leet_heredoc_live.sh --artifact /tmp/pre_artifact

# observe the pair without writing anything (the recorded run omits --check)
bash scripts/custody/record_custody_pairs.sh --check --item CON-591 --evidence-class runtime \
  --runtime-probe "env CUSTODY_LIVE_ITEM=CON-591 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

## Edge cases

- The artifact defines no `hits()` → `E0` fails.
- A plain credential assignment is not read (`N0`) or prose naming the word is read (`N1`) → the instrument is dead or arms everything.
- A property tail (`password_name`, `password_expires`) or a multi-line heredoc must stay unread → the golden-FALSE cases fail if the fix over-fires.
- Two consecutive observations disagree → `N3` fails.

## Internal behaviour

1. Resolve the repository and the shared case runner.
2. Check the identity needle `E0`.
3. Run `lib/secret_canon_cases.py --artifact <artifact> --item 591` and compare each `hits()` answer with the expected one.
4. Run it twice (`N3`), print `VERDICT: PASS` only when every case passed.

## Related scripts

- `scripts/workable-items/secret_canon.py` — the subject.
- `tests/workable_items/test_secret_canon.py` — the primitive's own suite.
- `scripts/custody/guards/lib/secret_canon_cases.py` — the shared case runner (CON-590 and CON-591).
- `scripts/custody/probes/live_artifact_probe.sh` and `scripts/custody/probes/live_items.tsv` — the live target driver and its per-item DATA row.
- `scripts/custody/record_custody_pairs.sh` — writes the RED/GREEN verdict pair.
- `scripts/custody/guards/lib/guard_paths.sh` — the shared repository resolver.

## Last verified

2027-01-01 — the current primitive `VERDICT: PASS`; the pre-fix blob `a576b2c6^` `VERDICT: FAIL`; `record_custody_pairs.sh --check` observed the pair through the live target at class `runtime`.
