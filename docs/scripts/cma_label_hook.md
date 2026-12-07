# cma_label_hook — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:56:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/label-sync/toolkit/cma_label_hook.sh` (123 lines).
Tests: `scripts/hooks/test_label_sync_hooks.sh`.

## Overview

A **sourceable** integration of the label-sync alias-switch signal into the claude-multi-account
toolkit (`~/.local/share/claude-multi-account/aliases.sh`).

It **wraps** the toolkit's two launchers rather than editing them:

| Wrapper | Alias identity |
| --- | --- |
| `cma_run` | native aliases `claude1..N`; the alias is the **basename of `$CLAUDE_CONFIG_DIR`** (`.claude-<alias>`) |
| `cma_run_provider` | provider aliases (`deepseek`, `xiaomi`, …) |

Wrapping is the whole design: the toolkit keeps ownership of launching, and this hook only observes
which alias was launched and publishes the switch.

## Prerequisites

- `bash`.
- The claude-multi-account toolkit installed and sourced.
- Source this file **after** the toolkit defines `cma_run` / `cma_run_provider`.

## Usage

```sh
. /path/to/scripts/label-sync/toolkit/cma_label_hook.sh
```

Every subsequent `cma_run` / `cma_run_provider` call publishes an alias switch through
[`label-sync-alias-switch`](label-sync-alias-switch.md).

## Exit codes / failure contract

Nothing to exit: sourcing installs the wrappers. A publish failure inside a wrapper is surfaced as a
warning to stderr and **never** fails the launch — the operator's alias launch is not a place where a
bookkeeping problem may refuse work.

## Edge cases

- **The alias is derived from `$CLAUDE_CONFIG_DIR`, not assumed.** A launch that sets the config dir
  to an unexpected path yields an alias equal to that basename — visible as an odd name in the label,
  which is better than a plausible-but-wrong `claude1`.
- **A provider alias is published with the provider name**, not a native `claudeN`. Conflating the
  two makes every provider session look like a native one in the statusline, which is precisely the
  information an operator uses to notice a misroute.
- Sourcing twice must not double-wrap. A wrapper installed twice publishes two switches per launch —
  harmless for the state, but it doubles the launch latency of the hook that is supposed to be free.
- The hook publishes on **launch/resume**, so a resume with the same alias still refreshes the
  session's start point.

## Internal behaviour

On source: read the toolkit's `cma_run` / `cma_run_provider` definitions → install thin wrappers that
publish the alias and then `exec`/delegate to the original with the original argv → return.

## Related scripts

- [`label-sync-alias-switch`](label-sync-alias-switch.md) — the signal this publishes.
- [`label-sync-agent-register`](label-sync-agent-register.md) — the dispatch-side registration.
- [`install_label_sync`](install_label_sync.md) — the installer that wires the hooks.
- `docs/label-sync/` — the contract this integration implements.

## Last verified date

2026-12-05 — header purpose, the two wrapped launchers and the alias derivation read at this
revision. Not executed.
