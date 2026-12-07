# provider_rest.sh — guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T01:12:43Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [HONEST BOUNDARY (§11.4.6)](#honest-boundary-1146)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Adapter: `scripts/pr/lib/provider_rest.sh` (sourced by `scripts/pr/lib/provider.sh`; never executed on its
own). Engine guide: `docs/scripts/pr_deliver.md`. Manual:
`docs/manuals/pr_delivery_engine_manual.md`.

## Overview

Implement the provider-neutral verb surface over the GitLab and Gitea REST APIs, because on this host the
GitLab CLI is unusable: `/snap/bin/glab` answers "cannot create temporary directory for the root file
system" before it parses any argument, while the REST API with a token works. Gitea covers Codeberg and any
self-hosted Gitea/Forgejo.

Two provider families live in this one file because they share the transport: `pr_rest_call` puts the token
in a `0600` curl config file, never in argv and never in the child environment, and every verb turns the JSON
into the same one-line `key=value` record the GitHub adapter emits — so no caller learns a provider name.

## Prerequisites

- `curl` (override: `PR_CURL_BIN`), **`jq`** — the JSON parsing depends on it, and a missing `jq` is a
  refusal (`pr_tool_absent:jq` at preflight), never a silent empty answer.
- `PR_API_BASE`, `PR_REPO_SLUG`, `PR_CRED_NAME` from `lib/provider.sh`; the token value is read by name at
  call time.
- For GitLab the project path is URL-encoded from `owner/repo`; no `glab` and no local GitLab CLI are needed.

## Usage examples

```bash
. "$PR_SELF_DIR/lib/provider.sh"

prv_identity                       # GitLab: /user; Gitea: /user
prv_repo_probe                     # normalised into the same record shape as GitHub
prv_pr_list_head task/CON-641-x    # number= state= head= base= draft= url=
prv_merge 17 4f2c1a9… merge-commit # GitLab carries sha=; Gitea carries none
```

A raw call, for diagnosis:

```bash
pr_rest_call GET "/projects/owner%2Frepo" >/dev/null; echo "HTTP $PR_LAST_HTTP"
```

## Edge cases

- **A missing token answers `HTTP 401` without a request**; `pr_rest_call` otherwise prints `HTTP <code>` and
  returns 1, and the calling verb turns that into the provider's error text.
- **A missing `jq`** prints `provider: jq is required for a REST provider and is not installed` and returns
  1; preflight refuses earlier with `pr_tool_absent:jq`.
- **GitLab has no review OBJECT on the free tier**: the recorded verdict is a merge-request NOTE, so notes are
  the review surface and the marker inside the note is what gets verified. The engine's contract is unchanged
  — the marker, its head and its findings digest are still read back.
- **GitLab's merge carries a head pin** (`sha=<head>`), the same guarantee as GitHub's `--match-head-commit`.
- **Gitea's merge endpoint carries NO head pin.** The engine therefore re-reads the head immediately before the
  call and re-verifies after it — a narrower guarantee than GitHub's, recorded rather than glossed over.
- **Only a merge commit is offered** by either adapter: a squash or rebase would lose the reviewed head, so the
  request is refused here rather than sent and silently accepted.
- **GitLab normalises `state` to upper case** and derives `mergeable` from `detailed_merge_status` /
  `merge_status`, so `lib/steps.sh` sees the same `MERGED` / `MERGEABLE` / `CONFLICTING` / `UNKNOWN` values it
  sees from GitHub. `UNKNOWN` is what makes the merge step poll, then report `mergeability_unknown`.
- **`head_owner` is empty for GitLab**, so the fork refusal cannot fire there: the engine makes no claim it
  cannot support. `author=` is reported (`.author.username`), which is what `review`/`merge` use for the
  author != reviewer invariant (§11.4.240).

## Internal behaviour

- `pr_rest_call METHOD PATH [BODY_FILE]` reads `PR_LAST_HTTP`, strips the trailing status line produced by
  `--write-out '\n%{http_code}'`, returns the body on 2xx and `HTTP <code>` otherwise; a `45 s` `max-time`
  bounds every call.
- `pr_rest_write METHOD PATH JSON` materialises the JSON in a `0600` temp file and removes it on both paths,
  so a body never has to be quoted into an argv.
- `prv_<provider>_<verb>` functions are looked up by `pr_adapter` in `lib/provider.sh`; a verb a provider does
  not implement is `provider_unimplemented:<provider>:<verb>` (exit 3), never a silent no-op.
- Both adapters build their records with `jq -r` so the shape is stable: `number= state= head= base= draft=
  mergeable= merge_state= merge_commit= url= head_owner= author=`.

## HONEST BOUNDARY (§11.4.6)

Measured on this host (capability report of 2026-12-04):

- **GitLab MERGE is UNCONFIRMED-live.** The token carries `api`, the account is Owner (access_level 50)
  against a required Maintainer (40), `approvals_before_merge` is 0 and `remove_source_branch_after_merge` is
  true on both GitLab projects — but **no merge request was ever merged there (none exists)**.
- **The Gitea write verbs are UNCONFIRMED-live.** Codeberg answered repository, permission and
  branch-protection GETs; no pull request was created or merged.
- `gitflic` / `gitverse` are refused as `provider_unimplemented`: every probed path answered 404 or a
  validation error, and nothing is guessed.

The hermetic suites prove how this code DECIDES on given answers; they never prove these APIs.

## Related scripts

- [`provider.md`](provider.md) — the verb contract, credential probe, `pr_rest_call` and dispatch.
- [`provider_github.md`](provider_github.md) — the measured adapter, for comparison.
- [`steps.sh`](steps.md) — the state machine that consumes these records.
- [`supported_git_providers`](../guides/supported_git_providers.md) — the provider matrix for the whole fleet.

## Last verified

2026-12-04 — read against `scripts/pr/lib/provider_rest.sh` (355 lines; GitLab first, Gitea second). The
UNCONFIRMED list is copied from the file's own measured boundary, not inferred.
