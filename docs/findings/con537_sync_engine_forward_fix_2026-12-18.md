# CON-537 sync-engine forward fix: review findings, what changed, what is owed

**Revision:** 1
**Last modified:** 2026-12-18T00:00:00Z

Source: independent review `sync_up` of 2026-12-18 (NO-GO on the first CON-537 engine change). Operator decision
2026-12-18: review the engine first, then the oracle rows ("Way A").

## CON-537 status

The tracker item CON-537 is still `Queued` (`docs/Issues.md`). This change does not edit the tracker database and
does not move the status; closing it needs the verification job and the review GO.

## Fixed here (F1-F5, F8, test gaps)

- F1 a FIFO at a tracked path hung the engine: the hash now runs through `fs_blob_sha` inside the path-access
  layer (`O_NONBLOCK`, `fstat`, `S_ISREG`); a FIFO, socket, device or directory is never opened.
- F2 `git status --porcelain=v1 -z --untracked-files=no` (new `CHANGED_ARGS`); anything that cannot be compared
  counts as NOT settled.
- F3 a symlink with a non-UTF-8 target no longer raises (`surrogateescape`).
- F4 the surviving mutants are now killed (`CF01`-`CF11` in `tests/sync/test_mutations.py`).
- F5 the gate `CM-SYNC-UPSTREAMS-FF-ONLY` is green again on the new engine, with oracle rows for the two new call
  sites and an inline rule R5 (every filesystem access inside the path-access layer).
- F8 the reformat `d98a1794` had broken 26 exact-text anchors of the gate's mutation test; 27 anchors were re-cut
  here (one more became ambiguous with this change). Per §11.4.302 this is recorded as its own owed item below.

## UNFILED-owed (to be filed through the reporting engine, not by hand in the database)

1. F6 (process-doc): a live mutant sat on `main` for about 8 minutes, and the revert plus the engine edit sit under
   an unrelated commit subject. Owed: a note in the delivery record; no code change.
2. F7 (nit): `hashlib.new` was on the gate's allow-list wider than needed, and a rename branch was dead. The
   allow-list now names `hashlib.sha1` and `hashlib.sha256` only; the rename-source handling is now live and tested.
3. F8 as its own item (§11.4.302): reformatting a file that a gate's mutation test anchors on without re-running
   that test. Owed: a check that a commit touching a gate's mutation-test anchor files runs that test.

## Stated limits

- Evidence is host-only and fixture-driven (local repositories under a temp directory).
- An untracked file is never blamed: git refuses to overwrite one, and a user creates them too.
- `fs_blob_sha` re-checks the open descriptor with `fstat`; a swap between the kind check and the open is
  narrowed, not closed.
