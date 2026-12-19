# HLBA-2 v2 revision 2 — gate model, fixtures and mutation check

**Revision:** 1
**Last modified:** 2026-12-19T17:00:00Z

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19T17:00:00Z |
| Status | draft |
| Status summary | Evidence for [the HLBA-2 v2 proposal, revision 2](../../findings/hlba2_proposal_v2.md): the author's model of the three owed gates, 27 fixtures and a 16-mutation check. The model is NOT the gate code (none exists); it shows the text's rules are decidable and the fixtures discriminate. |
| Issues | Roadmap-Item: CON-641 |
| Issues summary | Nothing here closes CON-641. |
| Fixed | — |
| Fixed summary | — |
| Continuation | Review round 2 may rerun `python3 model.py fixtures/*.json` and `python3 mutate.py`. |

## Table of contents

- [Files](#files)
- [Results](#results)

## Files

- `model.py`: the model (exit codes 0 PASS, 1 FAIL, 2 BLIND, 3 SKIP), extending the round-1 reviewer's literal model.
- `mkfix.py`: writes `fixtures/*.json` (M1 to M9, controls C0 to C2, carriers G1 and G3, new cases for waivers, the window and BLIND).
- `mutate.py`: applies 16 single-construct mutations to `model.py`; each must make a fixture wrong.
- `results.txt`, `mutation_results.txt`: captured output of the two runs.

## Results

27 of 27 fixtures give the wanted exit triple; 16 of 16 mutations are killed. M8 (a record about a file that is not the shipped file) is wanted PASS because the binding is UNENFORCED and listed so in the proposal.
