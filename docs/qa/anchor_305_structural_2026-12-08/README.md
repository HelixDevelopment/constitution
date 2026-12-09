# §11.4.305 structural re-scope — compact block as canonical excerpts, one pin set over every state, two machines

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T18:00:00Z |
| Status | active — producer evidence, not an independent review |

## Context

Round 5 of the independent review of §11.4.305 (vehicle `wt-anchor`, tip `4a941797`) ended at the round budget
(`R_max` 5, §11.4.276) with a NO-GO. Under the operator decision of 2026-12-08 the item was re-scoped
structurally with a fresh budget as a new vehicle, branched from `4a941797`; the old vehicle was not edited. This
folder is the fixer's evidence. It does not claim a GO (§11.4.240): the digests in
`scripts/gates/covenant_reviewed_digests.tsv` are recorded `producer:` and need an independent review.

## Finding classes and how each was closed

| Class | What it is | Structural change |
| --- | --- | --- |
| C1 | the compact carrier block was a paraphrase and drifted from the canonical text | the compact block is now the canonical title plus 37 verbatim canonical sentences; engine step `_cpe_compact_excerpts` checks each byte for byte (148 excerpt checks over four carriers) |
| C2 | paths through the lifecycle were not enumerated | path model `pinset_model.py`: every (state, carriage, verdict, decision) combination of the pin set (model A, 40,656 cases) and of the contribution machine (model B, 242 cases) |
| C3 | obligations were not scoped to states (expiry, close, re-run) | the pin set covers every carried row in any state; only open rows close as `returned-to-mainstream`; expiry for open rows only |
| C4 | row lifecycle and contribution state were one machine | two machines; escalation of a terminal row's contribution touches the branch only; stale and expiry triggers separate |
| C5 | an operator question was owed | not answered here; listed as a concern for the operator (§11.4.66) |
| C6 | hygiene (§11.4.288 note base, digest record role, row floors) | §11.4.288 note fallback base; digest review field must start `producer: ` or `independent-review: `; row floors in the digest and excerpt packs |
| C7 | id collision and coupling (DS-6, DS-7) | not fixed: re-minting ids waits for the operator's allocator decision; the new FIX COMMITS field couples the register to clause (F) |

## RED and GREEN

| Instrument | RED | GREEN |
| --- | --- | --- |
| `covenant_compact_excerpts_mutation_test.sh` | 9 pass / 6 fail on the `4a941797` text, X0 failing (`red_excerpt_test_on_4a941797_text.txt`) | 15 / 0 (`green_excerpt_test.txt`) |
| `covenant_reviewed_digests_mutation_test.sh` | 12 of 39 fail on the `4a941797` engine and pack (`red_digest_test_on_4a941797_engine.txt`) | 39 / 39 (`green_digest_test.txt`) |
| `covenant_clause_assertions_mutation_test.sh` | — (literals retargeted, see below) | 188 gate cases, 61 of 61 rows covered, exit 0 (`green_clause_test.txt`) |
| `pinset_model.py` | the `4a941797` canonical and compact rules violate invariants I1, I1b, I2, I4, I5 (model A) and E1, E3, E4 (model B) | 0 violations; mutants P1-P5, Q1-Q3 and controls all killed (`pinset_model_green.txt`) |

EM1-EM3 of the digest test also pass on the `4a941797` engine: they close test gaps, not engine defects.

## Engine mutants

`own_engine_mutants.txt`: OM1 to OM9 (digest row floor off, role check off, strict switch ignored, excerpt start,
end, length, title, trailing-text and row-floor checks off). Killed 9, survived 0.

## Clause pins

22 literals of `covenant_clause_assertions.tsv` were moved to the canonical wording (the compact block no longer
has its own wording), 11 rows were added, none deleted (61 rows, 20 of them scoped `both`). Changing pinned
wording is review territory: each changed row is listed in the commit diff for the independent review.

## Honest boundary

The excerpt check proves every compact sentence is canonical; it does not prove the selection is a good summary.
The path model checks the rules as the fixer encoded them from the text; the encoding itself is part of what the
review must check. The full-suite manifest still has the 4 missing census rows and the stale guide block that
`4a941797` already had (5 problems before and after).
