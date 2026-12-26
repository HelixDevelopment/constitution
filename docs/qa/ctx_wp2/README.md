# Context efficiency WP2: evidence

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-25 |
| Last modified | 2026-12-26T12:00:00Z |
| Status | PROVISIONAL, independent review owed (round 4, the one extra round) |

Roadmap-Item: CON-PENDING-CTXOPT-WP2. Evidence for the generated L0 core (`progressive/core.md`) and the footprint gate `CM-CONTEXT-FOOTPRINT-BUDGET`.

## Files

- `red_run_core_layer.txt`: `tests/context/test_core_layer.sh` before the generator code (round 1: 7 passed, 15 failed).
- `green_run_core_layer.txt`: the same suite after round 4 (43 passed, 0 failed).
- `red_run_footprint_gate.txt`: gate test against an absent engine. Honest note: the engine was written before the gate test, so this RED is against an absent engine, not against a failing one.
- `footprint_gate_mutation_run.txt`: gate test after round 2 (34 cases passed, 22 mutants killed, 0 survived; case 34 cuts §12.1 items 5 and 6 and drops the head, core regenerated consistently).
- `core_layer_mutation_run.txt`: 15 mutants of the core part of the builder, 15 killed, 0 survived.
- `footprint.json`: machine-written measurement of the real tree (schema `helix.context.footprint/1`).

## Measured (bytes; tokens are bytes/4, not a tokenizer)

| Layer or form | Bytes | Limit |
| --- | --- | --- |
| L0 core | 5,913 | 6,144 |
| L1 index | 5,047 | 6,144 |
| core form (L0 + L1) | 10,960 | 12,288 |
| cards.json | 151,835 | |
| cards form (L0 + L1 + cards) | 162,795 | 179,329 (measured + 10 %, ceiling 210,000) |

The four carriers stay `full` and are measured and printed only, NOT judged (WP9 flips them): CLAUDE.md 746,803 B, AGENTS.md 809,130 B, GEMINI.md 746,264 B, QWEN.md 739,353 B. Their ceiling is owed as OWED-GATE-213.

## What the old hand-written core held and the new one does not (F15)

Dropped from L0 (still in L1/L2/L3): the FAIL-bluff rule, the paired-mutation rule, "deterministic script logic is supreme", the no-placeholder rule, the hardlinked `.git` backup rule, the credentials-in-`accounts.md` pointer, the review-round budget, the definition of done, the `HELIX_CONSTITUTION_MODE` help text. Whether any returns to L0 is a review decision (231 B free). Reboot, poweroff and halt are not in the §12 rule files, so the core does not claim them.

## Not verified

- No independent review of round 4 (§11.4.142 / §11.4.209 owed).
- tiktoken is absent on this host: no real tokenizer count; the proxy is bytes/4.
- No live session loads the core (WP3, WP9). Whether a model keeps the rules from the core alone is not measured.
- Core spans are verbatim canon with `reviewed_sha`; the required phrases in `core_required.json` were chosen by me, so they are a floor, not proof that each rule is complete.
- Full sweep and full suite not run; checks run are listed in the PR. `validate_tokens` and the `PREFLIGHT_MANIFEST.json` hash of `core.md` were not re-run (the manifest did not match on base either, F16).
- Equivalent mutants (not listed): the core-form limit inside the builder (bounded by the two layer budgets) and the second unknown-anchor check.
- `docs/accesses`-style project paths: only that one literal is refused as project-specific.
