# issues_sync_pipeline.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:48:16Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Flags](#flags)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

**The facade** of the bidirectional workable-items ↔ Issues pipeline (§11.4.300, operator decision 2026-11-25), bound
to the Docs Chain context `issues-sync` (`templates/docs_chain/issues-sync.yaml`).

Run this — not `issue_sync.sh` — when you want the **whole chain**: the Docs Chain doctor, the verify, the inbound
pull, and a single command that does the lot. It wraps `issue_sync.sh` for the outbound legs and adds the inbound and
orchestration legs that `issue_sync.sh` does not own.

**Default OFF.** With no config, or `enabled: false`, it prints `disabled (default OFF): nothing to do` and exits `0`.
That is the shipped state and it is not an error.

**Difference from `issue_sync.sh`** — the confusion to resolve up front:

| | `issue_sync.sh` | `issues_sync_pipeline.sh` |
| --- | --- | --- |
| Role | the engine's own CLI | the **facade** that composes it with Docs Chain |
| `plan` / `apply` / `verify` | native | wraps `issue_sync.sh` |
| `pull` (inbound proposals) | native subcommand | wraps it, plus `--write` proposal files |
| `reconcile` | native subcommand | wraps it and treats a tracker edit as a **CONFLICT** (DB wins) |
| `run` (whole chain) | — | **only here**: doctor + verify, read-only; with `--write`: docs_chain sync + pull + verify |
| `init-context` | — | **only here**: install the Docs Chain context template |
| `apply` guard | mode check | additionally **refuses while a tracker edit is not yet preserved as a proposal** |

## Prerequisites

- `bash`, `python3`, **PyYAML**.
- `docs_chain` for `run`.
- A config file: `--config F`, default `.workable-items-sync.yaml` (a shipped template lives at
  `templates/workable-items-sync.yaml.template`; copy and set `enabled: true`).
- A workable-items database: `--db F`, default `docs/workable_items.db`.
- `--owner-repo HOST/OWNER/REPO` — the repository owning the items in this DB (required for anything that would write).
- Tokens, read **by variable NAME** from the caller's environment, or from a `0600 ~/api_keys.sh` that is **parsed,
  never sourced**. They are never printed.
- No permissions beyond the project tree and, for `apply`/`pull --write`/`init-context --write`, write access to the
  configured paths.

## Usage examples

```bash
# What is the state? (read-only; the shipped default prints "disabled")
bash scripts/issues_sync_pipeline.sh verify --config .workable-items-sync.yaml \
  --owner-repo github/HelixDevelopment/HelixConstitution

# What WOULD be sent to each tracker (no write)
bash scripts/issues_sync_pipeline.sh plan --owner-repo github/Org/Repo

# Actually write — requires BOTH --apply and config mode: apply (+ apply_decision)
bash scripts/issues_sync_pipeline.sh apply --apply --owner-repo github/Org/Repo \
  --target github/Org/Repo --target gitlab/Org/Repo

# Inbound: what changed on the trackers? (dry run; add --write to create the proposal files)
bash scripts/issues_sync_pipeline.sh pull --owner-repo github/Org/Repo
bash scripts/issues_sync_pipeline.sh pull --owner-repo github/Org/Repo --write

# DB vs tracker differences; a tracker edit of a synced issue is a CONFLICT
bash scripts/issues_sync_pipeline.sh reconcile --owner-repo github/Org/Repo

# The whole chain through Docs Chain: doctor + verify (read-only)
bash scripts/issues_sync_pipeline.sh run

# The whole chain, writing: docs_chain sync + pull --write + verify
bash scripts/issues_sync_pipeline.sh run --write

# Install the Docs Chain context template (never overwrites)
bash scripts/issues_sync_pipeline.sh init-context --root . --owner-repo github/Org/Repo --write

# Prove the pipeline's refusals really fire (paired mutations over a tracker double)
bash scripts/issues_sync_pipeline.sh --prove-failure
```

What you should see: on the shipped default, `disabled (default OFF): nothing to do`. With a live config,
`plan` lists the actions each leg would take; `apply` names what it wrote; `verify` exits `0`/`1`/`2`; `pull` lists the
proposals it would (or did) write.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | ok — or **disabled** (the default OFF state) |
| `1` | drift, conflict, or refusal |
| `2` | **cannot determine** — no token, unreachable host, unverified capability, comments unreadable. **Never a pass.** |

