# tag_and_release — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:52:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [The atomicity guarantee](#the-atomicity-guarantee)
- [When a remote counts as OK](#when-a-remote-counts-as-ok)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/release/tag_and_release.sh` (see the file; the header documents the
full guarantee list).
Tests: `tests/release/`.

## Overview

Tags one reviewed release commit, pushes it to every upstream, then publishes platform releases —
"safely and resumably". Each guarantee in the header is a finding of the v73.4 review (I-3 and
m-3/m-4), not a design preference.

## Prerequisites

- `bash`, `git`, `jq`, and the sourcing library [`redact_cut`](redact_cut.md).
- Every remote fetched (the script fetches and **aborts** on a failed fetch).
- The tagged CHANGELOG's **first `## ` heading** must start with the tag — which is why
  [`changelog_edit`](changelog_edit.py.md) exists.
- `scripts/badges/compute_badges.sh --check` passing, unless `--no-badge-check`.

## Usage

```sh
scripts/release/tag_and_release.sh --tag TAG --sha SHA --remotes "R1 R2 ..." \
    [--title TITLE] [--prerelease] [--gitlab-released-at ISO8601] [--message MSG] \
    [--release github:REMOTE:OWNER/REPO]... \
    [--release gitlab:REMOTE:OWNER/REPO]... \
    [--release gitea:REMOTE:BASE_URL:OWNER/REPO:TOKEN_VAR]... \
    [--no-badge-check] [--dry-run]
```

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | tag pushed and verified on every remote, platform releases attempted |
| non-zero | an abort — nothing was written before the failing preflight |

The ordering is the contract: **nothing is written before every preflight passes.** Preflights are
every remote fetched (a failed fetch aborts), every remote's `main` an ancestor of `SHA`, `HEAD == SHA`
with a clean tree, the CHANGELOG first heading, and the badge check.

## The atomicity guarantee

`main` and the tag reach a remote **together**:

```text
git push --atomic REMOTE SHA:refs/heads/main refs/tags/TAG:refs/tags/TAG
```

When a server does not support atomic pushes, `main` is pushed first and the tag **only after the
remote's `main` reads back as `SHA`** — so a tag never lands on a remote whose `main` does not contain
it. That is the failure mode this avoids: an annotated tag visible on a mirror for a commit that
mirror cannot resolve.

## When a remote counts as OK

`git ls-remote` must show all three: `main == SHA`, the **tag object** equal to the local tag object,
and the tag **peeling** to `SHA`. A platform release is created **only** for an OK remote; GitLab gets
`--ref SHA` as a second guard.

Checking only that the tag exists would pass on a lightweight tag, on a tag pointing at a different
commit, or on a tag whose object identity differs between hosts — three distinct mis-publications.

## Edge cases

- `--dry-run` performs the preflights and prints the plan; it writes nothing.
- A remote whose tag cannot be read (`git ls-remote` fails) is never read as "no tag here": the run aborts with
  `ABORT <remote> could not be read for its tag (git exit N, reason class: C; git's own message is withheld ...)`.
  The reason class `C` is the only detail printed; no byte of git's message (it can carry a credential) is shown.
  The same holds for each push URL of a remote (the URL itself is not printed). In a `--dry-run` ONE unreadable push
  URL is a `WOULD-GAP PUSH-URL-UNREADABLE` for that URL only: the tag read of the remote's other, readable URLs still
  happens, and the run exits 5 (a gap). Tests: C60 (reason class, no tag pushed) and C61 (per-URL dry run).
- `--no-badge-check` exists for a recoverable badge outage, and using it is a recorded decision, not a
  routine flag: the badge row is a README claim, and tagging past a red badge ships the claim.
- A configured platform with no token is reported **SKIP**, never an error — an optional mirror must
  not block a release.
- Credentials never reach stderr: every network command's stderr is funnelled through
  [`redact_cut`](redact_cut.md)'s `rc_err_class`, so a URL with userinfo cannot be printed.

## Related scripts

- [`changelog_edit`](changelog_edit.md) — produces the CHANGELOG structure the preflight requires.
- [`release_all`](release_all.md) — the orchestrator that gates the FULL label on evidence.
- [`redact_cut`](redact_cut.md) — the credential-safe output controls.
- [`derive_release_facts`](derive_release_facts.md) — the mechanical facts a release entry quotes.

## Last verified date

2026-12-05 — header guarantees and the atomic-push read-back rule read at this revision. Not
executed.
