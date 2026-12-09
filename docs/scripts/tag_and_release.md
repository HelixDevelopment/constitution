# tag_and_release — guide

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-09T23:30:00Z |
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
with a clean tree, the CHANGELOG first heading, the badge check, and the reviewed-digest seam on an
export of `SHA` (see Edge cases).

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
- `--no-badge-check` exists for a recoverable badge outage, and using it is a recorded decision, not a
  routine flag: the badge row is a README claim, and tagging past a red badge ships the claim.
- A configured platform with no token is reported **SKIP**, never an error — an optional mirror must
  not block a release.
- Credentials never reach stderr: every network command's stderr is funnelled through
  [`redact_cut`](redact_cut.md)'s `rc_err_class`, so a URL with userinfo cannot be printed.
- **Reviewed-digest seam (§11.4.305 gate paragraph; structural replacement of the round-5 review finding
  R5-2, 2026-12-09).** The script hands `SHA` to `scripts/release/lib/seam_on_commit.sh`
  ([guide](seam_on_commit.md)), which decides applicability from the tree of `SHA` (`not applicable`
  only for a consumer commit with neither a digest pack nor the propagation engine), writes that
  commit's own hash-checked objects into a temporary directory and runs that commit's
  `scripts/release/lib/require_independent_digests.sh` there with a cleared environment. A missing
  helper, a seam missing from the commit, a refusal or a seam that cannot run aborts before any write.
  The tag is created on `SHA`, so a HEAD that moves after the seam cannot change what the seam read.
  Tested by `tests/release/test_tag_and_release.sh` C60 to C70 (C66 to C68: an unreviewed `SHA` hidden
  behind a clean `git status` by assume-unchanged, skip-worktree or a replace ref; C69: a digest pack
  committed but hidden in the working tree; C70: the seam commits unreviewed text while it runs, so HEAD
  moves after the check, and the tags and both pushed `main` refs still name `SHA`).
- **Helper notes and exit 2 (round-1 review of the structural replacement, findings F2 and F3).** Every
  `seam_on_commit: NOTE` line of the helper (a submodule not exported, a committed link neutralised) is
  printed with an `INFO ` prefix whatever the result; on a refusal or a run that cannot complete, the last
  lines of the helper's other output are printed too. Tested by C71 (both NOTE lines reach the operator;
  mutant C71m, the forwarding removed, killed) and C72 (an object of `SHA` that does not hash to its id:
  "could not run, exit 2", no tag, no push; mutant C72m, `0|2)`, killed).
- **CHANGELOG and badges (round-1 review of the structural replacement, finding F5).** The CHANGELOG
  preflight and the release notes now read `git --no-replace-objects show SHA:CHANGELOG.md`, so a replace
  ref on `SHA` cannot change the published notes. The badge check still runs `compute_badges.sh --check`
  on the working tree (it has no commit mode); the script refuses unless HEAD is `SHA` and the tree is
  clean, and its abort message now says that it read the working tree, not `SHA`. A badge check on an
  export of `SHA` is recorded as owed work, not done here.

## Related scripts

- [`changelog_edit`](changelog_edit.md) — produces the CHANGELOG structure the preflight requires.
- [`release_all`](release_all.md) — the orchestrator that gates the FULL label on evidence.
- [`redact_cut`](redact_cut.md) — the credential-safe output controls.
- [`derive_release_facts`](derive_release_facts.md) — the mechanical facts a release entry quotes.

## Last verified date

2026-12-09 (§11.4.305 structural replacement, round 1) — `tests/release/test_tag_and_release.sh` from an archive
copy of the vehicle with the network unshared: `RESULT: pass=566 fail=0`, C60 to C70 included. C70 against two
one-line mutants of a copy of the script (`TAR_SCRIPT`): tagging `HEAD` instead of `SHA` adds exactly three failures
(the exit status and C70's two tag checks), and pushing `HEAD:refs/heads/main` instead of `SHA` adds exactly three
(the exit status and C70's two `main` checks). An unmutated copy in the same place, the control, fails 56 other cases
because it is relocated (they exit 2 there, for example the publisher cases C17 to C22; which file each one misses
was not established) and passes all of C70; besides their three, both mutants fail exactly those 56
(`docs/qa/anchor_305_structural_r1_2026-12-09/c70_mutants/`).

2026-12-05 — header guarantees and the atomic-push read-back rule read at this revision. Not
executed.