Precedence: `1` over `2` over `0`.

## Flags

Shared with `issue_sync.sh`: `--config F`, `--db F`, `--owner-repo H/O/R`, `--db-repo H/O/R`, `--target H/O/R`
(repeatable), `--out-dir D`, `--json`, `--write`, `--apply`. Plus `--prove-failure`.

Docs Chain calls it as an exec transform (`--docs-chain-exec stage <name> …`); that internal form writes **only** the
staged output file.

## Edge cases

- **No config / `enabled: false`** → `disabled (default OFF): nothing to do`, exit `0`. Nothing is read, nothing is
  written, no token is consulted.
- **`apply` without `--apply`** → a dry run, no writes. Both `--apply` *and* config mode `apply` (or `apply_decision`)
  are required before anything is written.
- **`apply` while a tracker edit is not yet preserved as a proposal** → **refuses**. Run `pull --write` first; this
  guard is what stops a local apply from silently overwriting somebody's tracker-side edit.
- **A tracker edit on a synced issue** is a **CONFLICT**, and the **database wins** — the edit is never applied
  inbound. `reconcile` reports it; a human decides.
- **`pull` is a dry run by default.** `--write` is what creates the proposal files under `--out-dir` (default
  `docs/issues_sync/inbound` next to the config).
- **`init-context` never overwrites** an existing context template.
- **No token / unreachable host / unverified capability** → exit `2`. It is **never** reported as "in sync".
- **`--prove-failure`** runs paired mutations over an in-memory tracker double. That proves the *tool logic*, not the
  host: it is not host evidence (§11.4.289).
- **The Docs Chain context is missing** → the `run` leg says so and points at
  `init-context --root <root> --owner-repo H/O/R --write` rather than guessing a context.

## Internal behaviour

1. `set -u`; prepend this script's directory to `PYTHONPATH`.
2. Intercept `--prove-failure` → run `issue_sync.prove_pipeline` and exit.
3. Otherwise `exec python3 -W ignore -m issue_sync.pipeline "$@"`.
4. Inside `pipeline.py`: `init-context` builds the Docs Chain context; `run` composes doctor → verify (read-only) or
   doctor → `docs_chain sync` → `pull --write` → verify (`--write`); the other subcommands delegate to
   `issue_sync.cli` (stripping `--apply`/`--write` where the delegated leg must stay read-only);
   `--docs-chain-exec stage <name>` writes only the staged file.

## Related scripts

- `scripts/issue_sync.sh` — the engine CLI this wraps (`plan|apply|verify|status|reconcile|pull`).
  `docs/scripts/issue_sync.md`.
- `scripts/verify_issues_sync.sh` — the read-only verifier with the same exit semantics.
  `docs/scripts/verify_issues_sync.md`.
- `scripts/issue_sync/` — the Python package (`cli`, `pipeline`, `engine`, `inbound`, `adapters/`, `redact`,
  `visibility`, `credentials`, `store`, `registry`).
- `templates/workable-items-sync.yaml.template` — the config template; `templates/docs_chain/issues-sync.yaml` — the
  Docs Chain context.
- §11.4.300 (the mandate), §11.4.10 (credentials), §11.4.296 (GitHub Issues as a source), §11.4.93/.95 (DB SSoT).

## Last verified

2026-12-04 — `bash -n` clean, and the shipped-default path executed for real (it writes nothing):

```bash
$ bash -n scripts/issues_sync_pipeline.sh && echo PARSE-OK
PARSE-OK

$ bash scripts/verify_issues_sync.sh; echo "RC=$?"
disabled (default OFF): nothing to do
RC=0
```

The subcommand set was cross-checked against the implementation rather than taken from the shim header:

```bash
$ grep -n 'SUBCOMMANDS' scripts/issue_sync/pipeline.py
18:SUBCOMMANDS = ("plan", "apply", "pull", "reconcile", "verify", "run", "init-context", "stage")
```

**Note a documentation defect found in the shim (not fixed here, it is out of this pass's file scope):**
`scripts/issue_sync.sh`'s usage line advertises `{plan|apply|verify|status}` only, while `scripts/issue_sync/cli.py`
actually accepts `plan, apply, verify, status, reconcile, pull`. The shim header understates its own subcommands.
