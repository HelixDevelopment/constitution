# bootstrap.sh — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:10:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract (§11.4.279(G); 2 is never a pass)](#exit-codes-failure-contract-114279g-2-is-never-a-pass)
- [The fail-open regression this stage exists to prevent](#the-fail-open-regression-this-stage-exists-to-prevent)
- [Consent boundaries — nothing happens silently](#consent-boundaries-nothing-happens-silently)
- [Idempotency](#idempotency)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/jev/bootstrap.sh` (1040 lines).
Tests: `tests/jev/` (detection, fallback-chain ranking, gate-logic fixtures); gate
`CM-JEV-BOOTSTRAP-IDEMPOTENT`.

## Overview

The Jev decision-layer master bootstrap wizard (§11.4.281): seven stages —
`detect-tools → provision (llmctl + claude_toolkit) → detect-models → install-per-agent →
configure → calibrate-shadow → report`.

It is **interactive-but-automatable**: on a TTY prompts go to stderr and answers are read from
`/dev/tty`; with `--non-interactive` (or `JEV_BOOTSTRAP_NON_INTERACTIVE=1`) it uses defaults plus
`JEV_BOOTSTRAP_*` overrides and never prompts; with **no TTY and no `--non-interactive` it exits 2
immediately — never hangs** (lines 7-13).

## Prerequisites

- `bash`, `jq` (a hard prerequisite: absent ⇒ exit 2), `curl`.
- Optional tools it can provision into `$JEV_BOOTSTRAP_HOME`: `llmctl`, `claude_toolkit` — only with
  explicit consent (below).
- State at `$JEV_STATE_DIR` (`bootstrap.stamp`, `consent.json`), config at `$JEV_CONFIG_DIR`.

## Usage

```sh
bootstrap.sh [--non-interactive] [--defer] [--enforce] [--yes]
             [--allow-clone] [--install-tools] [--agent <csv>|all] [--default-on]
             [--llmctl-ref <ref>] [--toolkit-ref <ref>] [--report-json PATH]
```

## Exit codes / failure contract (§11.4.279(G); 2 is never a pass)

| Code | Meaning |
| --- | --- |
| `0` | done — degraded states are reported on stderr and in the evidence |
| `1` | a stage failed — **reserved, NOT emitted**: a failed stage is recorded as PENDING and the run exits 0 |
| `2` | cannot determine / cannot proceed — no TTY without `--non-interactive`, usage error, or a hard prerequisite (e.g. `jq`) absent |
| `3` | diverged managed clone — it has local changes; nothing is overwritten |
| `4` | clone fallback refused — **reserved, NOT emitted** |
| `5` | completed with honest skips — endpoint(s) DETECTED but the layer is not serving ("detected, not wired"), or every detected endpoint answered non-2xx (`no_credit` / `rate_limited` / 401 / 403 / other / timeout) |

`5` is the code that exists precisely to stop a false green: before 2026-11-12 such a run exited 0
and printed `detect-models: ok`. No key and nothing detected still exits 0. Codes 1 and 4 are
documented although not emitted so a caller that maps them (the post-update hook does) is not
surprised by a later version.

The script runs under `set -euo pipefail`, so an **unguarded** command failure ends it with that
command's own status — commonly 1 but possibly any code. That is a defect path, not a design, and it
is stated as such in the header.

## The fail-open regression this stage exists to prevent

Stage 3 carries the measured forensic record (lines 653-667): without `CMA_JEV_LIVE` the toolkit
records every endpoint **UNPROBED** and orders the cache by a **hand-assigned `priority` literal**
(openrouter 30 < typesafe 40), and `cma_jev_env` exports the *head* of that cache to every launched
agent whatever its actual answer. Measured on this host: **18 859 of 18 866** logged decisions
carried `endpoint: jev-openrouter` with `fallback: endpoint_error` — the no-credit endpoint — while
the workspace endpoint (typesafe, 2xx) was never tried; the single served `jev-typesafe` row proved
the key and endpoint worked.

"An unprobed refresh does not merely fail to improve routing, it UNDOES a working live ranking on
every run." With `CMA_JEV_LIVE=1` the toolkit sends one minimal authenticated request per hosted pin
and drops endpoints that answer non-2xx, making the order a **measured fact** instead of a guess
(§11.4.6, §11.4.279).

## Consent boundaries — nothing happens silently

The **default** run (including the post-update hook's `--non-interactive` run) installs, clones and
downloads nothing and writes nothing outside the state/config/evidence dirs. It is **not**
network-free: `JEV_HOSTED_PROBE` defaults to `1`, so when a real key is present one minimal
authenticated HTTPS POST per hosted pin is sent — key on curl's **stdin**, never argv, only the HTTP
status class recorded. No key ⇒ no request; `JEV_HOSTED_PROBE=0` disables it.

| Action | Consent required |
| --- | --- |
| clone/fetch/checkout of llmctl + claude_toolkit | `--allow-clone` / `--yes` / `JEV_BOOTSTRAP_ALLOW_CLONE=1` / `JEV_BOOTSTRAP_CONSENT=1` / interactive `y` |
| tool installers (`make install`, `install.sh`, shell-rc edits) | `--install-tools` / `JEV_BOOTSTRAP_INSTALL_TOOLS=1` / interactive `y` |
| editing agent homes (`jev-setup.sh`) | `--yes` / `JEV_BOOTSTRAP_CONSENT=1` / interactive `y`, **or** default-on |
| model download | `JEV_BOOTSTRAP_DOWNLOAD_PROFILE=<profile>` / interactive `y` |

**Default-on** (operator standing order 2026-11-12) engages only when a **non-placeholder** decision
key is present (names from the provider pins: `TYPESAFE_API_KEY`, `OPENROUTER_API_KEY`,
`LLMCTL_API_KEY`; values never printed) and **not** when `$JEV_CONFIG_DIR/wiring.disabled` exists or
`JEV_WIRING=off`. Engaged, it applies wiring consent and allows cloning claude_toolkit only, is
logged loudly, recorded in `consent.json`, and is reversible with `claude_toolkit jev-setup
--uninstall`.

## Idempotency

Every stage computes an input digest stored in `bootstrap.stamp`; a second run with unchanged inputs
prints `no-change` per stage and rewrites nothing. The stamp is byte-stable: it keeps its first
`created_at` and is replaced only when a digest changes. Stage 3's digest includes the **current
answer** of every previously probed endpoint (one memoized probe per endpoint per run), so credit
gained (402→200) or lost (200→402) re-runs the stage; an unchanged answer stays a no-change.

## Edge cases

- A managed clone with local changes is exit `3`: the script refuses to overwrite, it does not
  `git checkout -- .`.
- A tool that is not present and not consented to be cloned is recorded `source=unavailable` with a
  reason; the pending stamp says "provision requires consent" and rc stays `0`. That is an honest
  skip, distinct from exit `5`.
- `reachable=true` in the detection record means the endpoint **answered 2xx**. A 402 is recorded
  `reachable=false, auth_status_class=no_credit, usable=false`.

## Related scripts

- [`jev-status`](jev-status.md) — reads the state this wizard writes.
- [`jev-probe`](jev-probe.md) — the replayable reachability probe used as `JEV_PROBE_CMD`.
- [`lib_decide`](lib_decide.md) — the ONE definition of usable decision infrastructure, shared with
  the gate so the two cannot disagree about an empty record.
- [`lib_keys`](lib_keys.md) — hosted-key discovery, classified inside a subshell.
- `scripts/gates/cm_jev_detection.sh` — the detection gate.
- `docs/jev/bootstrap-reference.md` — the operator reference; `docs/qa/jev_live_2026-12-04/README.md`
  — the live measurement behind stage 3.

## Last verified date

2026-12-05 — header, exit-code table, consent boundaries and the stage-3 forensic record read at
this revision. Not executed.
