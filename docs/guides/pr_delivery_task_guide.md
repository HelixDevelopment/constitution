# Task guide — deliver a change as a pull request

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-29T10:00:00Z |
| Status | active |

## Table of contents

- [Before you start](#before-you-start)
- [8 steps](#8-steps)
  - [1. Prove the delivery is possible (do this first, always)](#1-prove-the-delivery-is-possible-do-this-first-always)
  - [2. Make your change](#2-make-your-change)
  - [3. Create the branch, commit, push and open the pull request](#3-create-the-branch-commit-push-and-open-the-pull-request)
  - [4. Have an INDEPENDENT reviewer review the pull request](#4-have-an-independent-reviewer-review-the-pull-request)
  - [5. Post the verdict and read it back](#5-post-the-verdict-and-read-it-back)
  - [6. Merge (every condition is re-checked, then pinned to the reviewed head)](#6-merge-every-condition-is-re-checked-then-pinned-to-the-reviewed-head)
  - [7. Verify the delivery yourself](#7-verify-the-delivery-yourself)
  - [8. Report](#8-report)
- [When it does not go through](#when-it-does-not-go-through)
- [What "done" looks like](#what-done-looks-like)
- [Last verified](#last-verified)

Manual: [`docs/manuals/pr_delivery_engine_manual.md`](../manuals/pr_delivery_engine_manual.md) (phases, exit
codes, reason codes, configuration). FAQ: [`docs/faq/pr_delivery_faq.md`](../faq/pr_delivery_faq.md).
Operator guide (wiring, recovery):
[`docs/guides/pr_delivery_engine_guide.md`](pr_delivery_engine_guide.md).

**This guide is task-oriented: it answers "I want to deliver this change as a pull request — what do I type, and
how do I know it worked?"** It does not re-explain the contract; it points at the manual for that.

## Before you start

| You need | Why | Check |
| --- | --- | --- |
| the project is in `mode=pr` | in `mode=direct` every subcommand answers `NO-OP` and no pull request is part of the flow | `bash scripts/pr/pr_deliver.sh config` → `mode=pr` |
| a task id | one task id is one branch, one pull request | your tracker (for example `CON-641`) |
| a roadmap item id | the commit trailer is read back; ids only, no annotation | the tracked item the work belongs to |
| your change staged in the working tree | the engine delivers a change; it never invents one | `git status` shows a diff |
| a pull request that CAN be merged | a hanging pull request is worse than none | `preflight` below |

## 8 steps

### 1. Prove the delivery is possible (do this first, always)

```console
$ bash scripts/pr/pr_deliver.sh preflight --task CON-641
…
RESULT: READY
```

`READY` is the only answer that lets you continue (`create` runs this check itself and refuses without it). If
it refuses, read the failing `CHECK` line and its `REASON:` — nothing has been created and nothing needs
cleaning up.

### 2. Make your change

Edit, add and delete files as usual. The engine does not curate the diff: `create` stages the whole working
tree with `git add -A` and commits it.

### 3. Create the branch, commit, push and open the pull request

```console
$ bash scripts/pr/pr_deliver.sh create --task CON-641 --slug delivery-docs --roadmap-item CON-641
BRANCH: task/CON-641-delivery-docs (created)
COMMIT: 4f2c1a9… Roadmap-Item: CON-641
PUSH: task/CON-641-delivery-docs -> pr_remote @ 4f2c1a9… (read back)
PR: 128 (created and read back)
STATE: pr_opened
RESULT: OK
```

Add `--message "…"` for a custom commit title, and `--multi-task-reason "…"` when you pass more than one
`--roadmap-item`.

#### The `Roadmap-Item:` trailer must be a real item id (§11.4.293(A))

Every commit carries `Roadmap-Item: <id>`, and `<id>` is the id of a tracked workable item. Documentation-only
work is no exception: register it as its own item (the §11.4.202 reporting directive or the tracker CLI) **before**
the work starts, and pass that id. A free-text token such as `none-doc-only` is not an item id and must not be used:
the trailer then names no work, so the commit cannot be joined to the roadmap (this is CON-271, a process-doc finding
against two commits that carried `Roadmap-Item: none-doc-only`). Honest limit: `pr_deliver.sh` does not validate the
value today, it copies whatever `--roadmap-item` receives into the trailer, so the rule is enforced by the author and
by review, not by the tool; a validation gate is tracked separately.

### 4. Have an INDEPENDENT reviewer review the pull request

The reviewer — a different agent, never the author — produces a verdict file:

```text
VERDICT: PASS
HEAD: <the pull request's current head sha>
REVIEWER: reviewer-a
SUBSTRATE: opus-xhigh
FINDINGS: 0
---
src/a.sh:12: minor: an example finding
```

Before it records the verdict, `review` runs the mechanical pre-review check (`scripts/review/precheck.sh`) itself for the base branch and this head, and refuses with `precheck_red` or `precheck_blind` when it is not green, so a reviewer is never paid for a missing trailer or an orphan document. See the [precheck receipt guide](precheck_receipt_guide.md).

### 5. Post the verdict and read it back

```console
$ bash scripts/pr/pr_deliver.sh review --task CON-641 --verdict-file /tmp/verdict.txt --reviewer reviewer-a
REVIEW: reviewer-a PASS on 4f2c1a9… (read back)
REVIEWS: 1 independent PASS on 4f2c1a9… (minimum 2: reviewer-a)
RESULT: BLOCKED
REASON: review_quorum_unmet:1/2
```

That `BLOCKED` is not an error: one verdict was recorded and one more independent PASS is owed. Repeat steps 4
and 5 for each further reviewer; the run that reaches `review_fanout_min` posts the aggregate `PR-GO` record and
answers `RESULT: OK`.

### 6. Merge (every condition is re-checked, then pinned to the reviewed head)

```console
$ bash scripts/pr/pr_deliver.sh merge --task CON-641 --dry-run     # optional: prove the conditions first
CONDITION: go_record=2
CONDITION: reviews=2/2
CONDITION: base_ancestor=yes
CONDITION: mergeable=MERGEABLE
DRY-RUN: every merge condition holds; the merge was not issued
RESULT: OK

$ bash scripts/pr/pr_deliver.sh merge --task CON-641
MERGED: 128 state=MERGED merge_commit=9c1f2ab…
LANDING: merge-commit 9c1f2ab… second parent 4f2c1a9… (verified)
PARITY: every declared upstream carries 9c1f2ab…
CLEANUP: task/CON-641-delivery-docs deleted from pr_remote (read back absent)
STATE: done
RESULT: OK
```

### 7. Verify the delivery yourself

Three checks, each independent of the engine's own report:

```console
$ bash scripts/pr/pr_deliver.sh status --task CON-641     # journal state + provider state side by side
$ git log --oneline -1 pr_remote/main                     # the merge commit is on the base branch
$ git ls-remote --heads pr_remote 'refs/heads/task/CON-641-*'   # prints nothing: the branch is retired
```

Then prove §11.4.299 parity directly, rather than trusting the `PARITY:` line:

```console
$ bash scripts/sync/verify_upstream_parity.sh --repo . --sha <merge-commit>
```

### 8. Report

Quote the `RESULT:`/`REASON:` pair and the merge commit. If anything is still `BLOCKED`, run
`recover` (next section) instead of re-running `create` by hand.

## When it does not go through

```console
$ bash scripts/pr/pr_deliver.sh status --task CON-641
$ bash scripts/pr/pr_deliver.sh recover --task CON-641
```

`recover` reads the journal and the provider and resumes from wherever the run stopped — it never re-creates a
branch or pull request that already exists. The decision table per state is in the operator guide, §6.

| What you saw | What it means | What to do |
| --- | --- | --- |
| `BLOCKED review_quorum_unmet:1/2` | not enough independent PASS verdicts yet | dispatch the remaining reviewer(s), then `review` again |
| `BLOCKED approval_identity_absent` | the reviewer list contains only the author, under `report-and-stop` | configure a distinct reviewer, or record `author_only_reviewer_policy=report-and-merge` |
| `BLOCKED head_moved` | the reviewed head is gone (the base was merged in, or someone pushed) | review the new head, then `merge` |
| `BLOCKED pr_conflicts` | the base moved into a conflict | merge the base into the branch (**never rebase**), push, re-review |
| `BLOCKED mergeability_unknown` | the platform had not computed mergeability within the budget | wait, then `merge` again |
| `BLOCKED mirror_lag` | merged on the platform, not yet on every upstream | `scripts/sync/push_all_upstreams.sh --repo . --apply`, then `recover` |
| `REFUSED stale_branch` | the task branch is merged but still on the remote | retire the branch, then `create` |
| `FAIL landing_form_unexpected` | the platform landed a squash/rebase: the reviewed head is not in the merge commit | investigate; the branch is kept on purpose |
| `LOCKED` | another run owns this repository+task | `status` to find it; wait or stop it |

## What "done" looks like

`RESULT: OK` with the journal at `done`, and the three verification checks in step 7 passing. Anything less —
including a `RESULT: OK` with a journal state short of `done` — is unfinished work, not a delivered change.

## Last verified

2026-12-04 — the commands, line shapes and codes above are taken from `scripts/pr/pr_deliver.sh`,
`scripts/pr/lib/steps.sh` and `scripts/pr/lib/common.sh` at the revision this page was written, and the
SUCCESS path is the one `tests/pr/test_pr_lifecycle.sh` drives end to end. No live provider run is claimed.
