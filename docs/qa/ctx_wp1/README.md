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
- `green_run.txt`: the suite with the tool (36 passed, 0 failed) and `--check`.
- `mutation_run.txt`: 26 mutants of `build_layers.py`, control passes, 26 killed, 0 survived.
- `gate_run.txt`, `gate_mutation_run.txt`: the gate verdict PASS; 7 cases and 6 of 6 wrapper mutants killed.
- `validate_structure_after.txt`, `validate_structure_before_main.txt`: `progressive/validate_structure.py` after the change and on `main`; the same two failures remain (unmirrored §11.4.137, §11.4.139, §11.4.149, §11.4.163; a placeholder in `progressive/evidence/STRUCTURE.json`).
- `footprint.json`: WP0 harness output for `progressive/index.md` (4,792 B, 1,198 est tokens) and `progressive/cards.json` (113,934 B, 28,484 est tokens). Token figures are bytes/4, no tokenizer was available. The per-session total it prints for Claude adds both files as if loaded; nothing loads them yet.

## Not verified

- No human compared each card with its rule (review owed); cards are verbatim excerpts chosen by a rule, some are later partial sentences, and §11 has only a heading card.
- The anchor count is 322, not 317 (see the changelog).
- The full sweep and the full test suite were not run.
- No live session consumes L1 or the cards (WP3, WP4); the L0 size is the 6,144 B budget, not a measurement.
