# HLBA-2 v2 revision 3 — decision table, model, fixtures and mutation set

**Revision:** 1
**Last modified:** 2026-12-19T20:30:00Z

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19T20:30:00Z |
| Status | draft |
| Status summary | Evidence for [the HLBA-2 v2 proposal, revision 3](../../findings/hlba2_proposal_v2.md): the author's model of the three owed gates, generated from one decision table. The model is NOT the gate code (none exists); it shows the rules are decidable and the fixtures discriminate. |
| Issues | Roadmap-Item: CON-641 |
| Issues summary | Gate code owed; see the proposal. |
| Fixed | — |
| Fixed summary | — |
| Continuation | Review round 3. |

## Table of contents

- [Files](#files)
- [Results](#results)
- [Honest limits](#honest-limits)

## Files

- `decision_table.tsv` — the 31 rows (source of the table in the proposal; `render_table.py --check <doc>` verifies the proposal section).
- `model.py` — implements the table row by row; `python3 model.py fixtures/*.json` checks triple and fired rows.
- `mkfix.py` — generates `fixtures/` (124 files, lower-case names) from the table; expected triples come from a separate function.
- `mkreviewer.py` — ports the 17 round-2 reviewer fixtures plus `r10b` into `reviewer_fixtures/` with the stated differences.
- `mutate.py` — the mechanical set: per row "never fires" and "always fires" (62) plus 9 construct mutants (71).
- `mutate_sub.py` — 8 hand-picked sub-condition mutants, not exhaustive.

## Results

- [results.txt](results.txt): 124 of 124 fixtures OK.
- [mutation_results.txt](mutation_results.txt): 71 mutants, 71 killed, 0 survived.
- [mutation_sub_results.txt](mutation_sub_results.txt): 8 of 8 killed after two fixtures were added.
- [reviewer_results.txt](reviewer_results.txt): 18 of 18 give the revision-3 result; seven differ from the reviewer's wanted triple for a reason noted in each fixture.

## Honest limits

Nothing here proves every sub-condition of every row is killed by a mutation; only the mechanical set above is claimed.
