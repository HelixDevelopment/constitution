# covenant_clause_assertions_mutation_test.sh — §1.1 paired test of the compact-vs-canonical clause assertions

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-07 |
| Last modified | 2026-12-08T23:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why the step exists](#why-the-step-exists)
- [The cases](#the-cases)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/gates/covenant_clause_assertions_mutation_test.sh` is the paired §1.1 test of the clause-assertion
step in `scripts/gates/lib/covenant_propagation_engine.sh`. That step reads the data pack
`scripts/gates/covenant_clause_assertions.tsv`: rows of `<anchor> <clause> <scope> <kind> <literal>`, where
scope is `canonical`, `compact` or `both` and kind is `require` or `forbid`. For the anchor a
`CM-COVENANT-114-<N>-PROPAGATION` gate checks, every row's literal must appear (require) or must not appear
(forbid) in the canonical `Constitution.md` block, in every compact carrier block, or both.

The test copies the governance files, the engine, the data packs and two gate wrappers into a `mktemp`
sandbox, plants known texts, runs the real gate there and checks its exit code and output. It never edits
the tracked tree, and it proves that with a sha256 check at the end (the data pack is in that check).

On success the gate prints `CLAUSE-LITERALS-PRESENT` (renamed on 2026-12-07 from `CLAUSE-CONSISTENT`,
which claimed more than the step proves): the pinned phrases are present or absent as required, nothing more.

The data pack is validated as a whole before its rows are filtered by anchor. A malformed row of ANY anchor
therefore makes EVERY `CM-COVENANT-114-<N>-PROPAGATION` gate BLIND (exit 2), not only the gate of that row's
anchor. This is fail-closed by design: a row the engine cannot read is never silently skipped (case RM7).

## Why the step exists

The propagation engine proves the four carrier blocks of an anchor are byte-identical to EACH OTHER
(§11.4.227(B)). The independent review of §11.4.305 on 2026-12-07 found the compact carrier text
contradicting the canonical text in clauses (A) and (D) while every propagation gate stayed green: identical
copies of a wrong summary pass a lockstep check. Semantic equivalence of two texts is not decidable
(§11.4.227(C)); the step checks the decidable projection, a set of pinned normative phrases.

## The cases

| Case | What it plants | Expected |
| --- | --- | --- |
| C0 BASELINE | nothing | exit 0, `CLAUSE-LITERALS-PRESENT` |
| C1 OLD-A-COMPACT | the old clause (A) compact wording, identically in all four carriers | exit 1, `CLAUSE-DIVERGENT (A)`; the lockstep line stays clean, so only the clause step can catch it |
| C2 OLD-D-COMPACT | the old clause (D) compact wording | exit 1, `CLAUSE-DIVERGENT (D)` |
| C3 OLD-D-CANONICAL | the old canonical (D) narrowing | exit 1, `CLAUSE-DIVERGENT (D) canonical` |
| C4 NEGATIVE-CONTROL | a harmless identical edit in all four carriers | exit 0 (no false refusal, §11.4.201(1)) |
| C5 CANON-ABSENT | `Constitution.md` removed | exit 2 BLIND, never a pass |
| C6 BAD-ROW | a data-pack row with a scope outside the closed set | exit 2 BLIND |
| C7 OTHER-ANCHOR | nothing; the §11.4.304 gate is run | exit 0 and no CLAUSE line (an anchor with no rows is unaffected) |
| C8 ENGINE-MUTANT | the clause step disabled in the engine copy, then C1 | exit 0: proves the C1 FAIL comes from the step |
| C9 CANON-DUPLICATED | the canonical heading duplicated | exit 2 BLIND |
| C10 FOREIGN-ROOT | `--root` a tree that neither is nor vendors the canon | exit 0, `CLAUSE-ASSERTIONS-NOT-APPLICABLE` |

C10 exists because the per-anchor §1.1 tests run the real gate against synthetic fixture trees; comparing
their synthetic carriers with the real canon would be a false refusal.

The round-3 review (2026-12-07) added two more groups:

| Case | What it does | Expected |
| --- | --- | --- |
| RM1 to RM6, RM8 | the reviewer's own mutations, adopted verbatim: (A) a "makes no fork" clause added; (D) GREEN-with-failing-ancestry made to refuse the return; the fork namespace put on the own-org list with `third_party: false`; the canonical own-org rule inverted; the (C)(1) no-push rule inverted; the (I) disclosure rule weakened; (D) reversed with the old pinned literals parked in an aside | exit 1, `CLAUSE-DIVERGENT` |
| RM7 | one malformed row for another anchor (`11.4.999`), then the §11.4.304 gate | exit 2 BLIND (fail-closed, see above) |
| ROW-n-canonical / ROW-n-compact | for every data-pack row of §11.4.305 and every text the row covers: a require literal broken by a marker inserted at a word boundary that breaks no other row, or a forbid literal planted right after the Honest-boundary lead (canonical) or right after the `**Canonical authority:**` lead (compact) | exit 1, the verdict names that literal |
| ROW-n-...-DELETED | the same mutation with that one row deleted from the sandbox data pack | exit 0, `CLAUSE-LITERALS-PRESENT`: the row is load-bearing on its own |
| ROWS-COVERED | every data-pack row of §11.4.305 has at least one ROW case | all rows covered |

Round 5 (2026-12-08) added one more group and completed the data pack:

| Case | What it does | Expected |
| --- | --- | --- |
| NM1 to NM8 (no NM4) | the round-4 reviewer's mutations that touch the §11.4.305 block, adopted verbatim: the compact "never a silent permanent fork" removed, the CLA given to an agent, RED made not to refuse the return, the return basis put back into the lifecycle list, `third_party: true` and the Terms third-party rule inverted, the bundle-before-delete sentence deleted, §11.4.302(E) made to bind the fork | exit 1, `CLAUSE-DIVERGENT` |

NM4, NM9 and NM10 edit the §11.4.288 amendment note, which lies outside the §11.4.305 block; the pinned-literal
layer cannot see them by design, and the reviewed-digest lock catches them (see
`covenant_reviewed_digests_mutation_test.md`). Since round 5 the sandbox copies the digest pack WITHOUT its
§11.4.305 rows, so every case here measures the pinned-literal layer alone, not the digest lock.

The round-5 data pack also replaced the row `third_party: true` (scope `both`), which either of two canonical
occurrences satisfied, with two longer rows, and added a canonical row with the whole lifecycle list, because
the forbid row of clause (F) blocks the return basis only in its old slash-joined position.

With 50 rows (9 of scope `both`) there were 59 ROW cases and 59 DELETED twins: 144 gate cases in all
(C0 to C10, RM1 to RM8, seven NM cases and 118 ROW cases), plus the ROWS-COVERED and UNTOUCHED checks of the
test itself. The current counts (67 rows, 220 gate cases) are in [Last verified](#last-verified).

RED first, measured on 2026-12-07:

- Against the engine of commit `31c5cb2c` (before the clause step existed), with the current text and data
  pack: 84 of the 85 gate cases failed. Only C7 passed, because an anchor with no rows is unaffected either way.
- Against the engine, data pack (8 rows) and text of commit `c5242a16`: 24 cases failed. They were C0 and C4
  (the old verdict word), RM1 to RM6 and RM8 (the reviewer's mutations survived), and the 15 DELETED twins
  of the 8 rows then in the pack (the old verdict word).
- Round 5, against the text and data pack of commit `4403d5b2`: the seven NM cases failed (the reviewer's
  mutations survived the literal layer) and every other case was as expected
  (`docs/qa/anchor_305_round5_2026-12-07/red_clause_test_nm_head.txt`).
- The round-2 note in this file ("every case except C7 failed") referred to the 11 cases C0 to C10. The
  round-3 reviewer measured it as 10 of 11; the test header had listed 7 and the round-2 commit message said
  9 of 10. All three counts are superseded by the two measurements above.

## Prerequisites

`bash`, `python3` (used only to plant texts), coreutils, and in the repository: `Constitution.md`, the four
carriers, `scripts/gates/lib/covenant_propagation_engine.sh`, `scripts/gates/lib/pointer_carrier.sh`,
`scripts/lib/gate_env_override.sh`, both data packs and the §11.4.305 and §11.4.304 wrappers.

## Usage examples

```bash
bash scripts/gates/covenant_clause_assertions_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every case as expected |
| `1` | at least one case not as expected (the case and the gate's last output lines are printed) |
| `2` | environment error: a prerequisite file or `python3` missing, or no sandbox could be made |

## What a FAIL means, and the top three causes

1. The engine's clause step was removed or bypassed: C1 to C3 report exit 0.
2. A pinned literal in the data pack no longer matches the current canonical or compact text: C0 fails
   with `CLAUSE-DIVERGENT`. Fix the text or the row so that both say the same thing; never delete a row to
   make the test pass.
3. A plant reports "found N times": the planted wording no longer occurs exactly once, usually because
   the anchor text changed. Re-anchor the case to the current text.

## Honest boundary

The step and this test prove only the pinned phrases. A contradiction worded with none of them passes; that
stays a review finding (§11.4.142). A forbid row blocks the old wording exactly as written: the same
contradiction reworded passes. The ROW cases prove that each row can fail on its own; they do not prove that
the rows cover every normative sentence. The step covers the repository the engine lives in and consumers that
vendor it as `constitution/`; a consumer vendoring it under another path is not checked by the step.

## Related scripts

- `scripts/gates/lib/covenant_propagation_engine.sh` — the step (`_cpe_clause_assertions`).
- `scripts/gates/covenant_clause_assertions.tsv` — the pinned literals.
- `scripts/gates/cm_covenant_114_305_propagation.sh` — the gate with rows today.
- `scripts/gates/covenant_propagation_engine_compact_mutation_test.sh` — the engine's other self-test.
- `scripts/gates/covenant_reviewed_digests_mutation_test.sh` — the paired test of the reviewed-digest lock.

## Last verified

2026-12-08 (round 2 of the structural vehicle anchor2): all 220 gate cases, ROWS-COVERED (67 of 67 rows) and the
untouched check passed (exit 0) in three runs with identical results
(`docs/qa/anchor_305_round2_2026-12-08/green_clause_test_run_{1,2,3}.txt`). 220 gate cases = C0 to C10 (11) +
RM1 to RM8 (8) + seven NM cases + 194 ROW cases (97 rows-by-text: 67 rows, 30 of scope `both`, each with its
DELETED twin). Against tip `45550003` the data pack gained 18 rows and lost 12: 6 compact-scope rows were removed
because their sentences are no longer in the rebuilt compact excerpt selection (each keeps its canonical-scope
row, so the canonical text is still pinned; the compact line simply no longer carries those sentences), 3 rows
moved to canonical scope, 3 rows changed literal ((D) the return sentence, now pinned from its sentence lead so
the RM8 parking cannot satisfy it; (D) the integrity-defect sentence that replaced the contradiction wording;
(D) the upstream-regression sentence, which now reopens the row), and 12 rows are new (Terms 2, (B) 1, (C) 1,
(D)(6) 1, (E) 3, (F) 3 including one forbid, (I) 1). RM2 and RM8 were retargeted to the new compact (D) sentence,
RM3's second pair now targets the canonical text, and the compact insertion point of the ROW cases is the
`**Canonical authority:**` line (the old Honest-boundary lead is no longer in the compact selection). The
script's `INT`/`TERM` traps now exit (130 / 143) instead of resuming after cleanup.

Earlier: 2026-12-08 (structural re-scope, vehicle anchor2): all 188 gate cases, ROWS-COVERED (61 of 61 rows) and the
untouched check passed (exit 0) (`docs/qa/anchor_305_structural_2026-12-08/green_clause_test.txt`). In this
re-scope the compact block of §11.4.305 became verbatim canonical excerpts, so 22 pinned literals were moved to the
canonical wording (canonical rows 33, 41 and 47 to the amended clauses) and 11 rows were added (10 `both require`,
1 `both forbid`); no row was deleted. The sandbox engine copy now removes the reviewed-digest call and the
compact-excerpt call, and the RM/NM plants were moved to the excerpt text.

Earlier: 2026-12-08 (round 5): all 144 gate cases, ROWS-COVERED (50 of 50 rows) and the untouched check passed (exit 0) on the round-5 worktree (`docs/qa/anchor_305_round5_2026-12-07/green_clause_test.txt`).
