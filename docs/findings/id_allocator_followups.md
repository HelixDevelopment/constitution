# id_allocator, follow-ups of review round 2 of v2 (CON-2001)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-18 |
| Last modified | 2026-12-18 |
| Status | active |
| Roadmap item | CON-2001 |

Findings the reviewer of round 2 raised that are not blocking and are NOT fixed in round 2. Each is
`UNFILED - owed`: no tracked item exists yet (§11.4.197); none is claimed done.

| Id | Finding | State |
| --- | --- | --- |
| N2 | The cache files in `.git/workable-items-scan-cache/` are never pruned: a changed tool, interpreter or prefix leaves the old file behind. | UNFILED - owed |
| N3 | `.tmp-*` leftovers of an interrupted cache flush are never removed. | UNFILED - owed |
| N4 | The `READ_SITES` entry for `flush` gives a reason that does not name what its one read asks. | UNFILED - owed |
| N5 | `confirm` does not check its own reservation ref (it rescans with `own_ref=ref` but never asserts the ref still names the note). | UNFILED - owed |
| N6 | `reserve --no-tree-scan` exits 64 only after a full scan; the argument check should come first. | UNFILED - owed |
| N7 | The default `audit` scans trees it does not need and can be BLIND on the time budget for that alone. | UNFILED - owed |
| N8 | The performance figures were measured on a clone with one worktree; the real repository has about 85. Warm timing on a clone with many worktrees is not measured. | UNFILED - owed |

Also stated, from the R2-1 fix: the cache key covers the tool bytes, `sys.version`, the zlib run-time
version, whether a zstd module exists, and the prefix. The liblzma, libbz2 and libzstd library versions
are NOT in the key: Python has no stable API that reports the first two (`lzma` and `bz2` expose no
version), so adding them is not cheap and is UNCONFIRMED as a risk (a library change that alters a
decoder's answer for a blob read completely is not expected, and no case is known).
