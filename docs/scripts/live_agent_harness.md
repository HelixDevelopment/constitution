# live_agent_harness.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T20:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Outputs](#outputs)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Guarded, call-bearing LIVE harness that sends ONE minimal real prompt per agent (Pi, OpenCode, Kimi Code, and
Claude Code only when explicitly enabled) through that agent's own headless CLI and judges the answer with a
mechanical closed-form oracle (`17 + 25` must be answered `42`). Every call is gated by a spend ledger (USD 20.00
hard maximum), the operator window (2026-12-08 20:50 to 2026-12-09 00:50 CET), the cheap-tier classifier
`scripts/lib/model_cost_policy.sh` (§11.4.301), and a help-flag preflight. The guard library is
`scripts/testing/live_guard.py`; the same guards now protect `scripts/testing/live_model_matrix.py`.

## Prerequisites

- Python 3.11+ (uses `tomllib`), bash (for the cost-policy classifier), Linux `/proc` (endpoint sampler).
- The agent binaries: `pi`, `opencode`, `~/.kimi-code/bin/kimi` (or `LH_<AGENT>_BIN`).
- A ledger path and an evidence directory OUTSIDE the repository (refused otherwise).
- Operator approval for the window. The Claude leg additionally needs `LH_CLAUDE_ALIAS` (exactly one of
  `claude1..claude5`) and `LH_CLAUDE_ALIAS_SCOPE` (the operator-approved list containing it); without both it
  is `BLOCKED_BY_DESIGN` and nothing is executed.

## Usage examples

```bash
# plan only: executes no binary, makes no call, prints projected cost per agent
python3 scripts/testing/live_agent_harness.py --agents pi,opencode,kimi,claude \
  --ledger "$EV/spend.jsonl" --evidence-dir "$EV/agents" --dry-run

# the real run (operator, inside the window)
python3 scripts/testing/live_agent_harness.py --agents pi,opencode,kimi \
  --ledger "$EV/spend.jsonl" --evidence-dir "$EV/agents"
```

## Outputs

`<evidence-dir>/run_<UTC>_<pid>/`: one `<agent>_call_<i>.json` per call (argv, binary realpath and sha256,
start/end UTC, rc, TCP endpoints the process tree held and the local listener behind a loopback endpoint, the
model ids, response ids and usage the agent REPORTED, answer, comparator verdict, cost basis), the redacted
stdout/stderr of each call, `summary.json` and `SHA256SUMS`. The ledger receives one `reserve` line before and one
`settle` line after every call. Credential values are never stored or printed.

## Exit codes

`0` all agents PASS, `1` any FAIL, `2` BLIND, `3` refused by a guard, `4` only BLOCKED / PROVISIONAL / SKIP.
Precedence `1 > 2 > 3 > 4 > 0`. A dry-run exits `0` unless a startup guard refuses.

## Edge cases

- Kimi is fixed at one call; one call cannot meet the §11.4.50 N=3 bar, so a correct Kimi answer is
  `PROVISIONAL`, never `PASS`.
- A correct answer without a reported model id, a provider response id, or an observed TCP endpoint is
  `PROVISIONAL` (§11.4.289(D)(iv)). OpenCode's stream has no known provider id key, so OpenCode tops out at
  `PROVISIONAL` until one is confirmed and added to `live_harness_agents.json`.
- A responder that reports a non-cheap model ends the agent with `FAIL_COST_TIER`; quota and auth refusals end it
  with `BLOCKED_QUOTA` / `BLOCKED_AUTH`; nothing is retried.
- Repeats are reduced when three projected calls do not fit the remaining budget (the agent is then
  `PROVISIONAL`); no call is started whose projection would pass the cap.
- `LH_FAKE_NOW_UTC` is honoured only with `--hermetic-test`; in live mode it is a refusal.

## Internal behaviour

Prices come from `scripts/testing/live_harness_prices.json` (every row UNCONFIRMED); a model without a row is
costed at a conservative default (5.00 / 25.00 USD per million tokens), and every estimate is multiplied by 1.25.
A crashed call keeps its projected cost in the ledger. Argv forms live in `scripts/testing/live_harness_agents.json`
and are UNCONFIRMED until the help preflight confirms each flag.

## Related scripts

- `scripts/testing/live_guard.py` — ledger, window, tier, oracle, redaction, endpoint sampler.
- `scripts/testing/live_model_matrix.py` — HTTP-level availability matrix, now guarded by the same library.
- Tests (hermetic, fake CLIs only; §11.4.289(C)(2)): `tests/testing/test_live_guard.py`,
  `tests/testing/test_live_agent_harness.py`, `tests/testing/test_live_model_matrix_guarded.py`.

## Last verified

2026-12-08: hermetic suites only (fake CLIs, no real call). No live run has been made with this harness.
