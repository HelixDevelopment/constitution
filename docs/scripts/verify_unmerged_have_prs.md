# scripts/sync/verify_unmerged_have_prs.sh — §11.4.302(E) read-only proof that no change sits outside `main` without a pull request

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:40:22Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

§11.4.302 says every change reaches `main` through a pull request, in the project root
and in every own-org submodule. A change pushed to a branch and then forgotten — no pull
request, never merged — is exactly the "left behind" state the anchor forbids. This tool
answers one question per branch, from LIVE data: **is this branch's tip either already in
the base branch, or covered by an open pull request, or covered by a recorded exemption?**

It reads one remote's heads with `git ls-remote --heads` and classifies every branch other
than the base branch:

| Verdict | Meaning |
| --- | --- |
| `MERGED` | tip is contained in the remote base tip — nothing sits outside `main`; the branch is only stale |
| `OPEN-PR` | tip is not in `main` and an open pull request has exactly this branch as its head |
| `EXEMPT` | tip is not in `main` and an `--exempt` row matches it (glob) with a non-empty reason |
| `NO-PR` | tip is not in `main`, no open pull request, no exemption — a §11.4.302 finding |
| `UNKNOWN` | the tip object is not in the local object store, so containment cannot be decided |

The tool is strictly read-only. It never fetches, pushes, commits, creates or edits a pull
request, or changes any ref. Its entire write surface is one `mktemp` file for the pull-request
list, trap-cleaned on exit.

## Prerequisites

- `bash`, `git`, and read access to the remote it inspects (`ls-remote` is the only network call
  unless `--gh` is used, which adds one `gh pr list` GET).
- The base branch's live tip MUST already be in the local object store — run `git fetch` first,
  otherwise the run is `2` (cannot decide) rather than a guess.
- One pull-request source is MANDATORY: `--prs-file FILE` or `--gh OWNER/NAME`. There is no
  default, because "no PR list supplied" is not the same fact as "no PRs" (§11.4.201(6)).
- For `--gh`: the `gh` CLI, authenticated, and working network. A `gh` failure is exit `2`, never
  "no PRs".

## Usage examples

```bash
# 1. The common case: pull the open PR heads into a file, then verify
gh pr list -R OWNER/NAME --state open --limit 1000 --json headRefName --jq '.[].headRefName' > /tmp/prs
bash scripts/sync/verify_unmerged_have_prs.sh --repo . --prs-file /tmp/prs

# 2. Fetch the PR list live instead of via a file
bash scripts/sync/verify_unmerged_have_prs.sh --gh OWNER/NAME

# 3. Recorded dispositions for preserved work-in-progress refs (TSV: <branch glob>\t<reason>)
bash scripts/sync/verify_unmerged_have_prs.sh --prs-file /tmp/prs --exempt docs/sync/exemptions.tsv

# 4. A mirror whose base is not called main, quiet enough for a gate
bash scripts/sync/verify_unmerged_have_prs.sh --remote upstream --branch trunk \
  --prs-file /tmp/prs --quiet

# 5. Bound the network calls (seconds; default 25)
bash scripts/sync/verify_unmerged_have_prs.sh --gh OWNER/NAME --timeout 10
```

`--quiet` prints only non-clean rows plus the `RESULT:` line — the shape a gate wrapper wants.

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every branch was `MERGED`, `OPEN-PR` or `EXEMPT` |
| `1` | at least one `NO-PR` — a §11.4.302 finding |
| `2` | could not determine: unreachable remote, no base branch on the remote, base or branch tip missing from the local object store, a bad exemption row, a missing/unreadable PR list, a `gh` failure, or a usage error |

**`2` is never a pass**, and precedence is `1` outranks `2` outranks `0` — a run that knows one
real `NO-PR` reports the finding even when other branches are undecidable. There is no SKIP code:
an unrun or undecidable check must not be readable as a clean tree (§11.4.201).

## Edge cases

- **Exact branch-name match for PRs.** The pull-request heads are matched with `grep -Fxq`, so a
  PR whose head is `feature` does NOT cover a branch `feature-x`, and `feature-x2` does not
  either. Prefix or substring matching would silently clear real findings.
