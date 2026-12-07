# pipeline.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The policy that governs every direction](#the-policy-that-governs-every-direction)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`pipeline.py` is the **issues-sync facade**: one entry point for the whole bidirectional pipeline, bound to
the Docs Chain context `issues-sync` (anchor §11.4.300; operator decision 2026-11-25).

It exists so a caller does not have to compose `cli` + `engine` + `inbound` correctly by hand. The
facade owns the composition; the parts stay individually testable.

| Subcommand | Purpose |
| --- | --- |
| `plan` | Outbound dry run. |
| `apply` | Outbound write. |
| `pull` | Inbound **proposals** (never direct writes). |
| `reconcile` | Compare DB against tracker. |
| `verify` | Three-valued check. |
| `run` | The whole chain. |
| `init-context` | Initialise the Docs Chain context. |
| `stage` | Internal: a Docs Chain exec transform. |

### The policy that governs every direction

- **The workable-items DB wins.** It is the source of truth (§11.4.93).
- **Inbound is reviewable PROPOSAL files**, never an applied change.
- **A conflicting tracker edit is reported**, and is never applied or overwritten — until its text has been
  preserved as a proposal.
- **Dry run is the default everywhere.**

That last-but-one rule is the one that prevents data loss in both directions: you cannot lose DB truth to a
tracker edit, and you cannot lose a human's tracker edit by overwriting it, because the edit is captured as
a proposal first.

## Prerequisites

- `python3` and PyYAML.
- A `.workable-items-sync.yaml` (default OFF; a missing config means the mechanism is disabled).
- The workable-items DB.
- Tokens read **by variable name** elsewhere and **never printed here**.

## Usage examples

```bash
# outbound dry run (default)
python3 -m issue_sync.pipeline plan --target github/vasic-digital/constitution

# outbound write
python3 -m issue_sync.pipeline apply --apply --target github/vasic-digital/constitution

# collect inbound proposals for review
python3 -m issue_sync.pipeline pull

# compare the DB against the tracker
python3 -m issue_sync.pipeline reconcile

# the whole chain
python3 -m issue_sync.pipeline run
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | OK. |
| `1` | Drift, conflict, or refused. |
| `2` | **Cannot determine** — never a pass. |

The same three-valued convention as `cli.py`: a `2` is a refusal to guess, not a soft success.

## Edge cases

- **A tracker edit that conflicts with the DB.** Reported (`1`), **not** applied and **not** overwritten;
  its text is preserved as a proposal under `docs/issues_sync/inbound/`.
- **No config.** Disabled — nothing happens, and that is the default state.
- **`apply` without `--apply`.** Stays a dry run.
- **Visibility undetermined for the owning repo.** Blocks (`2`); never assumed public.
- **An inbound text containing a backtick fence.** The proposal writer fences it with a longer run so the
  text cannot close the fence (see `inbound.py`).
- **`stage` invoked directly.** It is an internal Docs Chain exec transform; calling it outside the chain is
  a composition error, not a supported use.
- **A partially reachable tracker set.** Each leg reports its own outcome; one unreachable leg must not be
  reported as synced.

## Internal behaviour

1. Parses the subcommand and flags.
2. Initialises or reuses the Docs Chain context `issues-sync` (for `init-context` / `run`).
3. `plan` / `apply`: delegates to `engine`, honouring dry-run-by-default and DB-wins.
4. `pull` / `reconcile`: delegates to `inbound`, which is read-only toward trackers and the DB and emits
   proposal files.
5. `verify`: aggregates into `0` / `1` / `2`.
6. `run`: the whole chain in order, stopping at the first refusal.
7. Reports and exits three-valued.

## Related scripts

**Delegates to** `engine.py` (outbound), `inbound.py` (inbound + reconcile), `config.py`, `store.py`,
`registry.py`, `visibility.py`, `payload.py`, `redact.py`.

**Lower-level front door** with a narrower surface: `cli.py` (anchor-§11.4.300 plan/apply/verify/status).

See also `docs/scripts/cli.md`, `docs/scripts/engine.md`, `docs/scripts/inbound.md` and
`docs/scripts/payload.md`.

## Last verified

2026-12-04 — `python3 -c "import ast;ast.parse(open('scripts/issue_sync/pipeline.py').read())"` → exit `0`.
`python3 -m issue_sync.pipeline` with no subcommand exits `2` (argparse usage error).
