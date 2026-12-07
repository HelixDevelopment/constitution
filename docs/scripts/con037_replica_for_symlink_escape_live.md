# con037_replica_for_symlink_escape_live.sh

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

The LIVE regression guard for CON-037. `replica_for` (the R6 mutation runner's
synthetic-tree builder) replicated the tests tree with `symlinks=True`, so a link
in the replica stayed a link, and the caller's mutation write
(`open(os.path.join(root, target), "w")`) followed it OUT of the replica and
edited the real tree — which the runner's own header forbids.

Loading the runner or reading its exit code cannot see this. The honest
observation is to run the DEPLOYED runner's own EXTRACTED `replica_for` against a
replica carrying a real symlink, perform the runner's own mutation write, and
then look at the file OUTSIDE the replica.

## Prerequisites

- `python3` (3.9+) on `PATH`; a writable `$TMPDIR`.
- `--artifact` points at the R6 mutation runner under test
  (`test_fastcycle_r6_mutations.sh`); the CON-037 custody pair points it at the
  artifact the live deployment target installed.
- The runner's `replica_for` and `_refuse_symlinked_target` are extracted from
  its embedded `<<'PYEOF'` python block with `ast`, exactly as the repository's
  own `test_replica_for_symlink_guard.sh` does — never a re-implementation.

## Usage examples

```bash
bash scripts/custody/guards/con037_replica_for_symlink_escape_live.sh

bash scripts/custody/record_custody_pairs.sh --item CON-037 --evidence-class runtime \
  --runtime-probe "env CUSTODY_LIVE_ITEM=CON-037 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

## Edge cases

- **The deployed runner carries no extractable `replica_for`** (a different
  heredoc marker, or the function renamed) — exit 2: nothing ran, so a PASS
  would be a bluff.
- **The planted symlink is not a symlink** (a filesystem or `TMPDIR` that
  refuses `os.symlink`) — `L3`, the control needle, FAILs and the verdict is a
  refusal: without a real escape the station cannot test one.
- **A regular target is not written** — `L2` FAILs and invalidates `L1`: a
  `replica_for` that never builds cannot demonstrate that its refusal is a
  symlink check.
- **No symlink is ever planted in the repository** — the whole station lives
  under `$TMPDIR` and is removed with `safe_rm_rf`.

## Internal behaviour

1. Extracts `replica_for` and (when present) `_refuse_symlinked_target` from the
   DEPLOYED artifact and executes those exact definitions against a synthetic
   `cycle/`, `lib/` and `tests/` tree.
2. `L3` — control needle: a write through the planted link DOES change the file
   outside the tree on this filesystem.
3. `L1` — the defect: driving a symlinked mutation target leaves the outside
   file untouched (the fixed runner refuses with `REFUSED (CON-037)`).
4. `L2` — positive control: a regular target is replicated and the mutation
   write lands inside the replica.
5. One `PASS`/`FAIL` line per assertion plus a `SUMMARY` line, then a
   `VERDICT:` line carrying the artifact sha256.

## Related scripts

- `scripts/fastcycle/tests/test_fastcycle_r6_mutations.sh` — the artifact
  (`replica_for`, `_refuse_symlinked_target`).
- `scripts/fastcycle/tests/test_replica_for_symlink_guard.sh` — the
  repository's own regression suite and the source of the extraction technique.
- `docs/qa/con037_con038_con041_closure_2026_12_07/README.md` — the closure
  evidence and its §1.1 mutation.
- `scripts/custody/probes/live_artifact_probe.sh` and
  `scripts/custody/probes/live_items.tsv` — the live target driver and the
  CON-037 DATA row.
- `docs/scripts/record_custody_pairs.md` — the custody harness guide.

## Last verified

2026-12-06 — RED on the pre-fix artifact (`eee625ce^`): the mutation write
followed the symlink and changed the file outside the replica, so `L1` FAILs
while `L3` and `L2` PASS; guard rc 1. GREEN on the current artifact: `REFUSED
(CON-037): the mutation target … is a symlink in the replica`, outside file
untouched, all three PASS, guard rc 0. Recorded as a runtime-class pair in
`docs/qa/custody/CON-037/` (red fp `runtime:92a26dc4…`, green fp
`runtime:dd1502a0…`).
