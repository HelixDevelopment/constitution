# CON-584 round 3 — convergence assessment (§11.4.276(E))

> Superseded 2026-12-16 by [the structural replacement](con584_structural_replacement.md). The tracker rows this document calls owed items A to G were minted on the unmerged vehicle without the id allocator and were dropped; none is filed. Their text is in the structural replacement document.

**Revision:** 1
**Last modified:** 2026-12-09T16:55:54Z

## 1. Where the item stands

CON-584 masks the local operator account name in path-shaped strings of the tracked tree and adds the
regression gate `CM-NO-LOCAL-USER-PATHS`. Two independent reviews returned NO-GO: round 1, and round 2
at commit `d6217b77` (two `important` findings, R2-1 and R2-2, and nine `minor` ones). This document is
the round-3 fixer's convergence record. It states what was measured. It does not judge the result: the
GO or NO-GO verdict belongs to the next independent review (§11.4.240, §11.4.142).

Round budget (§11.4.276(A), (G)): this is round 3 of `R_max` = 5, the default and ceiling.

## 2. Classification of the round-2 findings

`finding_layer` and severity are the reviewer's (§11.4.235(D)); the fixer does not change them.

| Finding | Layer, severity (reviewer) | Class | Recurrence of a round-1 class |
| --- | --- | --- | --- |
| R2-1 masked history broke 3 closures; raw SQL on append-only history | source-defect, important | engine-only data written outside the engine | F1 (DB not masked) — new edge of the same surface |
| R2-2 gate reached by no seam | test-instrumentation, important | configured is not in use (§11.4.196(F), §11.4.205) | F4 (no regression guard) |
| R2-3 split-list home path missed | source-defect, minor | path-form coverage | F3 (no single form definition) |
| R2-4 probe forms the scanner did not see | test-instrumentation, minor | path-form coverage | F3 |
| R2-5 xz, bz2 and PDF-inflate layers without a control | test-instrumentation, minor | guard not proven load-bearing (§11.4.273(f)) | none |
| R2-6 ambient environment read in the gate | test-instrumentation, minor | guard reads a proxy for its input | none |
| R2-7 exclusion doc unreachable, two kept classes unlisted | process-doc, minor | declared exclusions | F8/F9 |
| R2-8 Issues and Fixed revisions went down | process-doc, minor | §11.4.44 headers | F7 |
| R2-9 hash-recorded files masked | process-doc, minor | declared exclusions | F6 |
| R2-10 no guides for three scripts | process-doc, minor | §11.4.18 | none |
| R2-11 scanner crash read as a leak | test-instrumentation, minor | guard not proven load-bearing (§11.4.201) | none |

## 3. Triggers of §11.4.276(E)(2)

- Two or more findings of one named class with at least one non-minor: no. The two classes with
  several members (path-form coverage: R2-3, R2-4; guard not proven load-bearing: R2-5, R2-11) are all
  minor. The two `important` findings are each the only member of their class.
- A reappearing finding: yes. Six round-1 classes came back at a new edge (F1, F3, F4, F6, F7 and
  F8/F9, see the table).
- Wrong-layer evidence: none was found by the round-2 review.

So round 3 had to be a structural round. What that meant here, element by element:

- Fresh instance: UNCONFIRMED. This fixer worked from the round-2 commit and review only, but whether
  the conductor dispatched the same instance for round 2 is not recorded in what this fixer can read.
- Ground truth re-derived (§11.4.276(B)):
  - The engine's header reconciliation was read from its source.
    `revisionLineRe` in `export_revision.go` matches only the bold `**Revision:**` form, and the two
    trackers use the table form. This is the existing item CON-680 (CON-2019 is its duplicate).
  - The SQLite build of this host was probed: it has `SECURE_DELETE` compiled in. That is why a
    freed-page residue test could not be made RED here (§11.4.292(F)), and no freed-page fix was added.
- Class inventory re-run over the whole scope (§11.4.276(C)):
  - the forms are one closed list of 18 in the scanner;
  - every byte layer and container has a positive control;
  - every reviewer mutant was adopted verbatim (RA–RG);
  - 32 class mutants (N1–N32) were added, one per guarded behaviour;
  - one more member of the layer class was found by the fixer in this round: symlinks (section 4);
  - two other members of the declared-exclusion class were found and declared as exclusions;
  - the split-list form was added as a form, not as a one-off edit.
