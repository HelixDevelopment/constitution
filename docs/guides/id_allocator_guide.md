# Workable-item id allocator guide

| Field | Value |
| --- | --- |
| Revision | 2 |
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

Database copies: `docs/workable_items.db` (or `--db-path`) at the tip of every ref (branches,
remote-tracking refs and tags; each tip is peeled, so an annotated tag counts, and a tag that names
a tree or a blob is read as text instead of failing), plus the working-tree copy of EVERY worktree
of the repository (`git worktree list`, so another vehicle's uncommitted items count), plus every
`--db FILE`. Mentions: every database id, every
`CON-N` in a commit message reachable from any ref, every `CON-N` in tracked text of any ref tip
(each distinct blob is read once; binary blobs are skipped), every reservation. A number is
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

Exit codes: 0 ok; 1 refused (`check`: the id is used or reserved; `reserve --id`: used; `audit`:
a collision); 2 cannot determine (not a git repository, a git command failed, a database copy that
cannot be read) and 2 is never a pass; 64 usage. `--no-tree-scan` skips tracked text: `next`
labels its answer `PARTIAL` (`"partial": true` in `--json`), `reserve` refuses it, and `check` of a
number that the partial scan did not find answers `UNKNOWN ... (PARTIAL: --no-tree-scan)` with exit
2, never `free` with exit 0 (a number found in a scanned source is still `USED`, exit 1).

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
the next number and never overwrites the winner's ref. Refs live in the repository's common
directory, so every worktree of one repository sees every reservation. Reservations are never
released (ids are never reused, §11.4.54).

## Audit

`audit` groups the rows of one id across every database copy. Two rows are the same item when
their `created_at` is equal, or their titles are equal after removing trailing parenthesised notes
(for example `(implemented, PROVISIONAL-DONE)`) and folding whitespace. The relation is closed
transitively (union-find), so the verdict does not depend on the order of the copies. More than one
group is a collision, exit 1. This identity rule is a heuristic: a genuinely different item that happens to
share a title is reported as the same item (UNCONFIRMED whether any such pair exists).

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
  author's M1-M8, the review-round-1 reviewer mutants RM1-RM6 (verbatim) and R2-* for the round-2
  fixes. Remote-tracking refs are covered by a hermetic bare-remote test, not by the real-refs run.
- `scripts/workable-items/tests/test_id_allocator_real.sh`: read-only run over this repository's
  real refs, checked with independent instruments and control needles.

## Limits

- A database copy that is in no commit, not in a worktree of this repository and not passed with
  `--db` (for example in a separate clone) is invisible.
- Ids written only in uncommitted text are invisible.
- A full scan of this repository on 2026-12-09 (669 refs, 2970 commits, 157 tip trees, 25
  database copies) took about 17 s of wall time with each distinct blob read once (it took about
  three minutes with `git grep` over every tip tree). One host, one run: not a guarantee.