- **PR-list formatting is tolerated, matching is not.** `#` comment lines and blank lines are
  stripped and trailing whitespace trimmed, so `gh` output, a hand-made file and a file with a
  trailing `# note` header all work. Leading tokens are not trimmed into a different branch name.
- **A malformed exemption row makes the run `2`, and the row is ignored.** A row with no TAB, an
  empty glob, or an empty/whitespace-only reason is reported on stderr and counted as an
  unknown — it never quietly grants an exemption. An empty-reason row on a branch that `NO-PR`
  would flag yields `1` (the finding outranks the undecidable row); on a branch that already has
  an open PR it yields `2`.
- **Exemption globs are patterns, not paths.** `wip/preserve-*` matches as a shell glob
  (`[[ $b == $glob ]]`), so a recorded disposition can cover a family of refs.
- **A tip that is not in the local object store is `UNKNOWN`, never `MERGED`.** This is the case
  that a naive `git branch --merged` misses: the branch exists on the remote, the local clone has
  never fetched it, and "I cannot see it" is not "it is merged".
- **A remote with no base branch is `2`.** Pointing `--branch trunk` at a `main`-only remote must
  not report an empty branch set as clean.
- **An unreachable remote is `2`.** Exit code from `ls-remote` is checked; a dead remote is not an
  empty remote.
- **`--prs-file` and `--gh` are mutually exclusive**, and one of them is required.
- **Ambient `GIT_DIR` / `GIT_WORK_TREE` / `GIT_INDEX_FILE` / `GIT_PREFIX` / `GIT_COMMON_DIR` /
  `GIT_OBJECT_DIRECTORY` / `GIT_ALTERNATE_OBJECT_DIRECTORIES` / `GIT_NAMESPACE` are unset** before
  any work, so a run from inside a hook or a nested git context cannot be pointed at the wrong
  repository.
- **Credentials never print.** Userinfo is stripped from every URL the tool echoes
  (`strip_userinfo`), so a remote URL with an embedded token is not leaked into a log (§11.4.10).

## Internal behaviour

1. Parse flags; validate `--timeout` is a positive integer; reject both-or-neither PR source;
   confirm `--repo` is a git repository (`git rev-parse --git-dir`).
2. Build the pull-request set: either `gh pr list -R … --state open --limit 1000 --json
   headRefName --jq '.[].headRefName'` under `timeout`, or the file filtered through
   `grep -v -E '^[[:space:]]*(#|$)'` and trailing-space `sed`. Any failure increments the
   unknown counter.
3. Parse the exemption TSV into two parallel arrays (globs, reasons), rejecting rows per the edge
   cases above and counting each rejection as unknown.
4. `git ls-remote --heads <remote>` under `timeout`; non-zero exit is `2`. Extract the base tip by
   exact `refs/heads/<base>` match; absent base is `2`; base tip not present locally
   (`git cat-file -e <tip>^{commit}`) is `2`.
5. For each non-base head: `cat-file -e` the tip (else `UNKNOWN`), then `git merge-base
   --is-ancestor <tip> <base-tip>` (`MERGED`), then exact-name PR match (`OPEN-PR`), then the
   exemption globs in order (`EXEMPT`), else `NO-PR`.
6. One `RESULT:` line names the remote, the URL (userinfo stripped), the branch count and both
   counters, and the exit code follows the precedence rule above.

## Related scripts

- `scripts/gates/cm_unmerged_have_prs_mutation_test.sh` — the §1.1 paired mutation suite that
  proves this tool is a genuine instrument (21 cases).
- `scripts/sync/verify_upstream_parity.sh` — the sibling read-only parity verifier (§11.4.299).
- `scripts/sync/verify_constitution_latest.sh` — read-back that the constitution submodule is at
  its latest upstream tip (§11.4.299(H)).
- `Constitution.md` §11.4.302, §11.4.297, §11.4.299, §11.4.201, §11.4.6.

## Last verified date

2026-12-05 — script read in full at `scripts/sync/verify_unmerged_have_prs.sh` (the header block
and every branch of the body pinned above), and its paired suite executed on this tree:
`cm_unmerged_have_prs_mutation_test.sh` reported `RESULT: pass=21 fail=0 (expected 21)`, exit 0.
