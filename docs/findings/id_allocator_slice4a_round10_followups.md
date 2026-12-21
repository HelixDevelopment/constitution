# id_allocator slice 4a, round 10 (second operator-granted fix round past the third cap): R9 findings and what was done

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-21 |
| Last modified | 2026-12-21T19:57:10Z |
| Status | active |
| Roadmap item | CON-PENDING-ID-ALLOCATOR |

Findings of the round-9 review (`R9-1` to `R9-3`, `M-1` to `M-3`) and what this round did. Placeholders are working names; no tracker id is minted by hand (§11.4.202) and none is claimed filed. Evidence class: gate logic for the shadow scan (`git_state_tips_table` has no production caller); the production scan `git_state_tips` is changed too and measured against real git writers.

| Finding | What this round did |
| --- | --- |
| R9-1 (four surviving mutants) | Tests and runner mutants added: `pass-listing-not-recursive` (R9M2), `pass-listing-skips-reftable` (R9M3), `production-listings-first-git-dir-only` (R9M4), `shadow-moved-check-first-git-dir-only` (R9M5). Each is KILLED; the code is not changed by them. |
| R9-2 (shadow misses a move between two readers outside its table listing) | RED test first (reftable `ORIG_HEAD` probe, production and shadow). The shadow takes a production-kind pass listing before the first reader and compares it at the end of the pass, next to the table walk's own listing. |
| R9-3 (production BLIND in 20 of 60 churn runs) | Measured with the real writers (fetch, gc, commit): the listing rows changed for files that were rewritten with the same bytes (`FETCH_HEAD`, `COMMIT_EDITMSG`, `info/` mtime, `gc.pid`) and for files the pass never reads (`index`, `refs/`, `packed-refs`, the cache dir). The pass listing now holds CONTENT rows (sha256 of every regular file up to 4 MiB; identity rows only for larger or special files), leaves out the files the pass does not read, keeps `reftable/`, and a growing pause (`LOCK_DELAYS`) separates the passes; `PASS_LIMIT` is 10. Result: 0 BLIND in 60 runs (the round-9 build: 20 of 60; two intermediate builds: 4 of 60 and 3 of 60, `PASS_LIMIT` 6). |
| M-1 | The `_pass_listing` docstring now says what the listing holds (content rows) and what it leaves out. |
| M-2 | The `READ_SITES` note says the tests of `_pass_listing` are in `test_id_allocator_shadow.py`, not in `test_id_allocator.py`. |
| M-3 | The Churn test runs 20 `next` calls with no retry and asserts a BLIND-rate bound (3 of 20) instead of retrying. |

Limits and owed work (placeholders, UNFILED):

| Placeholder | Limit |
| --- | --- |
| `CON-PENDING-ALLOC-R10-L1` - UNFILED, owed | The shadow keeps the table walk's own listing compare next to the pass listing compare. The runner mutant that disabled only the walk's saved listing (`pass-listing-never-saved-by-the-walk`) survives now (it is redundant for every file the pass listing covers) and was removed from the runner; no test isolates the walk compare for the files the pass listing leaves out (`modules/`, `refs/`, `index`). Not claimed equivalent. Owed before the shadow scan has a caller. |
| `CON-PENDING-ALLOC-R10-L2` - UNFILED, owed | A pure append to a reflog (a commit) still makes a pass run again; only `PASS_LIMIT` and the pause make it rare under the harness. A scan on a git directory that is written every 0.5 s can still be BLIND (fail-safe direction). |
| `CON-PENDING-ALLOC-R10-L3` - UNFILED, owed | Hashing costs one read of every file in the listing, twice per pass (up to 4 MiB each); not measured on a very large git directory. R9-L2 and R9-L3 of round 9 stand. |
