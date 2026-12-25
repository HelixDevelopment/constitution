# Context efficiency WP3: evidence

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-25 |
| Last modified | 2026-12-26T00:00:00Z |
| Status | PROVISIONAL, independent review owed |

Roadmap-Item: CON-PENDING-CTXOPT-WP3. Evidence for the shadow router (`scripts/context/router.py`), its golden fixtures, recall measurement, gate `CM-CONTEXT-ROUTER-SHADOW` and the bounded fallback of `governance_subset.py`. See the guides in [docs/scripts](../../scripts/README.md).

## Files

- `red_run.txt`: router suite before the router existed (11 passed, 38 failed).
- `red_run_governance_subset.txt`: the bounded-fallback suite against the original tool (2 passed, 10 failed). The tool change was written before its test; the RED was shown afterwards against a copy of the original file.
- `independent_first_run.txt`: FIRST run of the 36 independently labelled fixtures, before any tuning: recall 58 of 70 = 0.8286, 8 fixtures failed. This is the honest independent number.
- `mutation_run_router_first.txt`: tail of the first run: router suite 50 passed; 16 of 18 router mutants killed, 2 survived (`class-order-by-name`, `should-not-excluding-must`). Four checks were then added to `test_router.sh` (54 checks) and both mutants were re-run by hand against the new suite and killed.
- `mutation_run_round2.txt`: round 2 (review of PR 147, NO-GO): the router mutation run with the 12 reviewer mutants R1 to R12 adapted to the rewritten classifier plus new mutants (ids cap, unclassified risk, fail-closed escapes, log and salt modes, hash salt, command cap). 37 killed and 3 survived on the first run (R4 budget, salt file mode, empty class table); R4 and the salt mode were killed after two checks were added (re-run in the same file); the empty-class-table mutant was REMOVED as redundant (the required-classes check rejects an empty table independently), not fixed. 39 mutants killed in all.
- `unseen_run_round2.txt`: the 56 reviewer prompts of round 1 as a separate UNSEEN set (`tests/context/unseen/reviewer_r1.json`, runner `router_unseen.py`, never gating).
- `gate_mutation_run.txt`: the gate's paired test (final run; first run left 2 survivors that were fixed, see the CHANGELOG).

## Measured (bytes/4 is a proxy, not a tokenizer count)

- 59 dev and holdout fixtures x 3 runs: recall 1.0 (dev 1.0, holdout 1.0), recall inside the budget 0.9577, 2.41 extra ids per fixture, p95 latency 0.107 s, byte-identical runs.
- 36 independent fixtures x 3 runs: recall 1.0 after tuning (first run 0.8286), inside the budget 0.9714, 2.81 extra ids, p95 0.105 s.
- Gate on the real tree: VERDICT PASS in about 26 s.

## Unseen recall (round 2, plain statement)

- On the 56 prompts the reviewer wrote (63 anchor labels, one reviewer's judgement, so a proxy), recall is 0.3651 (23 of 63): set A (unpinned plain prompts) 0.2308, set B (paraphrase of a pinned rule) 0.1176, set C (canon words, unpinned) 0.75. 19 of the 56 prompts miss silently; 15 more miss but now raise the bounded fallback instead of returning nothing. Round 1 numbers on the same prompts were A 0.154, B 0.059, C 0.200.
- The golden 1.0 above is author-labelled and the tables were tuned on it: it is NOT an estimate of recall on prompts nobody tuned against. Plain-language prompts with no trigger word are largely not matched by this keyword router. The prompts were not pinned one by one; they are measured only.
- The confidence threshold (card-word overlap 3) is a trade-off: 4 failed an independent fixture, 3 flags more prompts as low confidence (fallback) at the cost of more fallback output.

## Disclosures

- `router.py` is a second selection engine next to `governance_subset.py`; plan 2.2 said "no second selection engine". It stays separate (shadow, event-driven); unification is not done.
- Round 2 fixed: the command classifier as classes (newlines, keywords, wrappers with options, git and gh global options, shell -c, heredocs, substitutions, ssh, eval, xargs, secret and carrier files from any command; `unresolved` plus fallback when a risk token matches no class), the fail-closed path decodes the payload JSON, malformed or empty tables and deep payloads give exit 2 with JSON, `max_listed_ids` is enforced, fail-closed events are logged, the log holds a salted hash and no declaration text. Class-wise cases: `tests/context/router_cases.py` (199 checks).
- Not done: F11 (the governance_subset verify trusts the recorded table path) is not changed. The gate paired test survivor `check-data-unreadable-ignored` was removed as redundant, not fixed.

## Not verified

- The dev and holdout labels and the pin table were written by the same agent: the holdout is not independent and its 1.0 is optimistic. The independent labeller read about 90 characters of each card; fixture 24 (`es_translate_pdf`) was relabelled by the author after the first run. After tuning, the independent set is no longer independent.
- No live agent session and no hook: the router runs on payload files only; WP9 and WP10 are not done.
- Non-English fixtures expect the fallback, not anchors.
- The credential class is 29,522 B here (10 + 303), the plan quoted 33,992 B.
- Latency includes Python start-up on this host only.
- The full sweep and the full test suite were not run.
