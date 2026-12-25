# Context efficiency WP2: evidence

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T21:45:00Z |
| Status | PROVISIONAL, independent review owed |

Roadmap-Item: CON-PENDING-CTXOPT-WP2. Evidence for the generated L0 core (`progressive/core.md`) and the footprint gate `CM-CONTEXT-FOOTPRINT-BUDGET`.

## Files

- `red_run_core_layer.txt`: `tests/context/test_core_layer.sh` before the generator code (7 passed, 15 failed).
- `green_run_core_layer.txt`: the same suite after the generator (22 checks at that time; it now has 28).
- `red_run_footprint_gate.txt`: gate test against an absent engine. Honest note: the engine was written before the gate test, so this RED is against an absent engine, not against a failing one.
- `footprint_gate_mutation_run.txt`: gate mutation run (22 passed or killed, 0 failed).
- `core_layer_mutation_run.txt`: 10 mutants of the core part of the builder, 10 killed, 0 survived.
- `footprint.json`: machine-written measurement of the real tree (schema `helix.context.footprint/1`), verdict PASS.

## Measured (bytes; tokens are bytes/4, not a tokenizer)

| Layer or form | Bytes | Limit |
| --- | --- | --- |
| L0 core | 4,973 | 6,144 |
| L1 index | 5,047 | 6,144 |
| core form (L0 + L1) | 10,020 | 12,288 |
| cards.json | 151,835 | |
| cards form (L0 + L1 + cards) | 163,026 | 179,329 (measured + 10 %, ceiling 210,000) |

Carriers stay `full` (WP9 flips them): CLAUDE.md 746,803 B, AGENTS.md 809,130 B, GEMINI.md 746,264 B, QWEN.md 739,353 B.

## Not verified

- No independent review yet (§11.4.142 / §11.4.209 owed).
- tiktoken is absent on this host: no real tokenizer count; the proxy is bytes/4.
- No live session loads the core (WP3, WP9). Whether a model keeps the rules from the core alone is not measured.
- The core rules are verbatim spans or cards; nobody compared them with canon by hand except through the `reviewed_sha` binding.
- Full sweep and full suite not run. `validate_tokens` and the evidence `PREFLIGHT_MANIFEST.json` hash of `core.md` were not re-run (the manifest verify needs a throwaway clone).
- The unknown-anchor check is duplicated in the builder, so its mutant is equivalent and not listed.
