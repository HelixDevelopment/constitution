# token_accounting.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:48:16Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Where the usage data comes from, per agent](#where-the-usage-data-comes-from-per-agent)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Subcommands and flags](#subcommands-and-flags)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The §11.4.141 **token-efficiency measurement harness** — the anti-bluff measurement engine.

It reads the **authoritative** Anthropic `usage` object (`input_tokens`, `cache_read_input_tokens`,
`cache_creation_input_tokens`, `output_tokens`) from a session/transcript, **recomputes cost from the raw token fields**
with the published price table (**never** `tiktoken`, **never** the client-side `total_cost_usd` estimate), aggregates
per development cycle, and emits a **BEFORE/AFTER JSON plus a PASS/WARN/FAIL verdict**.

Run it when: you are proving a token-efficiency change (§11.4.141) with a before/after comparison, or you need an
authoritative per-transcript cost report.

**Pass criterion:**

```text
reduction = 1 - (AFTER_cost / BEFORE_cost)
PASS  if  AFTER_cost <= 0.40 * BEFORE_cost                 (>= 60% reduction — the target)
WARN  if  0.40*BEFORE < AFTER <= 0.55*BEFORE  AND  --cold-cache-reason given
FAIL  otherwise
```

The reported number is **always the measured reduction**, never the design estimate (§11.4.6 no-guessing).

## Where the usage data comes from, per agent

- **Claude Code** — `claude -p … --output-format json` emits a result object whose `usage` field carries the four
  fields (cache-creation split 5m/1h via `cache_creation.ephemeral_*`). Cost is recomputed from those raw fields; the
  `total_cost_usd` the same object also carries is **not trusted** (it is a client-side estimate, and the cost-tracking
  docs flag it as such).
- **Anthropic-SDK driver** — every Messages API response carries the same four-field `usage`; the driver writes one
  usage line per request to a JSONL transcript, which this harness reads.
- **Gemini CLI / Qwen** — their usage/cache-hit telemetry maps onto the same four-field shape, with the provider's own
  price table supplied via `--price-in` / `--price-out`. If the agent is not configured the harness **SKIPs** that
  source per §11.4.3 — never a fake PASS.

Accepted transcript shapes (auto-detected):

- **JSONL** — one object per line; each carries a `usage` object (Anthropic API style) **or** a top-level result with
  `.usage` (Claude Code `--output-format stream-json` style).
- **JSON** — a single Claude Code `--output-format json` result object with `.usage`, **or an array of such objects**.

## Prerequisites

- `bash` 4+, **`jq`** (authoritative token-field extraction and cost recompute). Absent → exit `2`.
- A transcript file. Read-only access.
- No env vars are read.
- Permissions: write access **only** if you pass `--out`. Otherwise nothing is written.
- Parses clean under both `bash -n` and `sh -n` (§11.4.67).

## Usage examples

```bash
# Aggregate one transcript into a cycle report (BEFORE side)
bash scripts/token_accounting.sh aggregate --transcript before.jsonl \
  --model claude-opus-4-8 --out before_report.json --label before

# The AFTER side, same model, same harness
bash scripts/token_accounting.sh aggregate --transcript after.jsonl \
  --model claude-opus-4-8 --out after_report.json --label after

# The before/after verdict
bash scripts/token_accounting.sh verdict --before before_report.json --after after_report.json \
  --out verdict.json

# With an acknowledged cold cache (the only way WARN is reachable)
bash scripts/token_accounting.sh verdict --before before_report.json --after after_report.json \
  --cold-cache-reason "the AFTER run started with an empty cache after a config change"

# The price table currently in force
bash scripts/token_accounting.sh prices

# A non-default model: override the prices (USD per 1,000,000 tokens)
bash scripts/token_accounting.sh aggregate --transcript t.jsonl --model some-model \
  --price-in 5 --price-out 25
```

Real output from this checkout on 2026-12-04:

```text
$ bash scripts/token_accounting.sh prices
Helix §11.4.141 price table (USD per 1,000,000 tokens; source: claude-api shared/models.md)
  model-substring   Pin   Pout
  *opus*            5     25
  *sonnet*          3     15
  *haiku*           1     5
Cache multipliers (applied to Pin in the cost formula, not this table):
  cache_read_input_tokens          0.1x
  cache_creation_input_tokens 5m   1.25x
  cache_creation_input_tokens 1h   2.0x
Cost formula:
  cost = Pin/1e6 * (input + 0.1*cache_read + 1.25*cache_5m + 2.0*cache_1h)
       + Pout/1e6 * output
```

`aggregate` writes a cycle report (§11.4.69 captured-evidence artifact) with `model`, `label`, `requests`,
`sum_input_tokens`, `sum_cache_read_input_tokens`, `sum_cache_creation_input_tokens_5m`,
`sum_cache_creation_input_tokens_1h`, `sum_output_tokens`, `cost_usd`, `cache_read_ratio`, `warm_cache`, plus a stderr
summary. `verdict` writes `{before_cost_usd, after_cost_usd, reduction, target_met, verdict, warm_cache_after,
cold_cache_reason}` and prints a one-line PASS/WARN/FAIL on stdout.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `aggregate` succeeded; or `verdict` returned **PASS** |
| `2` | Environment / usage error — `jq` missing, no usage objects found in the transcript, bad or missing arguments, unknown subcommand |

