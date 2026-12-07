# test_issue_sync_hooks — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Cases](#cases)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/hooks/test_issue_sync_hooks.sh` (33 lines).
Tests under test: [`issue_sync_pre_commit`](issue_sync_pre_commit.md) and
[`issue_sync_post_merge`](issue_sync_post_merge.md).

## Overview

A hermetic test of both mirror hooks (§11.4.300(E)). It builds a throw-away git repository and a
SQLite workable-items DB inside `mktemp -d`, seeds one item, and exercises the configured / disabled
/ pending / acknowledged / dry-run paths. Nothing outside the temp directory is touched.

## Prerequisites

- `bash`, `python3` with `sqlite3`, `PyYAML`.
- `ISSUE_SYNC_HOME` pointed at the scripts dir (the suite exports it).

## Usage

```sh
bash scripts/hooks/test_issue_sync_hooks.sh
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | every case PASSed |
| `1` | at least one case FAILed (`fail=1` is sticky across cases) |

## Cases

| Case | Expected |
| --- | --- |
| no `.workable-items-sync.yaml` | allow (`0`) |
| `enabled: false` | allow (`0`) |
| enabled + pending DB change | **refuse** (`1`) |
| pending + `ISSUE_SYNC_ACK=1` | allow (`0`) |
| post-merge with `mode: dry-run` | no background job started |

The dry-run case is the one that protects the developer's machine: a post-merge hook that starts a
network write when the project asked for dry-run is the defect this asserts against.

## Edge cases

- The suite creates the DB with the real schema (`items(atm_id,type,status,title,severity,
  description,forensic_anchor,body_md,current_location)`) rather than a stub table. A stub schema
  would let a broken join pass.
- `ISSUE_SYNC_OWNER_REPO` is set so the pre-commit hook has a target to compare against; without it
  the "targets undeclared" early exit makes every case trivially pass.
- The temp directory is removed on `EXIT`, so a failed run leaves no fixture behind — and no
  credential-shaped file in `/tmp`.

## Internal behaviour

`mktemp -d` + `trap 'rm -rf "$W"' EXIT` → `git init` a repo → create the DB with the real schema →
export the engine path → run each case with the appropriate config file → compare the observed exit
status against the expected one via `ok <name> <expected> <actual>`.

## Related scripts

- [`issue_sync_pre_commit`](issue_sync_pre_commit.md) — the refusing hook.
- [`issue_sync_post_merge`](issue_sync_post_merge.md) — the backgrounding hook.
- `scripts/issue_sync.sh` — the engine both hooks call.

## Last verified date

2026-12-05 — the whole file (33 lines) read at this revision. Not executed.
