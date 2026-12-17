# id_allocator, structural replacement v2, round 1

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-16 |
| Last modified | 2026-12-17 |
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

## Independent review of v2 round 1: NO-GO, and the answer to it (2026-12-17)

For each finding: the class, its members, and what closes them. Tests are in `V2R1Test`
(`tests/test_id_allocator.py`); they drive the unchanged tool, with a `git` shim first in `PATH`
where another writer or a failing git has to act at a given moment.

### F1: the allocator is too slow to be used

Class: a cost paid again for input that cannot have changed. Members: the per-blob views (by far
the largest: the review measured 1239 s of CPU for `next` over 24312 blobs, about 13 s of it
outside them), the tree listings (read twice within one `reserve`).

- Per-blob results are cached on disk (guide, "Scan cache and time budget"); verified tree listings
  are kept for the length of one call.
- `--time-budget` bounds the blob reads and answers BLIND.
- What is scanned was NOT reduced, so a cold scan costs what it did. No format was given a cheaper
  path.

### F2: an id put into use during the scan is still issued

Class: an answer older than the act that depends on it. Members (each tested at two moments):
an uncommitted row, a committed row, a sibling worktree's row, a commit message, tracked text on a
new branch, a ref name, a tag message, a stash, another spelling of a reservation.

- every source is read again right before the ref is created, and once more right after it;
- what either read saw stays used;
- an id that came into use after the second read is refused (exit 1, no id printed).

Not closed: a writer that ignores reservations and takes the id after the third read.

### F3: a partial answer looked like a full one

`next --no-tree-scan` now needs `--allow-partial`. Other commands were already distinct: `reserve`
refuses the partial scan, `check` answers UNKNOWN (exit 2), `audit` reads no tracked text.

### F4: false BLIND with `git init --separate-git-dir`

git names the git directory in place of the main working copy. From that working copy the record is
now recognised as "this worktree". From a LINKED worktree of such a repository the main working
copy cannot be found, and the answer stays BLIND (intended: its database copy was not read).

### F5: a stale ref lock was read as a reservation

Class: an error message read as a fact. Members: git's "File exists" and "already exists" texts.
Neither is read any more; only the ref read back decides. A failure with no ref is retried, then
BLIND naming the lock.

### F6: two branches without a test

The large-object digest check and the "writer does not work" branch have tests and mutants
(`V2-large-object-digest-unchecked`, `V2-writer-failure-is-lost-race`). 18 mutants were added for
the findings above and two older ones re-ported (their sites moved).

### F7: performance figures

See "Performance" below.

### Performance

Measured 2026-12-17 on one 16-thread host with a load average of 40 to 70 from other work (one run
each, not a guarantee), on a disposable `git clone --shared` of this repository with all refs
fetched: 963 refs, 3215 commit messages, 192 tip trees, 24810 distinct blobs, 32 database copies,
one worktree (the real repository has more worktrees, so more database copies). Nothing was
reserved in the real repository; its git directory got no scan cache.

| Run | Wall | CPU user + sys | Maximum RSS |
| --- | --- | --- | --- |
| `next`, cold (24810 blobs read) | 1299 s | 1242 s | 1.49 GB (before the tree listings were shared, see below) |
| `next`, warm (0 blobs read) | 24 to 26 s | 21 s | 890 MB |
| `reserve`, warm (three reads of every source) | 42 s | 38 s | 891 MB |
| `next --no-tree-scan --allow-partial` | 13 s | | 68 MB |

The first warm run of this revision used 1.43 GB: the kept tree listings held 2.06 million entries
for 26950 distinct (blob, path) pairs. One object per pair brought it to 890 MB; the cold run was
not repeated after that change. The scan cache of this repository is 1 to 2 MB per scanner key.

What this does not solve: the first run after any change of the tool, the interpreter or zlib is
cold again, and under heavy load a cold run can pass the default budget of 1800 s (it then answers
BLIND, keeps what it read, and the next run finishes). Most of the warm cost is the walk of the
tree objects.

### Test runs of this revision

907 tests on sqlite 3.46.1 (OK, 24 skipped) and 3.53.1 (OK, none skipped); 337 paired mutants, each run with the tests it names,
fail-fast, by a scratch driver: 336 killed on 3.46.1 (one of them after a test was strengthened), `X8-first-null-column-only` skipped there
(needs sqlite 3.48) and killed on 3.53.1. The new tests were run against the tool of the previous
revision first: 26 failures and 4 errors of 34 (the four that passed state properties it already
had). The repository runner `test_id_allocator_mutation.sh` and `test_id_allocator_real.sh` were
not run.
The mutant run and the cold timing preceded the last change (interning of cached tree entries);
the full suite above ran after it, and each mutant's find text still occurs exactly once.