The script's own header states `aggregate: 0 ok, 2 env/usage error (no usage objects found / jq missing)`. For
`verdict`, the PASS/WARN/FAIL outcome is carried in the **JSON** (`verdict`, `target_met`) and the one-line stdout, not
in a distinct exit code per verdict — a caller gating on a threshold must read the field, not only the status.

## Subcommands and flags

| Subcommand | Flags |
| --- | --- |
| `aggregate` | `--transcript FILE`, `--model ID`, `--out FILE`, `--label before\|after`, `--price-in N`, `--price-out N` |
| `verdict` | `--before FILE`, `--after FILE`, `--out FILE`, `--cold-cache-reason "…"` |
| `prices` | *(none)* — prints the table above |

## Edge cases

- **No `usage` objects in the transcript** → exit `2`. Not a zero-cost report: an unmeasurable transcript is an
  environment error, and treating it as "0 tokens" would be the exact bluff §11.4.1 forbids.
- **`--cold-cache-reason` is the ONLY route to WARN.** Between 40% and 55% of the BEFORE cost without a stated reason
  is a **FAIL**. With a stated reason it is a WARN — an acknowledged contamination, not excused as a pass. The reason
  is recorded verbatim in `verdict.json`, so the acknowledgement is auditable.
- **A model not in the price table** — `_price_in_for_model` / `_price_out_for_model` print an empty string, and the
  caller **must** pass `--price-in` / `--price-out`. Silently defaulting the price would fabricate a cost.
- **Cache multipliers are applied to `Pin` in the formula, not baked into the table.** Cache reads cost `0.1x` input;
  5-minute cache creation `1.25x`; 1-hour cache creation `2.0x`. A naive `input * Pin + output * Pout` would overstate
  a cached run by roughly an order of magnitude.
- **Determinism.** The same transcript yields identical splits and the same verdict (§11.4.50) — the JSON field order and
  the arithmetic are fixed.
- **Transcripts from several agents in one run are not merged.** One transcript per `aggregate` call; combine the
  reports yourself if you need a fleet total.

## Internal behaviour

1. `_price_in_for_model` / `_price_out_for_model` — substring-match the model id against the built-in table
   (`*opus*`, `*sonnet*`, `*haiku*`), returning an empty string for an unknown model.
2. `_normalise_transcript` — flatten any accepted transcript shape into one normalised usage stream.
3. `_subcmd_aggregate` — sum the four token fields across requests, apply the cache multipliers and the price row,
   compute `cost_usd`, `cache_read_ratio` and `warm_cache`, then emit the cycle report to `--out` (or stdout) plus a
   stderr summary.
4. `_subcmd_verdict` — read the two cycle reports, compute `reduction = 1 - after/before`, classify PASS / WARN / FAIL
   with the 0.40 / 0.55 thresholds and the `--cold-cache-reason` condition, and emit `verdict.json` plus the one-line
   stdout verdict.
5. `_subcmd_prices` — print the table, the multipliers and the formula.
6. `main` — dispatch on the subcommand; anything else is `_die` → exit `2`.

## Related scripts

- `scripts/enable_prompt_caching_check.sh` — a thin wrapper over `aggregate` that adds the M1 warm/COLD verdict
  (`docs/scripts/enable_prompt_caching_check.md`).
- `scripts/subagent_tier.sh` — Measure **M2** of the same mandate (`docs/scripts/subagent_tier.md`).
- §11.4.141 (token-efficiency mandate), §11.4.6 (measured, not asserted), §11.4.69 (captured-evidence taxonomy —
  `feature_class: token_efficiency`), §11.4.50 (deterministic), §11.4.5 (captured-evidence quality), §1.1 (the ratio
  check as the paired-mutation seam), §11.4.18 (this doc block + companion), §11.4.67 (parse-clean).

## Last verified

2026-12-04 — `bash -n` clean, and the read-only `prices` subcommand plus an unknown-subcommand path executed for real:

```bash
$ bash -n scripts/token_accounting.sh && echo PARSE-OK
PARSE-OK

$ bash scripts/token_accounting.sh prices | head -6
Helix §11.4.141 price table (USD per 1,000,000 tokens; source: claude-api shared/models.md)
  model-substring   Pin   Pout
  *opus*            5     25
  *sonnet*          3     15
  *haiku*           1     5
… (exit 0)

$ bash scripts/token_accounting.sh bogus; echo "RC=$?"
token_accounting: unknown subcommand 'bogus' (use: aggregate | verdict | prices)
RC=2
```

`aggregate` / `verdict` were **not** executed because they need a real transcript with `usage` objects, which this
checkout does not carry (and `--out` would write files). A reader can reproduce them against their own session:

```bash
bash scripts/token_accounting.sh aggregate --transcript ~/.claude/transcripts/<session>.jsonl \
  --model claude-opus-4-8 --label before
# expect a cycle report on stdout plus a stderr summary; exit 2 if the transcript holds no usage objects
```
