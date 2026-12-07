# github_actions_inventory_disable.md — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T21:39:40Z |
| Status | active |

## Table of contents

- [Status](#status)
- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Side effects](#side-effects)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/security/github_actions_inventory_disable.sh` (a CLI in `scripts/security/`).

## Status

PROVISIONAL (per the file's own banner). `apply` is tested only against a fake `gh`; it has not been run against
GitHub. `list` (read-only) was run on 2026-11-12, and again on 2026-12-04 while this guide was written.

## Overview

Inventories GitHub Actions across the own orgs and — only on an explicit, heavily guarded request — disables
Actions for an EXPLICIT, PINNED list of 9 repositories. The pinned scope is an operator decision recorded
2026-11-12; it is also written to `scripts/security/actions_disable_allowlist.txt`, and the test asserts both lists
are the same SET.

Three modes, default `list`:

- `list` — one TSV row per repo: visibility, archived, fork, workflow files, dynamic workflows, Pages
  (`build_type`, or `-` on 404), Actions enabled, allowed actions, last run, `selected`.
- `plan` — `list`, then compare the selection with `--repos-file` (when given) and print the apply-confirm token.
- `apply` — `PUT /repos/<r>/actions/permissions` with `enabled=false` for each repo of `--repos-file`, then read each
  one back.

`apply` is refused (exit 3) unless ALL hold: `GH_ACTIONS_APPLY=yes`; `--repos-file FILE` is given; the repo SET of
that file equals the pinned allowlist (order, comments and blank lines do not matter); `--apply-confirm` equals the
token of the PINNED allowlist — `sha256` of its repos sorted in C collation, one per line, first 12 hex characters,
printed by `plan`. The token is computed from the list BUILT INTO the script, never from the file you pass, so a
different file cannot carry its own token. The live selection over the orgs must equal the file exactly (repos
already disabled count as done). Any `ERR` row refuses apply (exit 1), because an unreadable repo might belong to
the selection.

## Prerequisites

- `bash`, `gh` (authenticated; every call is `gh api --hostname github.com`), `jq`.
- The gh keyring token for `github.com`. `GITHUB_TOKEN`, `GH_TOKEN`, `GH_HOST`, `GH_ENTERPRISE_TOKEN` and
  `GITHUB_ENTERPRISE_TOKEN` are unset for every call, so an ambient token cannot redirect or impersonate.
- `apply` needs admin on each repo.

## Usage examples

```sh
bash github_actions_inventory_disable.sh                       # list the orgs it defaults to
bash github_actions_inventory_disable.sh list --org vasic-digital
bash github_actions_inventory_disable.sh plan --repos-file scripts/security/actions_disable_allowlist.txt
GH_ACTIONS_APPLY=yes bash github_actions_inventory_disable.sh apply \
    --repos-file scripts/security/actions_disable_allowlist.txt --apply-confirm <token-from-plan>
```

| Flag | Meaning |
| --- | --- |
| `list` \| `plan` \| `apply` | mode; default `list` |
| `--org ORG` | repeatable; the orgs to enumerate |
| `--repos-file FILE` | the selection file (required for `apply`) |
| `--select files\|enabled` | default `files`: non-archived, Actions enabled, at least one workflow file. `enabled`: every non-archived repo with Actions enabled |
| `--include-pages` | do NOT exclude repos that serve GitHub Pages (they are `excluded-pages` otherwise) |
| `--apply-confirm TOKEN` | must equal the pinned-list token |

Measured (partial `list`, killed by a 20 s timeout while it was still enumerating):

```text
repo	visibility	archived	fork	workflow_files	dynamic	pages	actions_enabled	allowed	last_run	selected
vasic-digital/Android-Toolkit	public	false	false	-	-	-	true	all	-	no
vasic-digital/Integrations	private	false	false	-	-	-	true	all	-	no
vasic-digital/SDK	public	false	false	-	-	-	true	all	-	no
…
vasic-digital/ShareConnect	public	false	false	combined-qa-security.yml(disabled_manually),…	false	-	-|-|-	no
```

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | ok |
| 1 | a call failed, an `ERR` row exists, a PUT failed, a read-back is not `enabled=false`, or a `--repos-file` set differs from the pinned allowlist |
| 2 | usage error |
| 3 | `apply` refused (a gate, or the live selection differs from `--repos-file`) |
| 5 | missing prerequisite (`gh`, `jq`) |

## Edge cases — what a reader gets wrong

- **`apply` can only ever disable the 9 pinned repos.** A reader who expects a general "disable Actions" tool
  finds a refusal (exit 3) — by design: the scope is an operator decision, not a runtime computation.
- **A repo that GAINS a workflow later makes the run a difference and `apply` refuses**; nothing is silently swept
  in. Changing the scope needs a new operator decision and an edit of BOTH the script's `ALLOWLIST` and the
  `actions_disable_allowlist.txt` file.
- **The confirm token is bound to the PINNED list**, so copying it from a `plan` run against a different file does
  not help — the file must match the pinned set anyway.
- **`ERR` in any cell is fatal for `apply`** — an unreadable repo might be in the selection, and this script never
  guesses whether it is.
- **The workflows list is read as ONE page of `per_page=100`**; when `total_count` exceeds the list, the row is
  `ERR`. A repo with more than 100 workflow files therefore refuses apply.
- **Pages detection has two sources** — a dynamic/pages workflow, or `GET /repos/{r}/pages` answering 200 with any
  `build_type` (which includes Pages deployed by a custom workflow). A repo serving Pages is excluded unless
  `--include-pages`.
- **`LC_ALL=C` is exported** so `sort`, `comm` and the token collation agree; an `en_US` sort feeds `comm` "not in
  sorted order" garbage.
- **`last_run` is `-` when there is no run**, and a partially-joined row can read as `-|-|-` (visible in the measured
  output above) — another reason a row is not proof of anything until it is parsed per column.
- **The script is slow**: it makes several API calls per repo, and a rate limit shows up as a failed call (exit 1),
  not a partial success.

## Side effects

`list`/`plan`: read-only API GETs (and they consume rate-limit budget). `apply`: one PUT per repo plus a read-back,
which disables Actions for those repositories and therefore stops their workflows.

## Internal behaviour

`usage`/`fail` helpers → `row` prints one TSV line → argument parsing (mode, orgs, select, pages, confirm, repos
file) → per repo: several `gh api` calls with `jq` extraction, `ERR` markers on failure → `plan` compares sets and
computes the pinned-list token → `apply` re-checks all gates, PUTs `enabled=false`, then reads back and requires
`enabled=false`.

## Related scripts

| File | Relation |
| --- | --- |
| [forge_branch_protect](forge_branch_protect.md) | The other PROVISIONAL forge-mutation script, same gate-everything posture |
| [history_secret_scan](history_secret_scan.md) | Read-only repository scanning with control needles |
| `scripts/security/actions_disable_allowlist.txt` | The pinned scope file the test keeps in sync with the built-in list |

## Last verified

2026-12-04 (source read in full; a live `list` run produced the rows above and was killed by this session's 20 s
timeout, so the inventory is PARTIAL and the exit code 124 is the timeout's, not the script's. `plan` and `apply`
were NOT run).
