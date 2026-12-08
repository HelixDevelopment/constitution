# live_agent_harness.py

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T22:00:00Z |
| Status | active (PROVISIONAL: round 2 after review NO-GO round 1; not yet re-reviewed) |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Outputs](#outputs)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Retiring the unguarded matrix](#retiring-the-unguarded-matrix)
- [Owed items](#owed-items)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Guarded, call-bearing LIVE harness that sends ONE minimal real prompt per agent (Pi, OpenCode, Kimi Code, and
Claude Code only when explicitly enabled) through that agent's own headless CLI and judges the answer with a
mechanical closed-form oracle (`17 + 25` must be answered `42`). Every call is gated by the window config
`scripts/testing/live_window.json` (window 2026-12-08 20:50 to 2026-12-09 00:50 CET, USD 20.00 total, per-agent
sub-caps and maximum call counts, approved model ids, allowed providers, provider endpoints, evidence base), the
cheap-tier classifier `scripts/lib/model_cost_policy.sh` (§11.4.301) run in a clean environment, and a help-flag
preflight. The guard library is `scripts/testing/live_guard.py`; the same library guards
`scripts/testing/live_model_matrix.py`, and both tools share ONE ledger.

## Prerequisites

- Python 3.11+ (uses `tomllib`), bash (for the cost-policy classifier), Linux `/proc` (endpoint sampler),
  `timedatectl` (live mode refuses an unsynchronised clock).
- Run from THIS vehicle checkout only; the main checkout still carries the unguarded matrix (see below).
- The agent binaries: `pi`, `opencode`, `~/.kimi-code/bin/kimi` (or `LH_<AGENT>_BIN`).
- The evidence base declared in `live_window.json` must be outside every repository (refused otherwise).
- In live mode none of `LIVE_WINDOW_CONFIG`, `LH_FAKE_NOW_UTC`, `HELIX_ALLOW_EXPENSIVE_MODELS=1` may be set.
- The Claude leg additionally needs `LH_CLAUDE_ALIAS` (exactly one of `claude1..claude5`) and
  `LH_CLAUDE_ALIAS_SCOPE` (the operator-approved list containing it); without both it is `BLOCKED_BY_DESIGN`
  and nothing is executed. D20 has not reached GO, so it stays closed for this window.

## Usage examples

```bash
cd /mnt/DATA7TB/claude-tmp/wt-live-harness
CLEAN="env -u HELIX_ALLOW_EXPENSIVE_MODELS -u LH_FAKE_NOW_UTC -u LH_CLAUDE_ALIAS -u LH_CLAUDE_ALIAS_SCOPE \
  -u LH_CALL_TIMEOUT -u BASH_ENV -u ANTHROPIC_API_KEY -u LIVE_WINDOW_CONFIG"

# plan only: starts no agent binary, makes no model call and no network access; it DOES run the local
# classifier (bash) and timedatectl, and prints the projected cost per agent
$CLEAN python3 scripts/testing/live_agent_harness.py --agents pi,opencode,kimi --dry-run

# the real run (operator, inside the window)
$CLEAN python3 scripts/testing/live_agent_harness.py --agents pi,opencode,kimi

# optional: lower (never raise) a sub-cap, fewer repeats
$CLEAN python3 scripts/testing/live_agent_harness.py --agents pi --agent-cap pi=1.00 --repeats 1
```

There is no `--ledger` or `--evidence-dir` option: the ledger is `<evidence_base>/spend.jsonl`, shared with the
matrix. Kimi's single call is ONE call across both tools: if the harness used it, the matrix's Kimi probe is
refused by the ledger, and the other way round.

## Outputs

`<evidence_base>/agents/run_<UTC>_<pid>/`: one `<agent>_call_<i>.json` per call (argv, binary realpath and
sha256, start/end UTC, rc, TCP endpoints the process tree held and the local listener behind a loopback endpoint,
the model ids, response ids and usage the agent REPORTED, answer, comparator verdict, identity match, cost basis),
the redacted stdout/stderr of each call, `summary.json` and `SHA256SUMS`. The ledger receives one `reserve` line
before and one `settle` line after every call. Credential values are never stored or printed.

## Exit codes

`0` all agents PASS, `1` any FAIL, `2` BLIND, `3` refused / stopped / cancelled, `4` only BLOCKED / PROVISIONAL /
SKIP. Precedence `1 > 2 > 3 > 4 > 0`. A dry-run exits `0` unless a startup guard refuses.

## Edge cases

- Kimi is fixed at one call; one call cannot meet the §11.4.50 N=3 bar, so a correct Kimi answer is
  `PROVISIONAL`, never `PASS`.
- A correct answer without a reported model id, a provider response id, or an observed TCP endpoint inside the
  provider's declared endpoint set is `PROVISIONAL` (§11.4.289(D)). A loopback endpoint counts only when its
  listener's executable hash is in `registered_proxies_sha256` (empty for this window).
- A responder that reports an unapproved or non-cheap model ends the agent with `FAIL_COST_TIER`; quota and auth
  refusals end it with `BLOCKED_QUOTA` / `BLOCKED_AUTH`; nothing is retried.
- Every call charges max(reported usage cost summed over all usage records, projection); usage that is absent or
  not a finite non-negative count charges the projection.
- SIGINT / SIGTERM / SIGHUP kill the in-flight call's process group and record `CANCELLED`; the reservation stays
  charged. A file `<ledger>.STOP` refuses every further call of both tools.
- Pi / OpenCode may only use an allowed provider (deepseek); any Anthropic / Claude route is refused there and
  `ANTHROPIC_API_KEY`, `ANTHROPIC_AUTH_TOKEN`, `ANTHROPIC_BASE_URL` are removed from every child environment.
- `--hermetic-test` (tests only) confines every binary to `tests/testing/fixtures` and is the only mode honouring
  `LH_FAKE_NOW_UTC` and `LIVE_WINDOW_CONFIG`.

## Internal behaviour

All numbers (prices, caps, timeouts, usage counts) pass one strict decimal validator: NaN, Infinity, zero (where a
positive value is needed), negatives and out-of-range values are refusals. Prices come from
`scripts/testing/live_harness_prices.json` (every row UNCONFIRMED); a model without a row is costed at a
conservative default, and every estimate is multiplied by 1.25. Argv forms live in
`scripts/testing/live_harness_agents.json` and are UNCONFIRMED until the help preflight confirms each flag.

## Retiring the unguarded matrix

The main checkout's `scripts/testing/live_model_matrix.py` is the unguarded matrix (committed in `bdc162a4`,
plus uncommitted edits there: the review cited blob 5b7952b3, re-measured 2026-12-08 as a2135923, so it is still
changing): no window, no ledger, no tier check, Claude probes in its default list, headers passed as `-H` in curl
argv. It is not touched by this vehicle. Proposal: when this vehicle lands, the guarded file here replaces it;
the main checkout's uncommitted edits are backed up (§9.2) and their owner decides keep or drop (§11.4.122).
Until then the matrix must be run only from this vehicle.

## Owed items

- Turn bound for OpenCode and Kimi: no confirmed turn-limit flag; an operator decision is owed.
- Every argv form, price row, provider name and endpoint host is UNCONFIRMED against the real CLIs and providers.
- Auxiliary model calls an agent makes on its own (title generation, summaries) are not counted by the ledger
  unless the agent reports them in its usage records.
- The policy library is trusted as shipped; the control needles detect a broken classifier, not a subtly edited one.
- The Claude leg waits for the D20 GO.

## Related scripts

- `scripts/testing/live_guard.py` — window config, ledger, window, tier, provider, confinement, identity, redaction.
- `scripts/testing/live_model_matrix.py` — HTTP-level availability matrix (default: the single Kimi call, no Claude).
- Tests (hermetic, fake CLIs and a fake curl only, PATH-jail canary; §11.4.289(C)(2)):
  `tests/testing/test_live_guard.py`, `tests/testing/test_live_agent_harness.py`,
  `tests/testing/test_live_model_matrix_guarded.py`; mutation runner `tests/testing/run_live_harness_mutants.py`.

## Last verified

2026-12-08: hermetic suites only (fake CLIs, fake curl, no network namespace), three identical GREEN runs; the
mutation runner kills every listed mutant. No live run has been made with this harness.
