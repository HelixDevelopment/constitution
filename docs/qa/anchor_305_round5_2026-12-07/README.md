# §11.4.305 round 5 — structural fix: one register row per fix, the unreadable end, an expiry for every row, and a reviewed-digest lock

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T07:00:00Z |
| Status | active |

Captured evidence for the round-5 fix of the independent review of §11.4.305 (round 4 returned NO-GO with
findings B1 to B7 and ten surviving reviewer mutations NM1 to NM10). Round 5 is the last round of the budget
(§11.4.276, `R_max` 5) and a structural round under §11.4.276(E)(2). Paths of the machine the runs used are
replaced by `<worktree>`, `<scratch>` and `<sandbox>`. Nothing here is a GO: the independent review of round 5
follows.

## Table of contents

- [What changed and why](#what-changed-and-why)
- [How to re-run](#how-to-re-run)
- [RED and GREEN](#red-and-green)
- [The reviewed-digest lock](#the-reviewed-digest-lock)
- [Note for the fork-register work (schema change)](#note-for-the-fork-register-work-schema-change)
- [Residuals](#residuals)
- [Honest boundary](#honest-boundary)

## What changed and why

| Finding | Change |
| --- | --- |
| B1 an `unreadable` contribution could hold a return or a branch forever | (D)(5): an `unreadable` contribution does not hold the return; a tracked item owns its branch until the contribution ends. (E): a declared unreadable window U, and an escalation when the upstream is read back as gone; the decision can record the contribution `abandoned-unreadable`, after which its branch retires with every `+` commit bundled first (§9.2). (F): `abandoned-unreadable` and `superseded` are listed as states the project records, never reads back. §11.4.288 note (3)(b): `abandoned-unreadable` is an end. |
| B2 one register row per fork, so a return could drop a second fix | Terms and (F): one row per fix; the PIN SET of a fork pin. (B)(6): a new fork commit carries every fix of the pin set. (D)(3): the reproduction and guard of EVERY row of the pin set are re-run; RED for any row refuses the return. (D)(5): the rows close together. |
| B3 a merged change that later proves incomplete or reverted had no path | (D)(3): a RED re-run on an `upstream-merged` row opens a follow-up contribution on the same row (§11.4.214), the expiry keeps running. |
| B4 a `forked` row (fix never pinned) had no expiry | (E): every register row carries an expiry from `forked` on; a fork retired before any pin has its fix commits bundled first. |
| B5 / NM1 to NM10 surviving mutations | Structural: the reviewed-digest lock (below). The pinned-literal pack was also completed: the `third_party: true` row that either of two occurrences satisfied is replaced by two longer rows, the whole lifecycle list is pinned, the bundle rule and the round-5 phrases are pinned (50 rows). |
| B6 compact (G) said more than canonical | "(a fork consumed through any other pin mechanism is recorded by that mechanism and in the register only)". |
| B7a to B7e wording | gate contracts: "past its expiry" (a), "keeps the pin on the fork" (b), OWED-GATE-212 aligned with B1 (c); (E): "Decisions (2) to (4) close the register row in their terminal state; decision (1) keeps the row open" (d); §11.4.288 note: the contribution base is recomputed at retirement after a fetch, the recorded value stays for audit (e). |
| B7f the owed §11.4.66 question on commit-pinned returns | not answered by this fix; tracked as CON-679 (see Residuals). |
| B7g round-3 QA README overstated its result | dated erratum added to `../anchor_305_round3_2026-12-07/README.md`. |

## How to re-run

```bash
python3 -I docs/qa/anchor_305_round5_2026-12-07/enum_paths_r5.py Constitution.md r5 --tsv /path/to/out.tsv
python3 -I docs/qa/anchor_305_round5_2026-12-07/enum_paths_r5.py Constitution.md r5 --variant permanent-unreadable+branch-must-end+fix-abandoned-before-pin
python3 -I docs/qa/anchor_305_round5_2026-12-07/enum_paths_r5.py Constitution.md r5 --variant permanent-unreadable+branch-must-end+fix-abandoned-before-pin --drop-rule abandoned-unreadable
git show 4403d5b2:Constitution.md > /path/to/r3.md
python3 -I docs/qa/anchor_305_round5_2026-12-07/enum_paths_r5.py /path/to/r3.md r3 --variant permanent-unreadable+branch-must-end
bash scripts/gates/covenant_reviewed_digests_mutation_test.sh
bash scripts/gates/covenant_clause_assertions_mutation_test.sh
bash scripts/gates/cm_covenant_114_305_propagation.sh
```

Exit codes of `enum_paths_r5.py`: 0 every check holds, 1 a check fails, 2 BLIND (the vocabularies parsed from
the given `Constitution.md` differ from the encoded ones, or the file cannot be read).

## RED and GREEN

| Run | File | Result |
| --- | --- | --- |
| round-4 reviewer's enumeration on the 4403d5b2 text (RED) | `red_reviewer_enum_head.txt` | exit 1: 27 live cells FAIL (trapped at `upstream-pr-open` / `unreadable`) |
| r3 model on the 4403d5b2 text, no variant (RED) | `red_r3.txt` | exit 1: 0 live cells FAIL, but 4 unsafe multi-fix returns (a return that drops a fix still missing from mainstream) |
| r3, `permanent-unreadable+branch-must-end` (RED) | `red_r3_permanent-unreadable+branch-must-end.txt` | exit 1: 27 live cells FAIL, 4 unsafe multi-fix returns |
| r3, `fix-abandoned-before-pin` (RED) | `red_r3_fix-abandoned-before-pin.txt` | exit 1: 3 live cells FAIL (a `forked` row with no expiry), 4 unsafe |
| r5 model on the 4403d5b2 text | `red_r5_on_head.txt` | exit 2 BLIND: the text has no `abandoned-unreadable` |
| digest test on 4403d5b2 (RED) | `red_digest_test_head.txt` | exit 1: 27 of 30 cases fail |
| clause test on 4403d5b2 text and pack (RED) | `red_clause_test_nm_head.txt` | exit 1: the seven NM cases fail, every other case as expected |
| r5 on the round-5 text | `green_r5.txt`, `green_r5.tsv` | exit 0: 363 cells = 36 live + 108 terminal + 219 scoped-out; 0 FAIL; 0 unsafe multi-fix returns |
| r5, `permanent-unreadable+branch-must-end` | `green_r5_permanent-unreadable+branch-must-end.txt` | exit 0: 0 FAIL, 0 unsafe |
| r5, `fix-abandoned-before-pin` | `green_r5_fix-abandoned-before-pin.txt` | exit 0: 0 FAIL, 0 unsafe |
| r5, all three variants | `green_r5_permanent-unreadable+branch-must-end+fix-abandoned-before-pin.txt` | exit 0: 0 FAIL, 0 unsafe |
| control: r5 without `abandoned-unreadable` | `control_r5_drop_abandoned-unreadable.txt` | exit 1: 24 live cells FAIL |
| control: r5 without the `forked` expiry | `control_r5_drop_forked-expiry.txt` | exit 1: 3 live cells FAIL |
| control: r5 without "re-run every fix" | `control_r5_drop_rerun-every-fix.txt` | exit 1: 4 unsafe multi-fix returns |
| digest test, round-5 tree | `green_digest_test.txt` | exit 0: 30 of 30 |
| clause test, round-5 tree | `green_clause_test.txt` | exit 0: 144 gate cases, 50 of 50 rows covered, tracked files untouched |

The cell counts of `enum_paths_r5.py` (r3 mode: 36 live + 96 terminal + 198 scoped-out) differ from the
round-3 instrument's (36 + 84 + 210) because the round-5 instrument adds the branch-ownership and expiry
fields to the state and scopes cells out by its own rules; the live-cell count is the same, and the numbers of
the two instruments are not compared with each other.

## The reviewed-digest lock

Rounds 2, 3 and 4 each found a meaning change that every gate passed. Adding pins was the fix of two rounds and
missed the class each time, so round 5 locks the whole text instead (§11.4.250, §11.4.276(E)(2)):
`scripts/gates/covenant_reviewed_digests.tsv` records the sha256 of the canonical block, the compact block and
the two amendment-note lines of 2026-12-07, and the propagation engine FAILs the §11.4.305 gate when any of them
differs. The digests were computed twice, by the engine and by an independent Python reading of the same
bodies; both gave the same four values. The recorded digests were written by this fixer, before any review of
the round-5 text, and their review field says so: the independent round-5 review must confirm them or record
new ones. Paired test: `scripts/gates/covenant_reviewed_digests_mutation_test.sh` (companion
`docs/scripts/covenant_reviewed_digests_mutation_test.md`).

## Note for the fork-register work (schema change)

The fork register itself is consumer DATA and is being built in a separate vehicle; this change does not edit
it. The round-5 text changes its schema in four ways, to be carried over there:

1. One row per fix (not per fork). Rows of one fork pin share the dependency name, the fork URL and the pinned
   fork commit.
2. Every row carries an expiry from the moment it is written in state `forked`.
3. Contribution state gains `abandoned-unreadable`, recorded by a clause (E) decision; `superseded` is recorded
   by the project once the new contribution is read back, never read back itself.
4. A consumer with register rows declares an unreadable window U beside the expiry window, the stale window N
   and the read-back cadence.

## Residuals

- B7f: whether a dependency consumed by release may return to an upstream `main` commit when its pin mechanism
  cannot reference a commit (the INTERPRETATION in clause (D)(1)) is still owed to the operator as a §11.4.66
  question; tracked as CON-679, not answered here.
- The four mechanism gates OWED-GATE-209 to 212 stay deferrals; their contracts were aligned with the round-5
  text.
- The digests were recorded by the producer of the text (§11.4.240); see above.
- Spotted while tracking CON-679 (§11.4.302), not part of §11.4.305 and not fixed here: the configured
  `sync_command` of `.helix/reporting.yaml` (the raw `workable-items export`) again writes both summaries
  without their §11.4.44 header, so CON-651 is reopened as a recurrence (§11.4.214;
  `spotted_con651_recurrence_summary_header_dropped.txt`); and the export never bumps the table-form header of
  `docs/Issues.md` and `docs/Fixed.md`, because its reconciler matches only the bold form, tracked as CON-680
  (`spotted_tracker_table_header_never_bumped.txt`). This change regenerated the summaries with
  `scripts/testing/generate_summaries.sh` and bumped the trackers with `scripts/doc_revision_bump.sh`.
- The `.html` and `.pdf` siblings of the four tracker documents are not regenerated, following the recorded
  convention that their export is the docs-sync wave's stage 5. `cm_docs_composite_sync.sh` therefore reports
  them on this worktree (8 of its 9 violations; the ninth, `docs/CONTINUATION.md`, is not touched by this
  change). In content, all eight were already behind their `.md` at 4403d5b2
  (`docs_composite_sync_not_worse.txt`).

## Honest boundary

The enumeration checks the author's encoding of the clause text, not the prose: the vocabulary needle ties the
state names to `Constitution.md`, but the transitions are a hand-written model, and a rule the model gets wrong
is not caught here. The digest lock proves the locked text is the one recorded, not that it is right. The
pinned literals prove phrases present or absent, never equal meaning (§11.4.227(C)). The round-5 text has not
yet been independently reviewed.