- Replace rather than layer:
  - the positive control now fails closed on any output other than `CHECKED`;
  - the gate reads the account name from `id -un` or `--local-user`, never from the environment;
  - a scanner exception is one catch-all BLIND, not a list of handled cases.

## 4. What round 3 changed, and the evidence

Every run below used a `git archive` copy of the working state under `bwrap --unshare-net`, except
the README badge check, which needs the real checkout (see the last item of this section). The real
account name appears in no output: each saved output was searched for it, with a control string that
holds the name found by the same search.

RED first, through the real invocation (§11.4.224, §11.4.289). The mutation test's case table (80
cases: every form, every byte layer and container, symlinks, the controls, the crash and the exit
codes) was run against the round-2 gate and scanner from `d6217b77`: 45 of the 80 cases gave a result
other than the expected one. The same table against the round-3 tools: 80 of 80 as expected.

Found by the fixer in this round (§11.4.302): the scanner skipped every symlink, although git publishes
a symlink as a blob holding its target text, and `mask-files` followed links, so it could rewrite a
file outside the tree. The tree holds 28 tracked symlinks; none of them holds the name (measured with
the fixed scanner, the same run as the gate result below). Seven cases were added first and five of
them failed on the round-3 tools before the fix: a link whose target holds the name passed the gate,
the same link in a tree without `.git` passed, the positive control had no symlink check, and
`mask-files` changed the file behind a link in both shapes (the link itself, and a linked parent
directory). The fix: the scanner reads a link's target text (`os.readlink`) and labels its hits
`<path>!symlink-target`; `mask-files` reports `SKIP-SYMLINK` or `SKIP-OUTSIDE-ROOT` and writes with
`O_NOFOLLOW`; the gate's positive control requires a symlink-layer hit, and its listing without `.git`
includes links. No separate item was filed: the defect was in this item's own scanner, not yet on
`main`.

Mutants: 51 of 51 killed — M1–M12 from round 2, the seven reviewer mutants RA–RG taken verbatim (all seven
survived round 2), and the 32 class mutants N1–N32 (N28–N32 guard the symlink fix).

The gate on the working state: `PASS`, 14677 files scanned (the 14649 regular files of the
earlier count plus the 28 symlinks, which are now read), 0 hits, 225 excluded files holding 2894
excluded hits, 0 stale exclusion rows.

The comparison gates, against the reviewer's own base and round-2 runs (none of these gates passes on
the base either; the column that matters is the change). The round-3 column was measured on the final
tree:

| Gate | Base `247e567b` | Round 2 `d6217b77` | Round 3 |
| --- | --- | --- | --- |
| `CM-UNREFERENCED-GATE-BOUND-OR-RETIRED`, unbound gates | 65 of 711 | 66 of 713 | 65 of 713 |
| `CM-GATE-ENV-READS-ALLOWLISTED`, uncovered reads | 19 | 20 | 19 |
| `CM-GATE-MUTATION-CLASS`, `unknown` | 50 | 51 | 50 |
| `CM-DOC-REACHABILITY`, orphans | 61 | 62 | 60 |
| `CM-README-DOC-ENTRYPOINT-COMPLETE`, orphans | 61 | 62 | 60 |
| `CM-SCRIPT-DOCS-RATCHET`, total debt (`missing_guide`) | 188 (99) | 192 (103) | 188 (99) |

