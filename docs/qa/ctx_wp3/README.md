# Context efficiency WP3: evidence

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T22:00:00Z |
| Status | PROVISIONAL, independent review owed |

Roadmap-Item: CON-PENDING-CTXOPT-WP3. Evidence for the shadow router (`scripts/context/router.py`), its golden fixtures, recall measurement, gate `CM-CONTEXT-ROUTER-SHADOW` and the bounded fallback of `governance_subset.py`. See the guides in [docs/scripts](../../scripts/README.md).

## Files

- `red_run.txt`: router suite before the router existed (11 passed, 38 failed).
- `red_run_governance_subset.txt`: the bounded-fallback suite against the original tool (2 passed, 10 failed). The tool change was written before its test; the RED was shown afterwards against a copy of the original file.
- `independent_first_run.txt`: FIRST run of the 36 independently labelled fixtures, before any tuning: recall 58 of 70 = 0.8286, 8 fixtures failed. This is the honest independent number.
- `mutation_run_router_first.txt`: tail of the first run: router suite 50 passed; 16 of 18 router mutants killed, 2 survived (`class-order-by-name`, `should-not-excluding-must`). Four checks were then added to `test_router.sh` (54 checks) and both mutants were re-run by hand against the new suite and killed.
- `gate_mutation_run.txt`: the gate's paired test (final run; first run left 2 survivors that were fixed, see the CHANGELOG).

## Measured (bytes/4 is a proxy, not a tokenizer count)

- 59 dev and holdout fixtures x 3 runs: recall 1.0 (dev 1.0, holdout 1.0), recall inside the budget 0.9577, 2.41 extra ids per fixture, p95 latency 0.107 s, byte-identical runs.
- 36 independent fixtures x 3 runs: recall 1.0 after tuning (first run 0.8286), inside the budget 0.9714, 2.81 extra ids, p95 0.105 s.
- Gate on the real tree: VERDICT PASS in about 26 s.

## Not verified

- The dev and holdout labels and the pin table were written by the same agent: the holdout is not independent and its 1.0 is optimistic. The independent labeller read about 90 characters of each card; fixture 24 (`es_translate_pdf`) was relabelled by the author after the first run. After tuning, the independent set is no longer independent.
- No live agent session and no hook: the router runs on payload files only; WP9 and WP10 are not done.
- Non-English fixtures expect the fallback, not anchors.
- The credential class is 29,522 B here (10 + 303), the plan quoted 33,992 B.
- Latency includes Python start-up on this host only.
- The full sweep and the full test suite were not run.
