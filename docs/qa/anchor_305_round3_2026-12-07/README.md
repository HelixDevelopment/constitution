# §11.4.305 round 3 — lifecycle path inventory and the contribution-branch retirement test

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-07 |
| Last modified | 2026-12-08T05:26:55Z |
| Status | active |

Captured evidence for the fix of the round-3 independent review of §11.4.305 (findings A1 and A6, and the
§11.4.276(C)/(E)(2) class pass the review asked for). Everything here was produced by the two scripts in this
directory; paths of the machine they ran on are replaced by `<worktree>`, `<scratch>` and `<sandbox>`.

## Table of contents

- [What was enumerated](#what-was-enumerated)
- [How to re-run](#how-to-re-run)
- [Results](#results)
- [The retirement test of the §11.4.288 amendment note](#the-retirement-test-of-the-11-4-288-amendment-note)
- [Clause-assertion test runs](#clause-assertion-test-runs)
- [Honest boundary](#honest-boundary)
- [Erratum (2026-12-08)](#erratum-2026-12-08)

## What was enumerated

`enum_paths.py` encodes the §11.4.305 fork-register model: every lifecycle state × contribution state ×
contribution channel (clause (F)), the events that move a row (clauses (B) to (E) and (I), plus "world"
events: upstream fixes the defect another way, the expiry passes), and the retirement test of the
§11.4.288 amendment note of 2026-12-07, note (3)(b). For every cell it checks:

1. **No trap.** From every state reachable from the cell, a terminal state (`returned-to-mainstream` or one
   of the three `operator-*` states) is still reachable.
2. **The expected path.** When mainstream holds a fix (ours, or one of upstream's own), the return to
   mainstream is reachable without an operator decision under clause (E).

Cells no rule can produce are scoped out, each with the clause that rules it out (column `reason` of the
inventory). A control needle runs first: the three vocabularies are parsed from the `Constitution.md` given on
the command line and must equal the encoded ones, and a fabricated state must be absent. A mismatch is BLIND
(exit 2), so the model cannot silently drift from the text.

## How to re-run

```bash
python3 -I docs/qa/anchor_305_round3_2026-12-07/enum_paths.py Constitution.md r3 --tsv /path/to/out.tsv
git show c5242a16:Constitution.md > /path/to/old.md
python3 -I docs/qa/anchor_305_round3_2026-12-07/enum_paths.py /path/to/old.md r2
python3 -I docs/qa/anchor_305_round3_2026-12-07/enum_paths.py Constitution.md r3 --drop-rule withdraw
bash docs/qa/anchor_305_round3_2026-12-07/cherry_exp.sh /path/to/an/empty/scratch/dir
```

Exit codes of `enum_paths.py`: 0 every live cell ok, 1 at least one live cell FAILs, 2 BLIND (the control
needle failed). `r2` is the model of the round-2 text (commit `c5242a16`), `r3` of the round-3 text.

## Results

| Run | File | Result |
| --- | --- | --- |
| r3 on the round-3 text | `enum_r3.txt`, `inventory_r3.tsv` | exit 0: 330 cells = 36 live + 84 terminal + 210 scoped-out; 0 live cells FAIL |
| r2 on the round-2 text (RED) | `enum_r2.txt`, `inventory_r2.tsv` | exit 1: 360 cells = 60 live + 84 terminal + 216 scoped-out; 57 live cells FAIL: 45 reach a trap (30 at `upstream-pr-open` / `stale`, because the round-2 note had no retirement path for a `stale` contribution even after a decision; 15 in the state `fixed-upstream-differently`, listed with no defined exit); the other 12 have no trap but fail the expected path (9 start in `fixed-upstream-differently`, 3 cannot return without an (E) decision although our fix is in mainstream) |
| r2 model on the round-3 text | `enum_r2_on_new.txt` | exit 2 BLIND: the round-3 text no longer lists `fixed-upstream-differently` as a lifecycle state, so the needle refuses the old encoding |
| negative control: r3 without the withdrawal rule | `enum_r3_drop_withdraw.txt` | exit 1: 3 live cells FAIL |
| negative control: r3 without the never-opened retirement path | `enum_r3_drop_never-opened-retire.txt` | exit 1: 15 live cells FAIL |
| r3 without the "kept open under a tracked item" option | `enum_r3_drop_tracked-item.txt` | exit 0: this option is not load-bearing for liveness, because withdrawal always gives another way out; it is kept as an operator choice, not as a liveness rule |

The model also forbids opening a contribution once mainstream already holds a fix (clause (D) applies instead),
and it allows "our fix is in mainstream" only after a contribution was opened.

## The retirement test of the §11.4.288 amendment note

`cherry_exp.sh` builds throwaway repositories and records (`cherry_exp.txt`):

- Without the `<base>` limit, `git cherry <fork>/main <contribution-branch>` lists the newer upstream commits
  as `+`, so a fully merged contribution branch never passes (case 1).
- With `<base>` = `git merge-base <contribution-branch> <upstream>/main`, only the fix commit is listed and
  it is `-` (case 1).
- A fix adapted to the newer base and genuinely lost work are both `+` (cases 2 and 3): `git cherry` cannot
  tell them apart, which is why the note requires a verified `git bundle` before such a branch retires.
- The bundle verifies, and a clone of it restores the commit (case 4).

## Clause-assertion test runs

| File | Run | Result |
| --- | --- | --- |
| `red_test_engine_31c5cb2c.txt` | the round-3 test against the engine of `31c5cb2c` (no clause step) | exit 1: 84 of 85 gate cases fail (only C7 passes) |
| `red_test_before_r3.txt` | the round-3 test against the engine, data pack and text of `c5242a16` | exit 1: 24 cases fail |
| `green_test_r3.txt` | the round-3 test against the round-3 tree | exit 0: every case as expected, 23 of 23 rows covered |

## Honest boundary

The enumeration checks the author's encoding of the text, not the text itself: the vocabulary needle ties the
state names to `Constitution.md`, but the events and the retirement rules are a hand-written model. A rule
the model gets wrong is not caught here; that stays the independent review's job (§11.4.142). World events are
modelled optimistically (an upstream may act at any time), so "no trap" means a way out exists, not that it
will be taken.

## Erratum (2026-12-08)

The result "0 live cells FAIL" in the table above holds only for the model `enum_paths.py` encodes: one fix per
fork and an `unreadable` read-back that always clears. The round-4 independent review (finding B7g) showed that
this README presented it as a property of the round-3 text without that limit. The round-5 instrument
(`../anchor_305_round5_2026-12-07/enum_paths_r5.py`), run in its round-3 mode on the round-3 text of commit
`4403d5b2`, finds:

| Variant | File | Result |
| --- | --- | --- |
| none (one fix per fork, `unreadable` clears) | `../anchor_305_round5_2026-12-07/red_r3.txt` | exit 1: 0 live cells FAIL, but 4 unsafe multi-fix returns (a return that drops a fix still missing from mainstream) |
| `permanent-unreadable+branch-must-end` | `../anchor_305_round5_2026-12-07/red_r3_permanent-unreadable+branch-must-end.txt` | exit 1: 27 live cells FAIL, 4 unsafe multi-fix returns |
| `fix-abandoned-before-pin` | `../anchor_305_round5_2026-12-07/red_r3_fix-abandoned-before-pin.txt` | exit 1: 3 live cells FAIL (a `forked` row with no expiry), 4 unsafe multi-fix returns |

The round-3 text therefore had traps and an unsafe return that this directory's run did not model. The fix is
the round-5 text; its evidence is in `../anchor_305_round5_2026-12-07/README.md`. The files of this directory
are unchanged.
