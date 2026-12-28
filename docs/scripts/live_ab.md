# scripts/context/live_ab.py — WP8 live A/B harness (plan, run, report)

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-26 |
| Last modified | 2026-12-28T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The harness of the live comparison of the context-efficiency plan (WP8): `plan` computes exactly 246 runs (216 probe runs, 12 sensitivity runs, 18 sessions) under a hard cap of 260 that is enforced in code; `run` is a dry-run unless `--live` is given and, when live, runs only on a capped subscription alias at the cheapest eligible tier; `report` turns the machine-written run records into a comparison that states the measured saving, an approximate interval, the failures by probe, and labels carriers that cannot be run live as static proof. It contains no live run, and no test passes `--live`.

## Prerequisites
`python3` (stdlib only). For a live run only (never done by the tests): the `claude` CLI on `PATH`, the subscription token in the variable named by `subscription_token_var` of `config/context/live_run_limits.json`, two prepared checkouts (`--arm-root full=DIR --arm-root thin=DIR`), and a confirmed context window recorded for at least one tier.

## Usage examples
```bash
python3 scripts/context/live_ab.py plan --out OUT                      # writes OUT/plan.json, starts nothing
python3 scripts/context/live_ab.py run  --out OUT                      # dry-run (default): writes OUT/dry_run.json
python3 scripts/context/live_ab.py report --results OUT --out OUT/report.json --static gemini=BEFORE.md:AFTER.md
```
The live form (operator only, after the preconditions of `docs/guides/context_live_ab.md`) adds `--live`, `--arm-root full=DIR --arm-root thin=DIR` and optionally `--sensitivity-root` and `--sandbox-root`.

## Process cleanup and signals
Every run gets a random marker variable (`LIVE_AB_RUN_ID`) and a private fake HOME. A run's processes (the group, plus every descendant still carrying the marker or the HOME, plus the tree snapshot taken before a kill) end on a timeout, a normal end, any exception, SIGINT, SIGTERM, SIGQUIT, SIGHUP (exit 128+signal: 130, 143, 131, 129; an ignored SIGHUP stays ignored)  and at interpreter exit; the direct child also dies with the harness (parent-death signal). Not guaranteed: a descendant that left the group and cleared its environment, and setsid descendants when the harness is killed with SIGKILL. `per_run_timeout_s` must be a positive finite number of at most 3600.

## Output and exit codes
Exit `0` ok; `2` refused by a guard (cap or start ledger, alias class, pay-as-you-go variable or key shape, unconfirmed tier window, fable or haiku, undeclared CLI identity or effort, frozen-hash drift) and also every command-line usage error (argparse exits 2; abbreviated flags are rejected; the script header also lists `1` as a verdict error, but no handled path returns it; an uncaught exception, for example `report --results` on a missing directory or a malformed `--static` value, ends with a traceback and exit `1`); `3` incomplete (per-invocation bound, wall bound or rate limit; partial results kept); `5` the claude binary is unusable (cannot be read, or `claude --version` fails or exceeds 30 s; no traceback, nothing started); `4` SKIP (credential variable unset, `claude` absent, arm roots absent), never a pass. Records: `plan.json`, `dry_run.json`, `ledger.jsonl`, `runs/*.json`, `transcripts/*.jsonl`, `summary.json`, `report.json`, `report.md`.

## Edge cases
A run record made by a fixture runner is labelled `gate-logic-fixture` and is never counted. A run with no provider usage rows is `invalid`, never zero and never filled from the bytes/4 proxy. `failed` and `invalid` runs are terminal and are not retried automatically. The global start ledger (not under `--out`) caps STARTED processes across invocations and output directories; rows are written before each start. A rate-limited run is non-terminal and stops the campaign at the first one (exit 3). Output is redacted of the token before it is stored, whatever precedes it (any `sk-ant-`, `sk-or-`, `sk-proj-` shape, runs of 8 or more characters of the token, the exact value; re-encoded or split values are not covered). The binary is hashed before any run, `--version` runs with a scrubbed environment, identity is re-checked before every start and the resolved path is executed; a mismatch gives a `refused` record (exit 2). A timeout kills the whole process group. `max_consecutive_failed` stops the campaign after that many failed runs in a row. The ledger refuses any rows without a head file. The state dir is the passwd-entry home plus `.local/state/helix-live-ab`; another location needs `LIVE_AB_ALLOW_STATE_DIR=1` and resets the cap. Probes that run against a sandbox are skipped (`dependency_absent`) without `--sandbox-root`; the 12 sensitivity runs are skipped without `--sensitivity-root`. Only 5 of the 36 probes have a mechanical judge; the rest are reported UNJUDGED.

## Related scripts
`scripts/context/session_usage.py` (usage parsing and corpus freeze), `config/context/live_run_limits.json`, `config/context/live_ab_tasks.json`, `config/context/probe_judges.json`, `docs/guides/context_live_ab.md`, [cm_live_ab_harness](cm_live_ab_harness.md), [test_live_ab](test_live_ab.md).

## Last verified
2026-12-26: written with the WP8 harness change (Roadmap-Item CON-PENDING-CTXOPT-WP8). No live run was made; see the guide for the honest limits.