- R2-2: the gate is now a row of `config/constitution_rules_sweep.tsv`. The wiring sweep reports it
  `BOUND-DATA-DISPATCH` and its mutation test `BOUND-PAIRED-MUTATION`; the row of
  `gate_mutation_class_coverage.tsv` declares it `condition`. The sweep runner
  (`verify-all-constitution-rules.sh --only CM-NO-LOCAL-USER-PATHS,CM-GATE-COVERAGE-CLASSIFIED`) runs it.
  Its verdict depended on the host load (owed item G, not filed):
  - on the round-3 tree `cc50493f`, `PASS`, the whole sweep in 58 s;
  - on the final tree, at load average 63 to 78 on 16 CPUs, the runner stopped the gate at its 900 s
    budget and reported `FAIL` (status 124), in 2 of 2 runs. A direct run in the same window showed
    the scanner waiting on the disk (state D, 5 to 8 % CPU) with host IO pressure at 47 to 80 %.
  - on tmpfs copies of the final state, `PASS` in 2 of 2 runs: 100 s at load average 59 to 64 on 16
    CPUs (the gate alone 91 s), and 78 s at load average 52 to 55 (the gate alone 86 s). A tmpfs copy
    of the tree before the symlink fix also passed, in 89 s. The same load with the tree on tmpfs passes, so the disk, not the CPU, is what the
    timeout points at; the cause was not profiled further (owed item G).

  `CM-GATE-COVERAGE-CLASSIFIED` now counts 286 registered gate scripts, one more than the base's 285;
  it still FAILs, on the base too, with one defect that is not part of this item
  (`scripts/gates/print_compact_excerpts.sh`, owed item F, not filed).
- R2-6: the gate reads no environment variable; the account name comes from `id -un` or
  `--local-user`.
- The one orphan fewer than the base is `docs/scripts/live_agent_harness.md`, now reached through the
  regenerated `docs/scripts/README.md` index. No new orphan.
- R2-1: `workable-items validate` reports 673 items, OK. The three history rows the review found broken
  (1210, 1211, 1212) were corrected with the engine's `correct-history-evidence`, which wrote one audit
  row each (1361, 1362, 1363); the evidence now points at the tracked copy in
  `docs/qa/multitrack/lane_2026-12-06/`. `mask-db` now refuses a workable-items database.
- R2-8: `db-to-md` writes Revision 1 into both trackers (CON-680), so the headers were set after the
  last `db-to-md`: Issues Revision 5 and Fixed Revision 4, above the base's 4 and 3.
- The four items recorded in this round through `report_item.sh --kind bug` (owed item D, owed item E,
  owed item F, owed item G) keep an empty Created-By and name their reporter in their text. Setting the
  column with `workable-items update --created-by` leaves the body without its Created-By line, and
  `workable-items diff` then reports the item (CON-583); with the column empty, `diff` reports the
  database and both trackers in sync (673 items).
- `sync_issues_docs.sh --check` on the archive copy stops at stage 1, the README badge row. The row
  depends on the checkout: the archive has no initialised submodules, so the badge computation reads
  `SUBMODULES_LINKED=0` there and 29 in the worktree. The reviewer's round-2 archive run stopped at
  the same stage. So the stages were checked one by one: `update_readme_badges.sh --check` in the
  worktree, rc 0; on the archive, `generate_summaries.sh --check` (both summaries up to date),
  `update_readme_doc_links.sh --check` (up to date, 7 documents) and `export_docs_formats.sh --check`
  (8 class instances, all siblings fresh), each rc 0.

## 5. What stays open

| Item | What | Owner |
| --- | --- | --- |
| owed item A | rebuild the tracked engine binary with `-trimpath` | engine |
| owed item B | hash-recorded evidence still holding the path: re-record or accept | operator decision (§11.4.66) |
| owed item C | cells round 2 rewrote with plain SQL: keep masked or restore through the engine | operator decision (§11.4.66) |
| CON-680 | engine never reconciles the table-form tracker header, so `db-to-md` writes Revision 1 | engine (CON-2019 duplicates it) |
| owed item D | `docs/scripts/README.md` area counts disagree with their rows (found in this round, §11.4.302) | docs |
| owed item E | `report_item.sh` drops severity, reporter, repro and acceptance of every Bug minted through intake-match (found in this round) | reporting engine |
| owed item F | `CM-GATE-COVERAGE-CLASSIFIED` fails on main: `print_compact_excerpts.sh` neither registered nor declared (found in this round) | gates |
| owed item G | the sweep stops `CM-NO-LOCAL-USER-PATHS` at its 900 s budget when the disk is saturated and reports `FAIL` on a clean tree (found in this round) | gates |

UNCONFIRMED, not filed: on a SQLite build without `SECURE_DELETE`, `mask-db` on a plain database may
leave the old text in freed pages. It could not be reproduced on this host. The scanner guide tells
the user to run `VACUUM` on such a build.
