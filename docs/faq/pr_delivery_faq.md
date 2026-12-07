# Pull-request delivery engine FAQ

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T01:07:51Z |
| Status | active |

## Table of contents

- [Preflight](#preflight)
  - [Why does preflight refuse, and what is it protecting me from?](#why-does-preflight-refuse-and-what-is-it-protecting-me-from)
  - [Is a `SKIP` in the preflight output a pass?](#is-a-skip-in-the-preflight-output-a-pass)
  - [Why did it stop with exit 5 on a machine with no network?](#why-did-it-stop-with-exit-5-on-a-machine-with-no-network)
- [Review and approval](#review-and-approval)
  - [Why is an APPROVE event not the gate?](#why-is-an-approve-event-not-the-gate)
  - [Can the author review their own pull request?](#can-the-author-review-their-own-pull-request)
  - [The reviewer cannot be assigned / the reviewer request is refused. What now?](#the-reviewer-cannot-be-assigned-the-reviewer-request-is-refused-what-now)
  - [My review was posted but the engine still says `review_not_landed`.](#my-review-was-posted-but-the-engine-still-says-review_not_landed)
  - [Can a reviewer reuse a verdict after the author pushes a fix?](#can-a-reviewer-reuse-a-verdict-after-the-author-pushes-a-fix)
  - [Does one PASS verdict suffice?](#does-one-pass-verdict-suffice)
- [Repository shapes](#repository-shapes)
  - [My repository only allows squash merges. What happens?](#my-repository-only-allows-squash-merges-what-happens)
  - [What happens when the task branch is stale?](#what-happens-when-the-task-branch-is-stale)
  - [Someone opened a second pull request for my task. And what about a draft?](#someone-opened-a-second-pull-request-for-my-task-and-what-about-a-draft)
  - [Can it deliver a pull request whose head lives in a fork?](#can-it-deliver-a-pull-request-whose-head-lives-in-a-fork)
- [Concurrency, state and recovery](#concurrency-state-and-recovery)
  - [Two agents ran `create` on the same task. What happened?](#two-agents-ran-create-on-the-same-task-what-happened)
  - [Can I put the journal in the repository?](#can-i-put-the-journal-in-the-repository)
  - [The run died half way. Do I lose the pull request?](#the-run-died-half-way-do-i-lose-the-pull-request)
  - [Why did merge answer `BLOCKED mirror_lag` after a successful merge?](#why-did-merge-answer-blocked-mirror_lag-after-a-successful-merge)
  - [`reap` lists my pull request as an orphan. Will it close it?](#reap-lists-my-pull-request-as-an-orphan-will-it-close-it)
- [Behaviour people find surprising](#behaviour-people-find-surprising)
  - [I passed two roadmap items and it refused before committing.](#i-passed-two-roadmap-items-and-it-refused-before-committing)
  - [It says `no_changes_to_deliver`. I thought it would commit for me.](#it-says-no_changes_to_deliver-i-thought-it-would-commit-for-me)
  - [The provider returned an error on create, yet a pull request exists.](#the-provider-returned-an-error-on-create-yet-a-pull-request-exists)
  - [Why does `merge` re-run preflight when it says preflight is informational there?](#why-does-merge-re-run-preflight-when-it-says-preflight-is-informational-there)
  - [`RESULT: OK` but the journal is not at `done`. Is it delivered?](#result-ok-but-the-journal-is-not-at-done-is-it-delivered)
  - [Does this engine prove my change is correct?](#does-this-engine-prove-my-change-is-correct)
- [Where these answers come from](#where-these-answers-come-from)
- [Last verified](#last-verified)

Manual: [`docs/manuals/pr_delivery_engine_manual.md`](../manuals/pr_delivery_engine_manual.md). Task guide:
[`docs/guides/pr_delivery_task_guide.md`](../guides/pr_delivery_task_guide.md). Operator guide:
[`docs/guides/pr_delivery_engine_guide.md`](../guides/pr_delivery_engine_guide.md).

**Provenance of these questions (§11.4.257(c) / §11.4.6, stated plainly).** Every question below is derived
from a failure path that exists in the code — a refusal code, a BLOCKED branch, or a recorded measurement in
the source's own comments — not from a hypothetical user. The last section names, per answer, the file and
function the answer is read from, so a reader can check any claim without trusting this page. No live provider
run is claimed anywhere below; where the source records a measurement, it is labelled as recorded, not
re-measured.

## Preflight

### Why does preflight refuse, and what is it protecting me from?

Because the flow's absolute constraint is "a pull request may be created only if it can also be reviewed and
merged". A hanging pull request is worse than no pull request, so preflight proves — from the provider's own
API, before anything is created — that a merge is reachable. Every refusal maps to one closed code:

| What you see | Cause | Fix |
| --- | --- | --- |
| `credentials_refused` | every candidate credential was tried and refused, including the CLI keyring | fix the credential; the engine records WHICH variable was refused, never a value |
| `credentials_absent` | none of the provider's token variables is set | export one of the variables `config/forge/hosts.tsv` names for this host |
| `credentials_no_merge_right` | the credential works but lacks push/admin on this repository | get the right; reads succeeding is not enough |
| `provider_ambiguous:pr_remote_…_push_urls` | the configured remote pushes to more than one URL | declare a single-host remote (a fan-out remote would publish the task branch everywhere) |
| `unknown_forge:<host>` | the remote's host has no row in `config/forge/hosts.tsv` | add the host, or fix the remote URL |
| `merge_method_not_allowed:ff-only` | `landing_form=ff-only` | use `merge-commit`: a squash or rebase would lose the reviewed head |
| `approvals_unobtainable:2>1` | the branch requires more approvals than there are non-author accounts | add a distinct approver, or lower the branch's requirement |
| `status_checks_unrunnable:<ctx>` | the branch requires status checks with no proven producer | remove the requirement, or record `required_checks_assume_run=on` |
| `base_absent:<base>` | `refs/heads/<base>` does not exist on the remote | fix `base`, or push the base branch |
| `duplicate_pr:<branch>` | two open pull requests already exist for this task | close one; the engine will not choose |
| `stale_branch:<branch>` | a merged pull request's branch is still on the remote | retire the branch, then re-run |
| `tree_detached` / `tree_not_quiescent` | detached HEAD, or a merge/rebase/cherry-pick in progress | finish or abort the git operation first |
| `no_recorded_decision` | `decision_id` is a placeholder | record the operator decision in the declaration |

### Is a `SKIP` in the preflight output a pass?

No. `SKIP <reason>` means the check could not be evaluated yet — without a task id the drift and mergeability
checks skip, and mergeability also skips when no pull request exists (the platform computes it only once there
is one). `NOTE` is information. Neither is a pass and neither is counted as one. `CANNOT-DETERMINE` is
stronger: it BLOCKS with exit 5.

### Why did it stop with exit 5 on a machine with no network?

Because an instrument could not answer. `git ls-remote` failing gives `CHECK P6 base CANNOT-DETERMINE` and
`REASON: unreachable_upstream:<remote>`; the engine refuses to assume the base branch exists. Exit 5 is never
"close enough to a pass".

## Review and approval

### Why is an APPROVE event not the gate?

Because on a platform with one identity the platform itself refuses an author's approval. Recorded measurement
in the source: GitHub answers

```console
$ gh api -X POST repos/O/R/pulls/N/reviews -f event=APPROVE -f body=probe
{"message":"Unprocessable Entity","errors":["Review Can not approve your own pull request"],"status":422}
```

If the flow depended on that event, and the branch required approvals, **every** pull request would be
permanently un-mergeable — the exact stranded pull request the engine exists to prevent. So the gate is the
recorded, read-back **review comment** of an independent reviewer: a single-line `PR-VERDICT` marker naming the
exact head, the verdict and a digest of the findings block. That is advisory and agent-enforced, not
platform-enforced, and the engine says so rather than implying otherwise.

`approval_mode=approve-event` exists for a repository that does have a distinct approver account; the engine
then attempts the event too, and refuses with `self_approval_impossible:<me>` when the authenticated identity is
an author.

### Can the author review their own pull request?

No, and the engine refuses it in two places rather than relying on the platform to catch it:

- `review --reviewer <the author>` ends `REFUSED reviewer_is_author:<name>` **before** anything is posted (for a
  comment review and for an event, and under `--dry-run` too). The output shows the comparison it made:
  `INDEPENDENCE: reviewer=<r> author=<a> (distinct)`. The author is read from the provider's view, so it is the
  pull request's real author and not an assumption about who is running the command.
- `merge` never counts a `PR-VERDICT` whose reviewer is the author toward the quorum. The excluded records are
  disclosed as `CONDITION: self_reviews_ignored=<n> (author=<a>)`, and a merge whose only PASS verdicts belong
  to the author is refused as `REFUSED review_not_independent:<author>` — a specific refusal, not a bare
  "quorum unmet".

Want to see what a review would post without posting it? `review --dry-run` prints the marker and body between
`DRY-RUN-PAYLOAD-BEGIN` and `DRY-RUN-PAYLOAD-END` and makes no write. Every refusal above still applies.

### The reviewer cannot be assigned / the reviewer request is refused. What now?

Depends on which case you are in, and the engine distinguishes them:

- **The platform refuses the request** → `BLOCKED approval_not_landed:<list>`. The refusal is REPORTED with the
  list that was refused; it is never replaced by another account silently and never dropped.
- **The reviewer list contains only the author** (so no independent platform reviewer is possible) →
  `BLOCKED approval_identity_absent` under the default `author_only_reviewer_policy=report-and-stop`. With
  `report-and-merge`, the engine instead posts a `PR-GO|v=0|head=…|no-reviewer-possible=1` note IN the pull
  request, reads it back, and merges when every other condition holds. Choosing that policy is an operator
  decision; the engine will not pretend a reviewer was assigned.

Note that a *comment* review is always possible where an *approval* is not: steps 4–5 of the task guide work in
both cases.

### My review was posted but the engine still says `review_not_landed`.

The engine does not believe the POST's exit status. After posting, it lists the pull request's reviews and looks
for one carrying your reviewer name AND the findings digest it computed itself. If that listing does not show
it, the review did not land — a token can be accepted enough to answer 201 while the record is not visible to
the listing call. Re-post; if it persists, check that you are reading the same repository the engine is.

### Can a reviewer reuse a verdict after the author pushes a fix?

No. The verdict names `HEAD:`, and `review` refuses a verdict whose head is not the pull request's current head
(`REVIEW_HEAD_MISMATCH`). The same holds at merge time: the head is re-read immediately before the merge and a
moved head voids every verdict (`head_moved`).

### Does one PASS verdict suffice?

Only if `review_fanout_min` is 1. It defaults to 2, and the quorum is counted from distinct reviewers carrying
a PASS for that exact head, **excluding the pull request's author** (see "Can the author review their own pull
request?"). Until it is met the run ends `BLOCKED review_quorum_unmet:<n>/<min>` — which is the normal end of
the first `review` call, not a failure.

## Repository shapes

### My repository only allows squash merges. What happens?

The flow refuses before it starts. Preflight asks the platform which merge methods it offers; with
`landing_form=merge-commit` and `allow_merge_commit=false` you get `CHECK P7 merge_method FAIL
allow_merge_commit=false` and `REASON: merge_method_not_allowed:merge-commit`, exit 3, nothing created.

That is deliberate: a squash or rebase replaces the reviewed commits with a new one, so the head the reviewers
signed is no longer in the landed history — §11.4.297(A.3)'s landing form is violated. And if a repository
somehow lands a squash anyway, the read-back catches it: the merge commit's second parent is not the reviewed
head, so the run ends `FAIL landing_form_unexpected:<mc>` **and keeps the branch** so the discrepancy can be
investigated rather than tidied away.

`landing_form=ff-only` is refused for the same family of reasons (`PROVIDER_UNIMPLEMENTED`/`merge_method_not_allowed`):
no measured provider offers a fast-forward merge through its API.

### What happens when the task branch is stale?

Two different situations, and only one is an error:

- **The branch exists, merged, and is still on the remote** → `REFUSED stale_branch:<branch>`, nothing
  created. The work already landed; the branch is a cleanup that must happen first.
- **The branch exists with its own unmerged commits** → it is REUSED (adopted), not refused, and `create`
  proceeds to adopt or open the pull request. A resumed run therefore never duplicates a branch.

Separately, if the BASE has moved past the branch, `merge` merges the base into the branch and then answers
`BLOCKED head_moved: the base was merged into the branch, so the reviewed head changed and must be reviewed
again`. A rebase would have avoided the extra review round but rewritten the reviewed history, so it is not
used — ever.

### Someone opened a second pull request for my task. And what about a draft?

Two open pull requests for one branch is `REFUSED duplicate_pr:<branch>`: the engine will not guess which one
is real. A draft pull request is `REFUSED pr_is_draft:<n>` — a draft cannot be merged, and the engine will not
silently undraft somebody's work. A pull request whose base is not the declared base is `base_mismatch:<n>`
(and, when the engine itself just created it, it closes its own pull request rather than leaving it wrong).

### Can it deliver a pull request whose head lives in a fork?

No. The engine pushes task branches into the base repository, so a head in somebody else's repository cannot be
the branch it pushed and cannot be verified by it: `fork_pr_unsupported:<owner>`. A provider that reports no
head owner makes the engine claim nothing (GitLab does not report it), and the check does not fire there.

## Concurrency, state and recovery

### Two agents ran `create` on the same task. What happened?

The second one exited **7 LOCKED** with `REASON: lock_held:<repo>:<task>`. The lock is a directory keyed on
(repository, task), taken before any mutation; `mkdir` decides the race atomically. A lock whose recorded pid is
provably dead (`kill -0` fails) is reaped and the acquisition retried once; a lock with an unreadable pid file
is treated as HELD, never stolen.

### Can I put the journal in the repository?

Only as an absolute path, and it should not be in the repository: the journal is run state, not source. A
RELATIVE journal directory is refused outright, because a location that depends on the caller's working
directory would scatter one task's history across several files. The default is
`$HOME/.local/state/helix-pr-delivery/<owner__repo>/`.

### The run died half way. Do I lose the pull request?

No — that is what the journal is for. Every state is written BEFORE the mutation it announces, so `status` and
`recover` can see what already exists. `recover` never re-creates a branch or a pull request that exists, and a
pull request the provider already reports as MERGED resumes at the read-back instead of re-proving merge
conditions (which would fail, because the base tip has moved past the head, and would report a completed
delivery as blocked).

### Why did merge answer `BLOCKED mirror_lag` after a successful merge?

Because the merge happened on the platform and §11.4.299 parity is not yet proven — the engine retires a branch
only after every declared upstream carries the merge commit. Run
`scripts/sync/push_all_upstreams.sh --repo . --apply` and then `recover`. The branch is kept on purpose: a
branch retired before parity would leave the work unreachable from a mirror with no local trace of what is
missing.

### `reap` lists my pull request as an orphan. Will it close it?

No. `reap` reports open task pull requests that have no live journal entry, and it never closes, merges or
modifies anything — closing somebody else's pull request is an operator decision, not an engine one.

## Behaviour people find surprising

### I passed two roadmap items and it refused before committing.

`REFUSED multi_task_reason_absent`. More than one `--roadmap-item` requires `--multi-task-reason`, so the
commit explains why one task carries two ids. Ids must also be plain ids: `roadmap_item_annotated:<id>` fires
on spaces, colons, parentheses or commas, which keeps the trailer machine-parseable.

### It says `no_changes_to_deliver`. I thought it would commit for me.

The engine delivers a change; it never invents one. But a RESUMED `create` is smarter than that: if the tree is
clean and the branch already carries commits the base lacks (or an open pull request already exists), it records
`committed no_new_commit=1` and continues — demanding an empty commit to open a pull request would be absurd.

### The provider returned an error on create, yet a pull request exists.

The engine re-lists the branch's pull requests before declaring failure (a create can fail after creating) and
ADOPTS the one it finds. That is why you may see `PR: <n> (created despite the reported error; adopted)` followed
by `RESULT: OK`.

### Why does `merge` re-run preflight when it says preflight is informational there?

Because the merge decision must not depend on a stale check. `merge` runs preflight for information only, then
decides on seven explicit conditions of its own (GO record for this head, quorum, base ancestry, mergeability
within the polling budget, a final head re-read, the landing-form proof after the merge, and parity before
retirement). A preflight that cannot be evaluated (for example mergeability unreadable while a pull request
exists) therefore cannot block a legitimate resume — and none of the seven conditions is skipped silently.

### `RESULT: OK` but the journal is not at `done`. Is it delivered?

No. `OK` means the step you asked for ran and was read back. Delivery is finished only at journal state `done`
(the task guide's step 7 lists the three independent checks). Anything short of that is unfinished work, and
`status` shows exactly which state it stopped at.

### Does this engine prove my change is correct?

No. It proves that a delivery happened and that its evidence was read back — the branch, the commit trailer, the
remote tip, the pull request's identity, the review's landing, the merge, the landing form, the parity, and the
retirement. Whether the change is CORRECT is §11.4.108 / §11.4.235 / the independent review; whether the review
itself was competent is §11.4.142 / §11.4.209. Claiming otherwise would be the bluff this engine exists to
prevent.

## Where these answers come from

| Answer area | File and symbol |
| --- | --- |
| preflight refusals, SKIP/NOTE/CANNOT-DETERMINE | `scripts/pr/lib/preflight.sh` — `pr_preflight_run`, `pr_pf_fail` |
| credential probe, provider resolution | `scripts/pr/lib/provider.sh` — `pr_cred_probe`, `pr_provider_resolve` |
| the 422 approval, the ruleset-404 fallback, the merge pin | `scripts/pr/lib/provider_github.sh` — `prv_github_merge`, `prv_github_rules` |
| review read-back, quorum, GO record, merge conditions, landing form, parity order | `scripts/pr/lib/steps.sh` — `pr_cmd_review`, `pr_cmd_merge`, `pr_readback_and_retire` |
| journal states, resume semantics | `scripts/pr/lib/journal.sh`, `scripts/pr/lib/steps.sh` — `pr_cmd_recover` |
| lock semantics | `scripts/pr/lib/lock.sh` — `pr_lock_acquire` |
| exit codes and the closed reason inventory | `scripts/pr/lib/common.sh` — `PR_EXIT_*`, `PR_REASONS`, `pr_finish` |
| the measured platform behaviour quoted above | comments in `provider_github.sh` / `provider_rest.sh`, recorded at the 2026-12-04 capability report |

## Last verified

2026-12-04 — read against `scripts/pr/` at the revision this page was written; the measured platform answers
quoted above are the source's own recorded measurements, not re-measured here.
