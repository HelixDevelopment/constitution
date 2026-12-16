# Local account name masking — structural replacement

**Revision:** 1
**Last modified:** 2026-12-16T16:00:00Z

## Class

Reviews of the earlier vehicle kept finding members of the same classes, so the classes were removed
instead of patched.

| Class found by review | What replaced it |
| --- | --- |
| A list of path forms; each round found another separator encoding | one rule on the name itself, plus one truncated-name rule |
| The tool also wrote files and databases (special files, sidecars) | the shipped tool is read-only |
| Output echoed the name or pieces of it | one redaction of every output line; content is never printed |
| Worktree scanned instead of what is committed | the git index, or `--rev` |
| Exclusions by glob, a changed excluded file unnoticed | exact paths, pinned by hash; a stale row fails |
| Compressed PDF streams skipped | every stream is tried as Flate |
| The gate exceeded the 900-second sweep budget | 32 to 45 seconds measured |
| Item ids minted without the allocator | none minted; the unmerged rows were dropped |

## Measured 2026-12-16

- `main` at `a420d8c7`: 551 files with a hit of 14687 scanned.
- After merge and masking: 0 files with a hit of 14705 scanned, 229 excluded files, 1 owed, 0 stale
  rows.
- `cm_status_custody_sweep.sh`: `FAIL` on `main` and on this branch with the same finding lines. A
  first masking pass had edited 16 custody evidence files and unbound 6 of their digests; all 16 were
  restored to the bytes of `main` and excluded by hash.
- `progressive/evidence/PREFLIGHT_MANIFEST.json`: 837 of 2329 entries already differ from the files
  on `main`; masking adds one (`progressive/rules/11.4.251.md`). Not regenerated here.
- Paired test: 58 cases, 38 mutants, none surviving.

No independent review of this replacement has been made. This document states no GO.

## Open

- [Owed items](../security/local_path_mask_exclusions.md#4-owed).
- `record_custody_pairs_evidence_class_test.sh` reports 30 passed, 18 failed both with and without
  the change to `record_custody_pairs.sh` (first failure: a `verdicts` column missing from its
  fixture store). The repo-relative identity is therefore not covered by that test.
