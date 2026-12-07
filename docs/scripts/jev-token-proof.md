# jev-token-proof.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview
The **measured** BEFORE/AFTER decision-layer token proof required by **§11.4.283**. It runs ONE frozen workload of
judgement-shaped items twice and accounts both arms on the **provider's own `usage` fields**:

- **BEFORE** — a traditional chat LLM answers each item (the arm that spends the tokens the decision layer is supposed
  to save);
- **AFTER** — the Jev decision model answers the *same* item, with the same allowed labels.

It prints a per-item table and writes machine-readable evidence in the exact shape gate `CM-JEV-TOKEN-REDUCTION` reads
(`before.jsonl` + `after.jsonl` + their `.config` pair + `decisions.jsonl`). It reports a **zero, negative or
unmeasured** result just as readily as a positive one — a harness that can only produce good news is worthless — and it
never computes a number it did not receive from a provider.

Anchor context: §11.4.283 states the pass criterion (`AFTER <= floor x BEFORE` **and** at least one decision per gated
tool-call class) and forbids substituting the ESTIMATES printed by `jev-stats.sh` for a measured harness.

## Prerequisites
- `bash` 4+, `jq`, `curl`, `awk`, `sha256sum`.
- A frozen workload (committed): `scripts/jev/workloads/jev-token-proof-v1.jsonl`. Each row carries a stable `id`, a
  `class` (`gate` / `routing` / `score`), a `shape` (`choice` / `noul`), the `state`, the `instructions`, the
  `criteria` map and an authored `expect` label.
- A keys file readable by NAME only: `JEV_API_KEYS_FILE` / `CMA_KEYS_FILE` / `$HOME/api_keys.sh` (precedence of
  `scripts/jev/lib_keys.sh`). The **variable names** involved are `TYPESAFE_API_KEY` / `OPENROUTER_API_KEY` for the
  decision arm and the chat provider's own variable for the BEFORE arm (default chain: `DEEPSEEK_API_KEY`, then
  `OPENROUTER_API_KEY`, then `GEMINI_API_KEY`). No value is ever printed, logged, stored or placed on a command line.
- Optionally a detection record (`JEV_DETECTION_FILE`, default `<evidence>/jev-detection.json`): its reachable keyed
  endpoint is preferred over the builtin TypeSafe pin.
- `python3` is **not** required by the harness (only by its tests, for the stub server).

## Usage examples
```bash
# plan only: resolve both arms, print the call bound, make no network call
bash scripts/jev/jev-token-proof.sh --dry-run

# the real measurement (12 items => 24 provider calls)
bash scripts/jev/jev-token-proof.sh --out docs/qa/jev_token_proof_$(date -u +%Y%m%d)/strict

# the realistic-agent-turn sensitivity arm: the chat arm must also carry a policy context
bash scripts/jev/jev-token-proof.sh --out /tmp/proof-ctx \
  --chat-context scripts/jev/workloads/jev-token-proof-gate-policy-v1.txt

# determinism (§11.4.50): three repeats, answers must be identical
bash scripts/jev/jev-token-proof.sh --out /tmp/proof-det --repeats 3 --budget-calls 120

# re-derive every number from a stored run, with no provider call (the unit-test path)
bash scripts/jev/jev-token-proof.sh --recompute docs/qa/jev_token_proof_20261204/strict

# judge a stored pair with the real gate
JEV_BEFORE=…/before.jsonl JEV_AFTER=…/after.jsonl JEV_DECISIONS=…/decisions.jsonl \
  bash scripts/gates/cm_jev_token_reduction.sh
```
Flags: `--workload`, `--out`, `--max-items`, `--repeats`, `--budget-calls`, `--timeout`, `--chat-context`,
`--recompute`, `--floor`, `--classes`, `--dry-run`, `-h`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | MEASURED — both arms produced provider-accounted rows and the summary was written. The reduction may be negative; the criterion is *reported*, the gate judges it. |
| `2` | UNMEASURED — no honest number exists (endpoint down, no key, nothing answered by both arms, a determinism violation). Never a pass, and no fabricated total. |
| `3` | Usage error, refused budget, or a credential-leak finding. |

## Edge cases
- **Endpoint down / 500 / timeout** → `UNMEASURED` (rc 2), a `summary.json` with `verdict: UNMEASURED` and its reason,
  and **no** comparison block. Verified by `tests/jev/test_token_proof_chaos.sh`.
- **Zero BEFORE total** → `UNMEASURED`, never a vacuous `0 <= 0` pass.
- **One arm answers, the other does not** → only the intersection is compared; every excluded item is listed in
  `excluded.jsonl` and counted in the report. Nothing is silently dropped.
- **Determinism** has two axes that are NOT the same: the per-item **answers** must be identical across repeats (a
  difference is a hard `DETERMINISM-VIOLATION` → `UNMEASURED`, and the moved items are named), while the provider's
  own **token counts** may vary by a token or two (sampling is not bit-exact). The spread is published and the pass
  criterion is evaluated on the **worst** repeat, never the friendliest.
- **The chat arm may agree with itself and still cost more** — a cheap *wrong* answer is not a win, so the per-item
  disagreement list and the both-correct count are always printed.
- **A plain-http target is refused** unless `JEV_PROOF_ALLOW_INSECURE_LOOPBACK=1` and the host is loopback by the
  anchored URL parse: that is the documented TEST SEAM used by the stub suites, never a production path.
- **`--recompute`** re-derives every number from stored artifacts, inherits the measured run's arm identities, and
  refuses (rc 3) a directory whose artifacts hold credential-shaped material.

## Internal behaviour
1. Validates the frozen workload (fields, unique ids, one item per declared gated class) and computes its sha256.
2. Resolves the AFTER endpoint (detection record → builtin pin) and the BEFORE candidate (declared chain), each with a
   key-presence check and a pin check binding one variable to one https origin.
3. Refuses to start when the call bound (`--max-items x 2 arms x --repeats`) exceeds `--budget-calls`.
4. One provider call per arm per item: the BEFORE arm answers first and its result is captured immediately, then the
   AFTER arm answers the same item.
5. Aggregates in ONE place (`calc`), writes the gate-shaped artifacts, then the summary, then re-reads its own output
   to refuse a directory that holds key material.

## Related scripts
- `scripts/gates/cm_jev_token_reduction.sh` — the §11.4.283(D) gate this harness feeds.
- `scripts/jev/lib_decide.sh` — evidence-dir and detection-record resolvers (shared, not re-derived here).
- `scripts/jev/lib_keys.sh` — key-by-name reader, provider-pin allowlist, anchored URL parser.
- `scripts/jev/jev-calibrate.sh` — the calibration pass that decides thresholds from `decisions.jsonl`.
- `scripts/jev/jev-status.sh` — reports the layer's state; its savings figures are ESTIMATES (§11.4.283(C)).
- Tests: `tests/jev/test_token_proof_{unit,stub,chaos,security,determinism,e2e_live,mutation}.sh`, shared helpers
  `tests/jev/lib_token_proof.sh` and stub `tests/jev/fixtures/token_proof_stub.py`.

## Last verified date
2026-12-04 — live run against `api.typesafe.ai/v1/systemone` (`jev-1.14.0`) and `api.deepseek.com`
(`deepseek-flash`); all seven suites green (126 assertions). See `docs/qa/jev_token_proof_20261204/README.md`.
