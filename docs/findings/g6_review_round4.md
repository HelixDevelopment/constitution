# Triage group 6 — review round 4 findings and round 5 (structural) fix

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-18 |
| Last modified | 2026-12-18T23:00:00Z |
| Status | active |
| Branch | `task/triage-g6-ledger-r5` (local, unpushed) |
| Round | 5 of this item's §11.4.276 budget; structural (axes added to the WALK class table) |

## Table of contents

- [Dispositions](#dispositions)
- [Axes added](#axes-added)
- [Trailer restatement (R4-15)](#trailer-restatement-r4-15)

## Dispositions

| Id | Disposition |
| --- | --- |
| R4-1 | Every extractor invocation reads stdin from /dev/null; EQ1 killed by the stdin-state cell; the false equivalence claim removed. |
| R4-2 | EQ2: an HTML twin symlinked to /dev/stdin is a non-regular twin, reported UNVERIFIED without reading it; tested. |
| R4-3 | One `mktemp` file per extraction, removed after reading; leftover-writer cells b1 and b2 (TERM-ignoring grandchild) and a scratch-growth check. |
| R4-4 | PDF `stat -L` mutant RA1 killed by the PDF symlink-kind axis cells. |
| R4-5 | RB5 prefix truncation killed by the near-miss H1 twins axis. |
| R4-6 | `find -H` against `-L` (RA7): symlinked directory and symlinked `.md` inside the root; killed by the symdir cell. |
| R4-7 | HTML DEGENERATE line kept when the source has no H1 or is unreadable (RA2/RB3); the combination axis. |
| R4-8 | TERM during scratch creation: the flag-then-exit layout leaves nothing; cell `termpre`. |
| R4-9 | Scratch directory 0700 under any umask, unique name per run; cells `umask`, `uniq`. |
| R4-10 | A dangling twin is a defect (axis kind HL). |
| R4-11 | `--root` under `.fc_worktrees/` or `submodules/` is measured; the fence is relative to the root; cell `frt`. |
| R4-12 | A path with a newline is printed with `\n` escaped; cell `nlline`. |
| R4-13 | RA8 is a documented equivalent with a written proof (n_seen is incremented once per array element, so n_seen <= total_md). |
| R4-14 | A run without pdftotext reports PDF-needing mutants as skipped, not SURVIVED. |
| R4-15 | See the restatement below. |

## Axes added

Defect combinations within one pair; symlink kind of each twin; near-miss H1 twins; caller stdin state; an extractor that leaves a writer behind; output-file creation failure; scratch mode and name.

## Trailer restatement (R4-15)

Commits are not rewritten. Older commits needing a restated tracking reference: `180d87a2`, `854da404`, `137cc111`, `942f2af2` carry `UNFILED - owed (triage group 6)`; `6709f823` and `6092c458` carry the Roadmap-Item in the body only. `db3785a4`, `62bf37e2` and `779ca17e` are fine. All of them belong to `Roadmap-Item: CON-PENDING-TRIAGE-G6`.
