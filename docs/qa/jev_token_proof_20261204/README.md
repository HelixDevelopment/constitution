# Jev decision layer — measured token proof (§11.4.283)

**Revision:** 1
**Last modified:** 2026-12-04T00:00:00Z

**What this is.** The evidence pack behind `scripts/jev/jev-token-proof.sh`: one frozen workload of twelve
judgement-shaped items, answered by two arms, accounted on the providers' own `usage` fields. It exists to answer the
operator's question — *does the decision layer actually reduce what we spend on traditional LLMs?* — with a number
instead of a claim.

**Headline, stated plainly.**

| Arm comparison | BEFORE (chat LLM) | AFTER (decision model) | Reduction | Criterion (§11.4.283) |
| --- | --- | --- | --- | --- |
| **strict** — both arms get the item and nothing else | 1121 tok (93.4/decision) | 4426 tok (368.8/decision) | **−294.8 %** | **NOT MET** |
| **policy-context** — chat arm also carries the gate-policy a real agent turn carries | 5189 tok (432.4/decision) | 4428 tok (369.0/decision) | **+14.7 %** | MET |

So: **as measured today the decision layer does not save tokens on a per-decision basis — it costs about 3.9× more.**
It only comes out ahead when what it *replaces* is a chat call carrying roughly 370+ tokens of context, which is what a
real agent turn carries. The decision model's per-decision cost is nearly **fixed** (338–393 tokens across states of
15 to 40 words; the wire envelope, not the state, dominates), which is why the crossover sits at ~369 tokens of
replaced work per decision. Exact per-run figures: `strict/summary.json`, `policy-context/summary.json`.

**Agreement.** 11/12 in both runs. The layer is not merely cheaper or dearer, it is *differently* right: in
`policy-context` it answered `allow` to a `pm clear` on a test device where the policy-carrying chat arm said `ask`; in
`strict` it answered `cheap` for a multi-region failover design that needs the heavy tier.

**Determinism — a real defect, not a harness quirk.** `determinism-3x/` runs the workload three times: `routing-04`
answered `expensive, expensive, cheap`. Two of three independent 3-repeat invocations reproduced it. The answers are
the asserted axis (§11.4.50), so the run is `UNMEASURED` and the diverging item is named in
`determinism-3x/summary.json` (`determinism.diverged_items`). **If the layer were enforcing routing today, that item
would sometimes send a heavy design task to a cheap tier** — a quality regression the operator explicitly asked to rule
out. This is the single most actionable finding in this pack.

**Reproduce (cost bound: strict = 24 calls, policy-context = 24, determinism-3x = 72; ~9k decision tokens total).**
```bash
# 1. plan only — resolves both arms, prints the call bound, no network
bash scripts/jev/jev-token-proof.sh --dry-run

# 2. the strict measurement
bash scripts/jev/jev-token-proof.sh --out /tmp/proof-strict

# 3. the realistic-turn sensitivity arm
bash scripts/jev/jev-token-proof.sh --out /tmp/proof-ctx \
  --chat-context scripts/jev/workloads/jev-token-proof-gate-policy-v1.txt

# 4. determinism (expect the routing-04 divergence to appear in roughly 2 of 3 invocations)
bash scripts/jev/jev-token-proof.sh --out /tmp/proof-det --repeats 3 --budget-calls 120

# 5. judge a stored pair with the real gate
JEV_BEFORE=/tmp/proof-strict/before.jsonl JEV_AFTER=/tmp/proof-strict/after.jsonl \
JEV_DECISIONS=/tmp/proof-strict/decisions.jsonl bash scripts/gates/cm_jev_token_reduction.sh
```

**What each directory holds.** `before.jsonl` / `after.jsonl` (one row per item: answer, model, endpoint, HTTP status,
the provider's raw `usage` object and the normalised `input_tokens` / `output_tokens`), `before.config` /
`after.config` (identical except `JEV_GATE` / `JEV_MODE`), `decisions.jsonl` (what the gate's clause 4 reads),
`summary.json` (the whole comparison, the per-class totals, the determinism verdict and the honesty block), and one
`run<N>/` per repeat so a reviewer can re-derive everything.

**What this does NOT prove.** It measures the **marginal cost of one decision**, not the amortised saving inside a large
agent session, where the alternative to a decision is a full LLM turn at the project's measured context size — that is
the §11.4.141 aggregate harness's job and is not claimed here. It does not validate the calibration thresholds
(§11.4.285), and twelve items are a measurement, not a benchmark.

**Tests** (all green, 126 assertions): `tests/jev/test_token_proof_unit.sh` (arithmetic, 28),
`test_token_proof_stub.sh` (integration + the real gate's contract, 29), `test_token_proof_chaos.sh` (endpoint down /
500 / timeout → UNMEASURED, 18), `test_token_proof_security.sh` (no credential in any artifact or stream, unpinned
targets refused, 13), `test_token_proof_determinism.sh` (§11.4.50, 12), `test_token_proof_e2e_live.sh` (real
endpoints, 10), `test_token_proof_mutation.sh` (five paired §1.1 mutations, all caught, 16).

**Honest verdict on the operator's expectation.** The *mechanism* works: a real decision model answers real judgement
items, machine-accounted, at ~369 tokens per decision, with 92 % agreement with a chat LLM. The *expectation* — a
significant reduction in tokens spent on traditional LLMs — is **not met on this evidence**, and the layer is not yet
safe to enforce on routing (the `routing-04` nondeterminism). Making it pay requires either a leaner wire envelope
(the ~300-token fixed overhead per call is the whole story) or using it where it replaces an agent turn rather than a
one-line classification — and fixing the nondeterminism before enforcement.
