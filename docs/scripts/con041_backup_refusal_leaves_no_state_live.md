# con041_backup_refusal_leaves_no_state_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T19:09:04Z |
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

The LIVE regression guard for CON-041. `wiring_ledger.py backup` promises
`rc 3 refused (nothing was changed)`, but the pre-fix module validated its
arguments AFTER it had created state: `key(True)` creates `.constitution/` and
the per-checkout `extensions.state/key`, and `ensure_gitignore()` writes
`.constitution/.gitignore`. A refused backup therefore left that state in the
consumer's project — measured on the pre-fix artifact as
`./.gitignore` and `./extensions.state/key` left behind by a rejection.

The exit code is correct in both revisions, so no exit-code observation can see
the defect. The only honest observation is to run the DEPLOYED module against a
real project directory and then look at what is on disk: a live side-effect
measurement, not a reading of the source.

## Prerequisites

- `bash`, `python3`, `mktemp`, `sha256sum`.
- `scripts/lib/safe_rm.sh` — the sanctioned delete helper the guard cleans its
  station with (§11.4.287).
- The ledger runs standalone (standard library only), so no support tree has to
  travel with the deployed artifact.

## Usage examples

```bash
# the artifact the live target installed (what the custody harness invokes)
bash scripts/custody/guards/con041_backup_refusal_leaves_no_state_live.sh \
  --artifact /tmp/constitution-custody-live/CON-041/scripts/constitution_ext/wiring_ledger.py

# the working-tree module, for a manual look
bash scripts/custody/guards/con041_backup_refusal_leaves_no_state_live.sh
```

## Edge cases

- **The artifact is absent, unreadable, or `python3` is missing** — exit 2 before
  any observation.
- **The refusal path is not reached** (the module accepts the directory instead
  of refusing it) — `E0` FAILs and the verdict is a refusal: the state measured
  afterwards would not be the state a refusal left.
- **A legitimate backup cannot run** — `L2` FAILs, which invalidates `L1`: an
  artifact that never writes cannot demonstrate that its refusals are clean.
- **The read-only control refuses for a different reason** ("Permission denied"
  rather than "neither a file nor a symlink") — that is expected and is not a
  defect: `L3` asserts only that the refusal exits 3 and leaves no state, which
  is what makes "absent" achievable without the fix.
- **The log of the read-only run** is written OUTSIDE the project directory,
  because a mode-500 project cannot hold a log of its own run.
- **Cleanup** restores the mode the read-only case dropped before removing the
  station, or the station could not be deleted.

## Internal behaviour

1. Builds a `mktemp` station with a constitution `--root` and three fresh
   project directories, each holding one real file and one directory.
2. `E0` — control needle: `backup --path <directory>` is REFUSED with rc 3 and a
   `refused:` line, so the refusal path is genuinely reached.
3. `L1` — the defect: after that refusal the project must hold no
   `.constitution` state; the FAIL branch names every entry that was left.
4. `L2` — positive control: a legitimate `backup --path ok.txt` exits 0 and
   materialises `.constitution` and `.constitution-install-backup`, so `L1`'s
   absence is not the absence of a module that never writes.
5. `L3` — negative control: the same refusal in a mode-500 project directory
   exits 3 and leaves nothing, so an absent `.constitution` is achievable
   without the fix and `L1`'s finding is caused by the validation ordering.
6. One `PASS`/`FAIL` line per assertion, then a `VERDICT:` line; every
   verdict-bearing line carries its case id (§11.4.50 comparability).
7. The station is removed on exit through `safe_rm_rf`; nothing outside it is
   written.

## Related scripts

- `scripts/custody/probes/live_artifact_probe.sh` — the probe whose live target
  supplies `--artifact` here.
- `scripts/custody/probes/live_items.tsv` — the per-item DATA row for CON-041.
- `scripts/constitution_ext/wiring_ledger.py` — the artifact, whose module
  docstring states the `rc 3 refused (nothing was changed)` contract this guard
  holds it to.
- `docs/design/extension_engine_ownership_redesign.md` — the ownership design
  (section 5.2, backup / rollback).
- `docs/scripts/record_custody_pairs.md` — the custody harness guide.

## Last verified

2026-12-06 — RED on the pre-fix module (`eee625ce^`, sha256 `fbcbb945…`): `L1`
FAILs, the refused backup left `./.gitignore ./extensions.state
./extensions.state/key` behind, while `E0`, `L2` and `L3` pass. GREEN on the
current artifact (sha256 `0a7ddbe3…`): all four assertions PASS and the refusal
leaves nothing. Recorded in `docs/qa/custody/CON-041/{red.txt,green.txt}`.
