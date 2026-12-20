# issue_sync_post_merge — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:31:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [What it will not do](#what-it-will-not-do)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/hooks/issue_sync_post_merge.sh`.
Tests: `constitution/scripts/hooks/test_issue_sync_hooks.sh`.

## Overview

The git `post-merge` half of the workable-items Issues mirror (§11.4.300(E), §11.4.88 style). After
a merge it starts `issue_sync.sh apply --apply` **detached, in the background, under a lock**, and
returns at once — the git command must not wait for network writes.

## Prerequisites

- `bash`, `python3`, `PyYAML`, the `issue_sync` engine.
- Installed into `.git/hooks/post-merge`.
- Targets declared (see below). Without them the hook logs that targets are undeclared and exits 0.

## Usage

Installed. Environment it honours: `ISSUE_SYNC_TARGETS` (space-separated `HOST/OWNER/REPO` list),
`ISSUE_SYNC_OWNER_REPO`, `ISSUE_SYNC_DB_REPO`, `ISSUE_SYNC_PRIVATE_CORPUS`, and `ISSUE_SYNC_HOME`.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | always — this hook never fails a merge |

That is the whole contract, and it is deliberate: a post-merge hook that can refuse would let a
mirror problem block the developer's merge. Refusals live in the **pre-commit** hook
([`issue_sync_pre_commit`](issue_sync_pre_commit.md)) where blocking is the point.

**A background job's failure is therefore invisible at the hook.** The hook's own side-effect is the
log at `.git/issue-sync.log`; that log is the place to look when the mirror is stale after a merge.

## What it will not do

- It does nothing unless the project's config is **enabled AND `mode: apply` with an
  `apply_decision`**. The effective mode comes from the engine's own validator — "never a grep of
  the YAML" (header line 8) — because a grep-based mode read is the carrier-versus-condition defect
  that reports a declaration instead of the resolved setting.
- It **never runs in CI**: a detached background network write in a CI job is indistinguishable from
  a hang.
- Default OFF; a disabled or absent declaration exits 0.

## Edge cases

- No targets declared ⇒ logs `targets undeclared` and exits 0 rather than guessing a repository.
- The lock means two merges in quick succession do not race two applies; the second returns without
  a second job.

## Internal behaviour

Resolve root → require config + DB → resolve the engine → read the effective mode from the engine's
validator → if enabled/applied, spawn `apply --apply` detached under a lock, redirecting to
`.git/issue-sync.log` → exit 0.

The hook passes the work tree and the absolute git dir to the engine (`--repo-root`, `--git-dir`): the engine clears the
inherited `GIT_*` variables, and after `git --git-dir=X --work-tree=Y merge` the work tree has no `.git` entry to
rediscover the repository from (CON-653).

## Related scripts

- [`issue_sync_pre_commit`](issue_sync_pre_commit.md) — the refusing half.
- [`test_issue_sync_hooks`](test_issue_sync_hooks.md) — asserts the dry-run case starts no
  background job.
- `scripts/issue_sync.sh` — the engine.

## Last verified date

2026-12-05 — the whole file (21 lines) and its header contract read at this revision. Not executed.
