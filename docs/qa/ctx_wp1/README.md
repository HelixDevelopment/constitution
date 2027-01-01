# Context efficiency WP1: evidence

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T10:00:00Z |
| Status | PROVISIONAL, independent review owed |

Roadmap-Item: CON-PENDING-CTXOPT-WP1. Evidence for the generated L1 index, L2 cards and the gate that keeps them reproducible.

## Files

- `red_run.txt`: the suite before the tool existed (3 passed, 18 failed; test T10 passed only because python could not open the missing script).
- `green_run.txt`: the suite with the tool (round 3: 114 passed, 0 failed) and `--check`.
- `mutation_run.txt`: round 2: 57 mutants (own + reviewer R1 to R9 equivalents); first run killed 47 and left 10 survivors (named in the file), tests were strengthened and the 10 re-run: 57 of 57 killed. The file holds both runs.
- `gate_run.txt`, `gate_mutation_run.txt`: the gate verdict PASS; 7 cases and 6 of 6 wrapper mutants killed.
- `validate_structure_after.txt`, `validate_structure_before_main.txt`: `progressive/validate_structure.py` after the change and on `main`; the same two failures remain (unmirrored §11.4.137, §11.4.139, §11.4.149, §11.4.163; a placeholder in `progressive/evidence/STRUCTURE.json`).
- `footprint.json`: WP0 harness output for `progressive/index.md` (round 1: 4,792 B; round 2: 5,047 B) and `progressive/cards.json` (round 1: 113,934 B; round 2: 141,863 B; round 3 cards.json is 151,221 B, but footprint.json was not regenerated in round 3). Token figures are bytes/4, no tokenizer was available. The per-session total it prints for Claude adds both files as if loaded; nothing loads them yet.

## Not verified

- Cards: all 332 card texts were read alone; the 49 hand-reviewed overrides were each compared with the opening and operative paragraph of their anchor. No full line-by-line comparison of every card against its whole rule file was done, and the ~283 heuristic cards were not individually reviewed (several are fragmentary sub-sentences). Review owed.
- The anchor count is 332 after round 2 (322 in round 1; the numbered sections §1 to §7 and Appendix.A to C were added).
- The full sweep and the full test suite were not run.
- No live session consumes L1 or the cards (WP3, WP4); the L0 size is the 6,144 B budget, not a measurement.
