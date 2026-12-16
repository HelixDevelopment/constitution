# id_allocator, structural replacement v2, round 1

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-16 |
| Status | active |
| Roadmap item | CON-2001 |

The previous vehicle ended NO-GO at round 5 of 5. This vehicle starts from `09bf1c1a` with a new
round budget and replaces the failing mechanism instead of patching the reported instances.

## The class (§11.4.201(6), §11.4.273)

A reader (pragma, git listing, catalogue query, file read) returns nothing, or less than the truth,
and the tool reads that as "nothing there". An id that exists is then issued again.

## Decisions

1. No empty or partial answer is trusted without a control that shows the reader can see; what
   cannot be proven is BLIND (exit 2). The controls, per source, are listed in the guide, section
   "Platform floors and reader controls".
2. Where two independent readers exist their answers are compared (table list and `sqlite_schema`,
   rows and `count(*)`, `for-each-ref` and the ref files or `show-ref`, tree walk and `ls-tree`,
   `log -g` and the reflog file, parents and `rev-list --parents`).
3. Floors are declared and enforced: sqlite 3.37.0, git 2.44, Python 3.11. A floor is not the proof;
   the controls are (an sqlite that reports 3.45.1 and lacks `PRAGMA table_list` is refused by the
   control, not by the floor).

## Enumeration of read sites

`READ_SITES` in `tests/test_id_allocator.py` lists every function of the tool that calls a reading
primitive. `test_vis_census_every_read_site_is_declared` harvests those functions from the syntax
tree and fails on an undeclared or stale entry. Each entry is either `tested` (a test replaces the
reader with one that returns nothing or less and asserts refusal) or `out` with the written reason.

## Review r10 findings

| Finding | Status | Evidence |
| --- | --- | --- |
| F1, table list silently empty | closed | `f1_repro_uncommitted_id.txt`: with the emulated old library the previous tool issues CON-002, which exists; the new tool is BLIND |
| F2, dangling symbolic reservation ref | closed (files ref format; reftable limit below) | `f2_repro_dangling_symref.txt`: previous tool `next` answers CON-002 rc 0; new tool: BLIND naming the ref; `reserve` writes with `--no-deref` |
| F3, dead code in r13 tests | closed | the three reported sites in `test_id_allocator.py` |
| F4, guide names the wrong pragma, no sqlite floor | closed | guide |

Evidence directory (host): `/mnt/DATA7TB/claude-tmp/reviews/ida_v2_r1/`.

## Mutation testing

319 paired mutants in `tests/id_allocator_mutants.py`, each run with only the tests it names,
fail-fast, by a scratch driver (sqlite 3.46.1). The repository runner
`test_id_allocator_mutation.sh` was NOT run to completion (its baseline alone exceeded 30 minutes).

- 35 new or ported mutants: 33 killed at first; 2 survivors, killed after two added tests
  (`mutants_v2.txt`).
- 284 other mutants: 281 killed at first; 3 survivors (`mutants_rest.txt`), then:
  - `R4-presence-unexaminable-is-absent`: the listing cross-check masked the first reader. The test
    now also calls the first reader alone; killed.
  - `R11-stored-null-rows-keyed-by-rowid`: the stored-NULL proof read the column twice and the second
    read masked the first. The redundant read is removed; killed on 3.46.1 and 3.53.1.
  - `X8-first-null-column-only`: its tests are skipped on 3.46.1 (they need sqlite 3.48); killed on
    3.53.1.
- After the removal of the redundant read, only the mutants of the stored-NULL proof that name it
  were re-run (`R11-stored-null-rows-keyed-by-rowid`, `R12-rows-not-read-again`,
  `R12-rows-changed-ignored`), all killed. The whole set was not re-run after that change.

## Behaviour changes

- A platform below a floor is refused.
- A repository in which no database copy is read at all is BLIND.
- A shallow clone or an incomplete history is BLIND.
- A dangling symbolic ref under `refs/workable-items/reserved/` is BLIND (files ref format).
- Replace refs are ignored (`GIT_NO_REPLACE_OBJECTS`), so they hide no message.

## Limits (not closed)

- reftable ref format: a dangling symbolic ref is listed by no git command. Only the two spellings of
  the candidate id are looked up, so another spelling held by such a ref is not seen. `show-ref` and
  `for-each-ref` share one ref backend and are not fully independent readers.
- A reader that lies consistently in both directions of a comparison is not detected.
- The sqlite floor was not exercised on a real sqlite older than 3.37; the reviewer's emulation was used.
