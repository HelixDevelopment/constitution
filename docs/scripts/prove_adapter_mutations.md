# prove_adapter_mutations — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [What a survivor means here specifically](#what-a-survivor-means-here-specifically)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/label-sync/prove_adapter_mutations.sh` (113 lines).
Tests under test: the CLI-agent adapters and `install_adapters.sh`; oracle =
`scripts/label-sync/adapters/tests/test_adapters.sh`.

## Overview

The §1.1 / §11.4.115 paired-mutation proof for the **adapters and the installer**. It copies
`scripts/label-sync` (plus the canonical labeler) to a **scratch tree**, applies one deliberate defect
at a time, and requires the hermetic adapter suite to FAIL for each.

## Prerequisites

- `bash`, `python3`, `jq`.
- `adapters/tests/test_adapters.sh` present.

## Usage

```sh
bash scripts/label-sync/prove_adapter_mutations.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every mutant killed |
| `1` | at least one mutant survived |

## What a survivor means here specifically

The adapters are thin, and their failure modes are the platform quirks they encode (an argument
instead of stdin, snake_case instead of camelCase, an env-var identity instead of a JSON field). A
survivor therefore usually means the hermetic suite tests the *happy path* of one agent and never
asserts the quirk that makes that adapter different from its siblings.

The correct response is a new assertion on the quirk — not a relaxed mutant.

## Edge cases

- The **canonical labeler** is copied alongside the adapters because the adapters call it; a scratch
  tree without it fails every run for the wrong reason (a false kill for every mutant).
- `install_adapters.sh` is in scope: a mutant that makes the installer write a config it cannot
  re-parse must be killed by a suite that runs the installer twice (idempotency) and re-parses.
- The scratch copy is mandatory. This stream includes an installer that writes into an operator's
  agent config; a mutant left in place could rewrite a real config on the next run.
- Each mutant is applied to its own copy, so a kill is attributable to exactly one defect.

## Internal behaviour

Build a scratch tree → for each mutant: apply the literal replacement, run the adapter suite, record
kill/survive, restore → print a summary naming survivors.

## Related scripts

- [`_edit_config`](_edit_config.md) — the config editor the installer uses.
- [`label-agent-run`](label-agent-run.md) — the generic adapter exercised here.
- [`test_real_agents`](test_real_agents.md) — the complementary real-binary evidence.
- [`prove_hook_mutations`](prove_hook_mutations.md), [`prove_mcp_mutations`](prove_mcp_mutations.md)
  — the sibling proofs.

## Last verified date

2026-12-05 — header, the scratch-copy rule and the exit inversion read at this revision. Not
executed.
