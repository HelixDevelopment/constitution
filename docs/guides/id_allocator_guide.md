# Workable-item id allocator guide

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09 |
| Status | active (PROVISIONAL: not yet wired into the engine or `report_item.sh`) |
| Tool | `scripts/workable-items/id_allocator.py` |
| Item | D-27 of the 2026-12-09 filing list; the tracker id is minted by this tool once it lands |

## Table of contents

- [Why](#why)
- [Rule](#rule)
- [Commands](#commands)
- [Reservations](#reservations)
- [Audit](#audit)
- [Membership and id domain](#membership-and-id-domain)
- [Read side effects](#read-side-effects)
- [Departures from the D-27 text](#departures-from-the-d-27-text)
- [Tests](#tests)
- [Limits](#limits)

## Why

The engine allocates an id as `max + 1` over ONE database, the working-tree copy
(`nextID` in `scripts/workable-items/cmd/workable-items/crud.go`). Two vehicles that branch
from one base therefore mint the same numbers. Measured on 2026-12-09: CON-679..682 name items on
`main` while vehicles used the same numbers for other work in commit messages, vehicles minted
CON-695..715 in commit messages, and `audit` finds CON-047 naming two different items in two
database copies on refs.

## Rule

```
candidate = 1 + max( ids of every item in every database copy , reserved ids )
while candidate is MENTIONED anywhere: candidate += 1
```

Tips: the object of every ref (branches, remote-tracking refs, tags, notes; each tip is peeled, so
an annotated tag counts, and a ref or tag that names a tree or a blob is read as text), every
stash entry (the whole `refs/stash` reflog, with each entry's index and untracked commits), and
the HEAD of every registered worktree, this one included, also when the worktree is `prunable` or
`locked` (a detached HEAD is on no ref; revision 4, review round 3 F1b).
Database copies: `docs/workable_items.db` (or `--db-path`) in the tree of every tip that names a
commit or a tree (an annotated tag on a tree counts), plus the working-tree copy of this worktree
and of every MEMBER worktree (see [Membership](#membership-and-id-domain), so another vehicle's
uncommitted items count), plus every `--db FILE` (explicit, read by design wherever it is). The
database path in a tree is looked up with `git ls-tree` for the exact path: a symbolic link there
is BLIND, a directory or submodule there is not a database. Mentions: every database id, every
`CON-N` in a commit object (message and headers, read raw, so a NUL byte or `\x01` in a message
does not end it) reachable from a tip, every `CON-N` in tracked text of a tip tree (each distinct
blob read once; binary blobs skipped), every `CON-N` in an annotated tag object (tag chains
followed), every `CON-N` in a ref name (`feat/CON-0611-x` blocks 611; a name under
`refs/workable-items/reserved/` that is not exactly `<PREFIX>-<N>`, such as `CON-0540.bak`, is
read as a ref name too), every reservation. A number is
matched only when it is not preceded by a letter, digit or `_` and not followed by a digit, so
`XCON-500` is not `CON-500`; a letter suffix (`CON-5000x`) counts as the number (the engine
tolerates suffixes such as `CON-014b`), which only blocks more numbers.

## Commands

```
id_allocator.py next    [--repo DIR] [--prefix CON] [--db-path REL] [--db FILE ...] [--json]
id_allocator.py reserve [same] [--purpose TEXT] [--id ID]
id_allocator.py check   ID [same]
id_allocator.py audit   [same]
```

`next` does NOT reserve: its answer is advisory, and another allocator may take the number before
you use it. Only `reserve` makes a number yours.

Exit codes, by command:

| Exit | `next` | `reserve` | `check ID` | `audit` |
| --- | --- | --- | --- | --- |
| 0 | an id printed | an id reserved and printed | the id is free and every source was read | no collision and every source was read |
| 1 | (never) | `--id`: the id is used, or its ref exists | the id is used or reserved | a collision |
| 2 | cannot determine (below) | cannot determine (below) | not found, but a source was not read (`--no-tree-scan`, or a worktree that cannot be told) | no collision found, but a worktree cannot be told |
| 64 | usage | usage, or `--no-tree-scan` | usage | usage |

Cannot determine (exit 2, never a pass): not a git repository; a git command failed; an object
missing in a partial clone (nothing is fetched); a database copy that cannot be read or has no
`items.atm_id` column; a working-tree database path that is a dangling symbolic link, a directory
or cannot be examined (permissions); a database path in a tree that is a symbolic link; an id
above 2^63-1 in a database copy or a reservation ref; no free id left below 2^63-1; `reserve`
lost 50 reservation races in total; a registered worktree that cannot be told member or not (see
[Membership](#membership-and-id-domain)); any other failure while reading (`BLIND: internal
error`). Usage (exit 64): a bad prefix; a given id that is not `<PREFIX>-<digits>` or is outside
1 .. 2^63-1 (a run of any length is decided, leading zeros dropped); a `--db-path` that is empty,
absolute, or has an empty, `.` or `..` part. A digit run in a commit message, file, tag or ref
name is never a usage error, whatever its length.

`--no-tree-scan` skips tracked text: `next` labels its answer `PARTIAL` (`"partial": true` in
`--json`), `reserve` refuses it, and `check` of a number that the partial scan did not find answers
`UNKNOWN ... (PARTIAL: --no-tree-scan)` with exit 2, never `free` with exit 0 (a number found in a
scanned source is still `USED`, exit 1). `"partial"` is also true when a worktree cannot be told,
and `"worktrees_unknown"` lists each such worktree with its reason.

Every git command runs with the caller's repository-locating variables cleared (`GIT_DIR`,
`GIT_WORK_TREE`, `GIT_INDEX_FILE` and the rest of `CL_GIT_SCRUB_VARS`), so under a git hook the
tool reads and reserves in `--repo`, never in the repository the hook belongs to.

Typical vehicle use:

```
id=$(scripts/workable-items/id_allocator.py reserve --purpose "D-27 allocator")
scripts/workable-items/bin/workable-items add --id "$id" ...
```

## Reservations

`reserve` stores a JSON note (id, purpose, tool) as a git blob and creates
`refs/workable-items/reserved/<ID>` with `git update-ref --stdin` `create`. Git refuses `create`
when the ref exists, so two allocators that pick one number cannot both win; the loser moves to
the next number and never overwrites the winner's ref. Only a LOST RACE spends the retry budget
(50); skipping a number that is already used or mentioned costs nothing (review round 2, S6: a
lost race followed by a run of mentioned numbers used to exhaust the budget). Running out of the
budget is contention, exit 2 (`BLIND: contention: lost 50 reservation races; nothing reserved`;
the count is the total of lost races in one run, not consecutive ones), not a refusal. Refs live in the repository's common
directory, so every worktree of one repository sees every reservation. Reservations are never
released (ids are never reused, §11.4.54).

## Audit

`audit` groups the rows of one id across every database copy. Two rows are the same item when
their titles are equal after removing trailing parenthesised notes (for example
`(implemented, PROVISIONAL-DONE)`) and folding whitespace, or when they carry one `created_at`
that is unique within each row's copy. A `created_at` that several rows of ONE copy carry is a
batch stamp and never an identity (measured by the round-2 reviewer: one `created_at` shared by 5
different items in one copy). The relation is closed transitively (union-find), so the verdict
does not depend on the order of the copies. More than one group is a collision, exit 1.

Over-merge (review round 2, S5): an equal `created_at` can still join two different items that
were created in the same second, and transitively bridge a third. Such a merge is never silent:
every id whose identity rests on a `created_at`-only link between different titles is printed as
`ADVISORY <id>: one item only by an equal created_at: 'a' ~ 'b'` (`"advisories"` in `--json`),
and does not change the exit code. Measured by the reviewer on 2026-12-09: CON-624 and CON-640
were merged only by `created_at`; CON-624's stamp is shared by 5 items in one copy, so revision 3
reports it as a collision instead (re-measurement on the real repository is owed, see Limits).
A genuinely different item that shares a title is still reported as the same item (UNCONFIRMED
whether any such pair exists).

## Membership and id domain

Membership has THREE outcomes (revision 4, review round 3 F1). For every entry of
`git worktree list --porcelain -z` other than this worktree (paths are read NUL-separated and
decoded with `os.fsdecode`, so a path may hold a newline or bytes that are not UTF-8):

| Outcome | When | What the tool does |
| --- | --- | --- |
| member | git, run inside the listed path, reports this repository's common directory AND that path as its top level | its working-tree database copy is read |
| not a member (proven) | a bare entry; a `prunable` entry whose path is absent or holds no `.git` link; git there reports another common directory (the path now holds another repository) or another top level (per-worktree `core.worktree` points elsewhere) | counted in `sources.worktrees_not_members`, named on stderr (`note: worktree ... is not a member`), never opened |
| cannot tell | a registered, not `prunable` entry whose path is absent (a `locked` worktree on a drive that is not mounted); a path or its `.git` link that cannot be examined (permissions; git also marks a directory it cannot enter `prunable`, so `prunable` alone is no proof); git failing inside the path (dubious ownership, an unreadable `.git` link); a registration directory `<common>/worktrees/<id>` that `git worktree list` does not list (its `gitdir` file cannot be read or is gone) | counted in `sources.worktrees_unknown`, named on stderr (`CANNOT TELL: worktree ...: reason`) and in `"worktrees_unknown"` |

A worktree that cannot be told may hold a database copy with ids, so it is never treated as free:
`next` and `reserve` exit 2; `check` exits 1 when the id is found anyway and 2 otherwise; `audit`
exits 1 when it finds a collision anyway and 2 otherwise. The current worktree and `--db` files are
members by definition. A relative `gitdir` (`worktree.useRelativePaths`) is resolved against its
registration directory.

Id domain: ids are 1 .. 2^63-1, the engine's `nextID` range (int64). Every digit run is bounded
by `parse_digits()` BEFORE it is converted (leading zeros dropped, then more than 19 significant
digits is above the bound), so a run of any length is decided without reaching Python's
4300-digit `int()` limit, and `CON-<4400 zeros>9` is 9 in a message, a given id and a database row
alike (revision 4, review round 3 F2). One bound is applied at every input and output: a database
row or a reservation ref above it is BLIND naming the source; an id
given to `check` or `reserve --id` above it is a usage error; a free-text mention above it (tracked
fixtures such as `CON-99999999999999999999`) cannot collide with an issuable id, so it is dropped
and counted in `sources.mentions_out_of_range`; `next` and `reserve` never print or reserve an id
above it (exit 2 when none is left).

## Read side effects

Every database is opened read-only through a URI built with `pathlib` (`Path.resolve().as_uri()`
plus `?mode=ro`), so `#`, `?` and `%` in a path are percent-encoded (round 2, S3: an unquoted `#`
cut the path and made sqlite create a file named `wt` read-write). The read is NOT
file-leaving-free: opening a database that is in WAL mode (this repository's is) can leave `-wal`
and `-shm` files next to it, including in another worktree (measured by the round-2 reviewer,
sqlite 3.46.1). `immutable=1` is deliberately not used, because it would hide rows that are still
only in the WAL file of a live writer.

Every git command runs with `GIT_NO_LAZY_FETCH=1` (git 2.44 or later): in a partial clone an object
that is not present is BLIND, never fetched from the promisor remote. A database row whose
`atm_id` is stored as a BLOB is decoded and counted like a text id; a row whose `atm_id` is NULL
or has another prefix is counted in `sources.database_rows_without_id`.

## Departures from the D-27 text

1. D-27 says "1 + max over ... any `CON-N` in commit messages or tracked text, fixture ranges
   excluded". Tracked text holds fixtures up to `CON-99999999999999999999` and examples such as
   `CON-2100`, and no list of fixture ranges exists. The tool instead lets free-text mentions
   BLOCK their exact number without raising the maximum. No mentioned number is ever issued, so
   no fixture list is needed; the cost is that numbering has gaps wherever a number was mentioned
   before it was issued. This departs from gap-free numbering; whether the operator accepts it is
   operator question Q10.
2. Wiring is owed: the engine's `add --prefix` and `scripts/reporting/report_item.sh` still use
   the single-database rule. Until they call this tool (or take `--id` from it), a vehicle must
   call `reserve` itself.
3. Reservations are local to one repository's refs. Sharing them across clones needs the
   `refs/workable-items/reserved/*` refs pushed and fetched; that is owed and was not done.
4. D-27 asks for a gate that "fails any id used for two items". `audit` covers only part of it:
   it compares database copies, with a heuristic identity rule (above); an id reused in commit
   messages or text for another item is not detected; and it is a command, not a registered CM
   gate. The gate is owed.
5. `scripts/workable-items/remint_ids.py` (line 1260 at the time of writing) still picks new ids
   as `max over the target database + 1`. That rule can hand out a number this tool would refuse
   (one reserved, or mentioned in a commit message or another ref's database). Until re-minting
   takes its numbers from `id_allocator.py reserve`, a re-mint can reintroduce the collision this
   tool prevents. The integration is owed.

## Tests

- `scripts/workable-items/tests/test_id_allocator.py`: hermetic tests over a throwaway repository
  that reproduces the vehicle-and-main collision, including the old rule's collision
  (characterisation), concurrent reservations, a race loser, a second worktree, an unreadable
  database (BLIND) and usage errors. HOME is never changed; git global and system config are off.
- `scripts/workable-items/tests/test_id_allocator_mutation.sh`: paired mutations (§1.1) listed in
  `scripts/workable-items/tests/id_allocator_mutants.py`, each must make a named test fail: the
  author's M1-M8 (revision 1), R2-* (revision 2, the answer to review round 1), R3-*
  (revision 3, the answer to review round 2) and R4-* (revision 4, the answer to review round 3);
  the reviewer mutants RM1-RM6 (review round 1), RV1-RV6 (review round 2) and RX1-RX4 (review
  round 3; RX2 ported because its site no longer exists, see `id_allocator_mutants.py`).
  `--full` runs the WHOLE suite against every mutant instead of its named tests.
  Remote-tracking refs are covered by a hermetic bare-remote test, not by the real-refs run.
- `scripts/workable-items/tests/test_id_allocator_real.sh`: read-only run over this repository's
  real refs, checked with independent instruments and control needles.

## Limits

Shapes still NOT read (an id that lives only there can be issued again):

- text or a database in a tree that is in no tip (a file deleted before the current tips; older
  blobs of a file);
- commits reachable only from a reflog other than `refs/stash` (for example a reset branch);
- unreachable (dangling) objects;
- a database copy that is in no tip, in no member worktree and not passed with `--db` (for example
  in a separate clone), and reservations of another clone (not pushed or fetched);
- ids written only in uncommitted text files.

Decisions that err on the side of BLIND (they stop allocation until a human looks):

- a registration that `git worktree add` is still creating is a registration git may not list
  yet, so it can read as "cannot tell" for that moment (UNCONFIRMED: not measured);
- any worktree that cannot be told stops `next` and `reserve` for every vehicle of the repository
  until it is mounted, repaired, or pruned with `git worktree prune`.

Branches with no behavioural test: `git` reporting no top level inside a path whose common
directory matched (no fixture that reaches it was found; it answers "cannot tell"); the catch-all
`BLIND: internal error` (no input that reaches it is known after revision 4); a reservation ref
whose name holds a digit run longer than a file name allows (refs are files, so such a ref cannot
be created; `parse_digits` is tested directly).

Measured figures: the round-2 reviewer re-measured revision 2 on this repository on 2026-12-09:
298 refs, 2973 commits, 99 distinct tip trees, 46 worktrees, 50 database copies, about 15.6 s of
wall time (one host, one run, not a guarantee; the revision-1 figures of 669 refs and 25 copies
were from another state of the repository). Revision 3 was NOT re-measured on the real
repository: opening the other worktrees' WAL databases leaves side files in them (above), and the
round-3 work was not allowed to touch other worktrees; the re-measurement is owed.

The review convergence records are
[`docs/findings/id_allocator_convergence_round3.md`](../findings/id_allocator_convergence_round3.md)
(revision 3) and
[`docs/findings/id_allocator_convergence_round4.md`](../findings/id_allocator_convergence_round4.md)
(revision 4).
