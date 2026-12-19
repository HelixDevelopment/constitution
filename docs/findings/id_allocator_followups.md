# id_allocator, follow-ups of review rounds 2 to 5 of v2 (CON-2001)

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-18 |
| Last modified | 2026-12-19 |
| Status | active |
| Roadmap item | CON-2001 |

Findings the reviewers of rounds 2 to 4 raised that are not blocking and are NOT fixed in this vehicle. Each is
`UNFILED - owed`: no tracked item exists yet (§11.4.197); none is claimed done.

| Id | Finding | State |
| --- | --- | --- |
| N1 | The reviewer's round-2 numbering of non-blocking findings starts at N2; what N1 was is UNCONFIRMED (the round-2 item R2-1 was fixed in round 2 and may have been it). Recorded so the gap is not silent. | UNFILED - owed (clarify, then close or file) |
| N2 | The cache files in `.git/workable-items-scan-cache/` are never pruned: a changed tool, interpreter or prefix leaves the old file behind. | UNFILED - owed |
| N3 | `.tmp-*` leftovers of an interrupted cache flush are never removed. | UNFILED - owed |
| N4 | The `READ_SITES` entry for `flush` gives a reason that does not name what its one read asks. | UNFILED - owed |
| N5 | `confirm` does not check its own reservation ref (it rescans with `own_ref=ref` but never asserts the ref still names the note). Round 5 proves the neighbouring decision points (`create_ref` read-back, own ref left out by name; see `id_allocator_decision_points.md`), not this check. | UNFILED - owed |
| N6 | `reserve --no-tree-scan` exits 64 only after a full scan; the argument check should come first. | UNFILED - owed |
| N7 | The default `audit` scans trees it does not need and can be BLIND on the time budget for that alone. | UNFILED - owed |
| N8 | The performance figures were measured on a clone with one worktree; the real repository has about 85. Warm timing on a clone with many worktrees is not measured. | UNFILED - owed |
| N9 | Round 3 F9: a cold first `next` (about 28 min measured) is close to the 1800 s default budget on a loaded host; the outcome past it is BLIND and the cache keeps the progress. Availability risk only; the measurement work is N7 and N8. | UNFILED - owed |
| N10 | Round 3 F4 and round 4 R4-7: of the 32 commits in `289c137b..be8ed1ed`, 18 carry a parseable `Roadmap-Item: CON-2001` (one of them the merge `40dbcccf`); 4 carry the value `UNFILED - owed`, which is not an item id (§11.4.293(A)): `159395c0`, `74c57bd0`, `e36698a1`, `b8626df8`; 10 carry none: the merges `6aa663a3`, `929dd8dc`, `f0ec9730`, `84bb0808` and the commits `af486de6`, `09bf1c1a`, `c342bc4d`, `fc5b08a5`, `f36ae6d5`, `25a3ad53`. Not rewritten. Corrected in review round 5 (R5-4): the premise that all of these are unpushed was false. FIVE of them (`159395c0`, `74c57bd0`, `e36698a1`, `b8626df8`, `25a3ad53`) are contained in the remote-tracking refs `vehicle/id-allocator` and `vehicle/id-allocator-structural` of all three remotes: they are PUSHED history and §11.4.113 forbids rewriting them outright (not an operator decision). The other nine (the merges `6aa663a3`, `929dd8dc`, `f0ec9730`, `84bb0808` and `af486de6`, `09bf1c1a`, `c342bc4d`, `fc5b08a5`, `f36ae6d5`) are in no remote-tracking ref; rewriting them would be an operator decision (§11.4.66) that has not been asked or made, and none is rewritten. The landing merge commit and the pull request carry the trailer; new commits carry a trailer block after a blank line. | UNFILED - owed (done at landing) |
| N11 | Review s2: reflogs were not read. RESOLVED by the operator decision of 2026-12-19 (review s3 S3-1): reflogs ARE read; see `id_allocator_review_s3_fixes.md` and the guide section "Reflogs". | resolved in this vehicle (no tracker item needed) |

These eleven entries MUST become tracked items (via the reporting directives, never hand-minted ids)
after the allocator lands; until then none exists and none is claimed filed.

Also stated, from the R2-1 fix: the cache key covers the tool bytes, `sys.version`, the zlib run-time
version, whether a zstd module exists, and the prefix. The liblzma, libbz2 and libzstd library versions
are NOT in the key: Python has no stable API that reports the first two (`lzma` and `bz2` expose no
version), so adding them is not cheap and is UNCONFIRMED as a risk (a library change that alters a
decoder's answer for a blob read completely is not expected, and no case is known).
