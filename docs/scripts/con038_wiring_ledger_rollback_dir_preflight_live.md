# con038_wiring_ledger_rollback_dir_preflight_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:33:28Z |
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

The LIVE regression guard for CON-038. `wiring_ledger.py rollback` promises that
a preflight refusal leaves the project byte-identical. Its restore preflight
proved only that each backed-up path's PARENT was writable, never the LEDGER
files' own directory, so on a project whose `.constitution/` state directory is
not writable the rollback APPLIED its plan — restoring files, unlinking rows —
and only then failed writing the ledger, leaving a half-rolled-back project.

The pre-fix run's exit status is whichever the interpreter takes on a
`PermissionError`, so no fixed exit code identifies the defect. The honest
observation is to run the DEPLOYED module against a real project with a
genuinely unwritable ledger directory and then look at what is on disk.

## Prerequisites

- `python3` (3.9+) on `PATH`; a writable `$TMPDIR`.
- `--artifact` points at the `wiring_ledger.py` under test; the CON-038 custody
  pair points it at the artifact the live deployment target installed.
- The station needs a real ledger before the backup: the rollback preflight only
  reaches the ledger directory once the backup holds a ledger copy, so the guard
  `record`s a row (`--producer installer --kind file`) and then `backup`s.

## Usage examples

```bash
bash scripts/custody/guards/con038_wiring_ledger_rollback_dir_preflight_live.sh

bash scripts/custody/record_custody_pairs.sh --item CON-038 --evidence-class runtime \
  --runtime-probe "env CUSTODY_LIVE_ITEM=CON-038 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

## Edge cases

- **`chmod 500` did not actually deny a write** (for example when running as a
  user that bypasses the permission bits) — `L3`, the control needle, FAILs and
  the verdict is a refusal: without an unwritable directory the station cannot
  reproduce the defect.
- **The backup cannot be made** — exit 2: the rollback below cannot be
  exercised.
- **The writable-ledger rollback does not restore** — `L2` FAILs and invalidates
  `L1`, because an artifact whose plan never applies cannot show that its
  refusals are clean.
- **Cleanup** restores `u+rwX` on the station before removing it, or a mode-500
  directory would make the station undeletable.

## Internal behaviour

1. Builds a `mktemp` station with a constitution `--root` and two fresh project
   directories, each holding one tracked file plus a ledger row.
2. Records a row and takes a real backup, then stages the two things rollback
   acts on: a drifted tracked file and a file created after the backup.
3. `L3` — control needle: after `chmod 500 .constitution` a direct write there is
   REFUSED, so the precondition is real.
4. `L1` — the defect: the rollback exits 3 and the project is byte-identical to
   its pre-rollback state (sha256 of both files compared before and after).
5. `L2` — positive control: the identical rollback plan exits 0 and restores the
   tracked file when the ledger directory IS writable, so `L1`'s "nothing
   changed" is a refusal and not an empty plan.
6. One `PASS`/`FAIL` line per assertion, then a `VERDICT:` line carrying the
   artifact sha256.

## Related scripts

- `scripts/constitution_ext/wiring_ledger.py` — the artifact
  (`_need_writable_dir`, `Ledger.rollback`, rule `W-ledger-dir-writable`).
- `docs/qa/con037_con038_con041_closure_2026_12_07/README.md` — the closure
  evidence and its §1.1 mutation.
- `scripts/custody/probes/live_artifact_probe.sh` and
  `scripts/custody/probes/live_items.tsv` — the live target driver and the
  CON-038 DATA row.
- `docs/scripts/con041_backup_refusal_leaves_no_state_live.md` — the sibling
  guard on the same module.
- `docs/scripts/record_custody_pairs.md` — the custody harness guide.

## Last verified

2026-12-06 — RED on the pre-fix artifact (`96574e36^`): the rollback restored
the drifted file and then failed on the ledger write, so `L1` FAILs ("rc 3 and
changed the project", `refused: Permission denied`) while `L3` and `L2` PASS;
guard rc 1. GREEN on the current artifact: `refused: cannot restore ledger file
wiring.json: … is not a writable directory (nothing was changed)`, project
byte-identical, all three PASS, guard rc 0. Recorded as a runtime-class pair in
`docs/qa/custody/CON-038/` (red fp `runtime:f4018565…`, green fp
`runtime:0a7ddbe3…`).
