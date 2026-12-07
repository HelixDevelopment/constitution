# Pull-request delivery engine — operator guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05 |
| Status | active |

## Table of contents

- [1. What this is for](#1-what-this-is-for)
- [2. The flow, end to end](#2-the-flow-end-to-end)
  - [Who does what](#who-does-what)
  - [2.1 The author ≠ reviewer invariant, and why it shapes the whole flow](#21-the-author-reviewer-invariant-and-why-it-shapes-the-whole-flow)
- [3. Enabling it for a consumer project](#3-enabling-it-for-a-consumer-project)
- [4. Wiring](#4-wiring)
  - [4.1 The commit/push entry point](#41-the-commitpush-entry-point)
  - [4.2 A periodic recovery action](#42-a-periodic-recovery-action)
  - [4.3 A pre-build gate](#43-a-pre-build-gate)
- [5. Exit codes](#5-exit-codes)
- [6. Recovering a stuck pull request](#6-recovering-a-stuck-pull-request)
- [7. Provider support](#7-provider-support)
- [8. What this engine deliberately does NOT do](#8-what-this-engine-deliberately-does-not-do)
- [9. UNCONFIRMED (stated, never guessed)](#9-unconfirmed-stated-never-guessed)
- [10. Evidence](#10-evidence)

Engine: `scripts/pr/pr_deliver.sh` (guide `docs/scripts/pr_deliver.md`). Declaration: `config/delivery.conf`
(§11.4.297(A)). Policy guide: `docs/guides/pr_delivery_landing_guide.md` (the manual steps this engine
executes). Tests: `scripts/pr/selftest.sh`, `scripts/pr/selftest_mutations.sh`.

## 1. What this is for

The operator's rule for this project and every project that incorporates the Constitution:

> All work merged to `main` — in this repo and in every project that incorporates the Constitution — must go
> through the pull-request mechanism: create PR → full review → approval → merge, with review, approval and
> merge performed by **independent fanned-out agents**.

and the constraint that governs it:

> The flow must be used **only if** we can genuinely create the PR, review it **and** merge it — we must
> **never** leave a PR hanging or stuck.

This engine implements both halves. The second half is why `preflight` exists and why it runs inside every
mutating step: **the flow does not start unless a merge is reachable.**

## 2. The flow, end to end

```
preflight → branch → commit → push → open PR
          → independent reviewer posts a verdict (per reviewer)
          → aggregate GO record
          → approval read back (or the author-only case reported)
          → merge (7 conditions, head pinned) → read the merged state back
          → verify the landing form → prove §11.4.299 parity → retire the branch → report
```

Each arrow is one subcommand. Each arrow **reads its effect back**; no step trusts a tool's exit status.

### Who does what

| Actor | Does | Must not be |
| --- | --- | --- |
| the delivering agent | `create`, and `merge` once the verdicts exist | the reviewer of its own work (§11.4.240/§11.4.249) |
| the independent reviewer agents (≥ `review_fanout_min`) | produce the verdict file, then `review --reviewer <name>` | the author |
| the conductor / loop | decide when to dispatch reviewers, and call `recover` | — |

`review` is a *posting* step: it takes a verdict the reviewer already produced and proves it landed. The
reviewer's own work (reading the diff, running gates) is §11.4.142 / §11.4.209 territory and is unchanged by
this engine.

### 2.1 The author ≠ reviewer invariant, and why it shapes the whole flow

A platform refuses an author's own approving review — measured on this host, GitHub answers
`422 "Review Can not approve your own pull request"`. So the honest flow is **not** "the author creates and
approves"; it is: the author creates, an independent reviewer posts the recorded verdict, and the **author**
merges only once the preflight proved the pull request mergeable. A design that assumes self-approval works
does not work at all — the trial returns 422 before anything else happens.

The engine therefore protects the invariant on two independent layers, because either alone can be defeated:

1. **`review` refuses a self-review before writing anything.** `--reviewer` is compared with the pull request's
author as the provider reports it, and equality is `reviewer_is_author:<name>` — for a comment and for an
event, and under `--dry-run` too. The step prints the comparison it made
(`INDEPENDENCE: reviewer=<r> author=<a> (distinct)`), so a user can see which identities were judged.
2. **`merge` never counts a self-authored PASS toward the quorum.** The count is taken over distinct reviewers
**excluding** the author, the excluded records are disclosed (`CONDITION: self_reviews_ignored=<n>`), and a
merge whose only PASS verdicts belong to the author is refused as `review_not_independent:<author>` — a
specific refusal, not a bare "quorum unmet".

`review --dry-run` shows the exact marker and body the provider would receive without posting it; it is a
rehearsal of the real decision, so every refusal above still fires under it.

The honest boundary carries here too: with a single identity on the host, this is **agent-enforced**, not
platform-enforced. The engine can prove which name was filed and refuse the author's own; it cannot prove that
the process behind a different name was a different agent (§11.4.240 is the structural rule; §11.4.297(G) is
the vocabulary that keeps a PROVISIONAL claim from reading as ENFORCED).

## 3. Enabling it for a consumer project

A consumer inherits `scripts/pr/` **by reference** (§11.4.28/§11.4.177) and supplies only data.

1. **Declare the delivery.** Read the engine's key set:

   ```console
   $ bash scripts/pr/pr_deliver.sh config --audit
   ```

   and put the keys into `config/delivery.conf` (this repository's file is a worked example). Required:
   `decision_id`, `decision_date`, `pr_repository`, `pr_reviewers`, plus `mode=pr`.

2. **Record the operator decision.** §11.4.297(A): `mode=pr` is only legal as a recorded decision. Put its id
   and date in `decision_id` / `decision_date`.

3. **Name a single-host remote.** `pr_remote` must be a remote with **exactly one push URL**. The engine
   refuses a multi-push-URL remote (`provider_ambiguous:pr_remote_<name>_has_N_push_urls`) because a task-branch
   push through it would land the branch on every mirror and widen retirement (§11.4.297(C)(4)).

4. **Prove it before you rely on it.**

   ```console
   $ bash scripts/pr/pr_deliver.sh preflight --task <ID>
   ```

   `RESULT: READY` or a closed refusal. Nothing is created by this command.

5. **Host → provider is data**, not code: `config/forge/hosts.tsv` (reused from the release tool). A host with
   no row is `unknown_forge`, never a guess.

## 4. Wiring

### 4.1 The commit/push entry point

The engine is designed to be the **commit + push** step of a delivery, so a wrapper can delegate to it. Put the
call where the wrapper would otherwise `git add` / `git commit` / `git push`:

```bash
# in the project's commit/push wrapper, after the change is ready and BEFORE any push of `main`
TASK_ID="<the workable item id for this change>"
if [ "$(sed -n 's/^mode=//p' config/delivery.conf | head -1)" = "pr" ]; then
    bash scripts/pr/pr_deliver.sh create --task "$TASK_ID" --roadmap-item "$TASK_ID" \
         --message "<one-line summary>"
    # exit status 0 OK · 3 REFUSED (nothing was created) · 4 BLOCKED · 7 LOCKED (another run owns it)
else
    git add -A && git commit -m "<summary>" && git push
fi
```

The wrapper must **not** push `main` on the `create` path: the promoted merge moves `main` on the provider, and
the §11.4.299 mirror push happens in `merge` (S11) through `scripts/sync/push_all_upstreams.sh`.

Then the reviewer fan-out, once per reviewer:

```bash
for reviewer in reviewer-a reviewer-b; do
    # the reviewer agent writes $verdict_file: VERDICT/HEAD/REVIEWER/SUBSTRATE/FINDINGS/--- /findings
    bash scripts/pr/pr_deliver.sh review --task "$TASK_ID" \
         --verdict-file "$verdict_file" --reviewer "$reviewer" --substrate opus-xhigh
done
```

and finally the merge:

```bash
bash scripts/pr/pr_deliver.sh merge --task "$TASK_ID"
```

### 4.2 A periodic recovery action

`recover` is what makes "never stuck" true over time: it adopts an interrupted run and drives it forward. Wire
it as a scheduled action (cron, systemd timer, or the project's scheduler skill):

```bash
# every 30 minutes: finish anything an interrupted or crashed run left open
0,30 * * * *  cd /path/to/repo && \
  bash scripts/pr/pr_deliver.sh recover --all >>"$HOME/.local/state/helix-pr-delivery/recover.log" 2>&1
```

and a weekly orphan report (it **reports**, it never closes anything):

```bash
0 8 * * 1  cd /path/to/repo && bash scripts/pr/pr_deliver.sh reap --age-hours 24
```

Both are safe to run while somebody else works: the per-repository+task lock makes a second run exit `7`
(`LOCKED`) instead of interleaving, and a lock left by a dead process is reaped on liveness (`kill -0`), never
on age.

### 4.3 A pre-build gate

```bash
bash scripts/pr/selftest.sh            # 323 assertions, hermetic
bash scripts/pr/selftest_mutations.sh  # 24 mutants, each must be killed
```

## 5. Exit codes

| Code | Word | What to do |
| --- | --- | --- |
| 0 | `OK` / `READY` / `NO-OP` | nothing; the effect was read back |
| 1 | `FAIL` | read `REASON:`: the provider or git contradicted the request. Fix the cause, then `recover` |
| 2 | `USAGE` | fix the arguments |
| 3 | `REFUSED` | a precondition said no **before anything was created**; nothing to clean up. Fix the condition |
| 4 | `BLOCKED` | nothing is broken; something is owed (a review, a policy, parity, mergeability). `recover` finishes it |
| 5 | `CANNOT-DETERMINE` | an instrument could not answer — offline, unreadable state. **Never** treat as a pass; retry or investigate |
| 6 | `CONFIG` | the declaration is wrong; `config --audit` shows every key and its closed set |
| 7 | `LOCKED` | another run owns this repository+task; wait or find it with `status` |

Every code and every `REASON:` value is listed in `docs/scripts/pr_deliver.md`.

## 6. Recovering a stuck pull request

`recover` reads the journal and the provider state and continues from wherever the run stopped. The matrix:

| What you see | State in the journal | What `recover` does |
| --- | --- | --- |
| a branch on the remote, no pull request | `pushed` or earlier | reports "create resumes it"; run `create` (adopts the branch, opens **one** pull request) |
| a pull request, no review | `pr_opened` | reports the task as parked; the reviewer fan-out must run |
| reviews done, no GO | `reviewed` | posts the GO when the quorum is met, then merges |
| merged on the provider, branch still present | `merge_called` / `merged` | verifies the landing form, proves parity, retires the branch |
| `RESULT: BLOCKED REASON: mirror_lag:…` | `merged` | the merge happened but the mirrors do not carry it: run `scripts/sync/push_all_upstreams.sh --repo . --apply`, then `recover` |
| `RESULT: BLOCKED REASON: head_moved` | `merge_ready` | the reviewed head is gone: re-review the new head, then merge |
| `RESULT: BLOCKED REASON: pr_conflicts` | — | the base moved: merge `main` into the task branch (**never rebase**), push, re-review, merge |
| `RESULT: FAIL REASON: landing_form_unexpected` | `failed` | the platform landed a squash/rebase: the branch is **kept** on purpose; investigate, do not tidy away |
| `RESULT: LOCKED` | — | another run owns the task; find it (`status`) before doing anything |

Two things `recover` will never do: re-create a branch or pull request that already exists, and close a pull
request it did not open. A pull request with no live journal older than the declared window is reported by
`reap` as an orphan and left for a human decision.

## 7. Provider support

| Provider | Read | Write (create/merge/delete) | Status |
| --- | --- | --- | --- |
| GitHub | `gh api` / `gh pr` | `gh pr create`, `gh pr merge --merge --match-head-commit`, `gh api -X DELETE` | **measured on this host**: create, merge and branch-delete all proved; an author APPROVE answers 422 by platform policy |
| GitLab | REST (`curl` + `GITLAB_TOKEN`) | REST: `POST /merge_requests`, `PUT .../merge` with `sha=` | REST only — `glab` is broken on this host before it parses an argument. The merge **write** is UNCONFIRMED-live (no MR was ever merged here) |
| Gitea / Forgejo | REST | REST | reads proved on the host (repo, permissions, branch protection); the **write** verbs are UNCONFIRMED-live |
| gitflic / gitverse | — | — | refused as `provider_unimplemented` (the API shape is undiscovered; nothing is guessed) |

The GitLab merge carries a head pin (`sha=`), the same guarantee as GitHub's `--match-head-commit`. Gitea's
merge endpoint carries **none**, so the engine re-reads the head immediately before the call and re-verifies
after it — a narrower guarantee, recorded rather than glossed over.

## 8. What this engine deliberately does NOT do

* **It does not replace the independent review.** `review` posts and verifies the reviewer's verdict; the
  reviewer's reading of the diff is §11.4.142 / §11.4.209 and stays where it is.
* **It does not claim a platform approval.** With one identity an APPROVE event is refused by the platform. The
  gate is the recorded, read-back review comment, and that is stated everywhere rather than implied otherwise.
* **It does not force-push, rebase or rewrite history.** Ever. A rebase would lose the reviewed head.
* **It does not push `main`.** The provider's merge moves it; the mirror push is §11.4.299's tool.
* **It does not merge without a verdict read back for the exact head being merged.**
* **It does not close somebody else's pull request**, and `reap` never acts.
* **It does not decide that a change is correct.** It delivers a change the review has already approved.
* **It does not run without a lock.** Two deliveries of one task cannot interleave.
* **It does not silently skip a check.** A check that cannot be evaluated is `SKIP <closed reason>` or
  `CANNOT-DETERMINE`, and neither is a pass.

## 9. UNCONFIRMED (stated, never guessed)

1. **GitLab merge request merge** — never executed against the live service (no MR existed). Capability is
   inferred from `access_level 50` vs the required `40`, `approvals_before_merge: 0` and
   `remove_source_branch_after_merge: true`.
2. **Gitea pull-request write verbs** — repo, permission and branch-protection reads answer, but no pull
   request was created or merged.
3. **Whether the host can produce a distinct approver identity** — no second GitHub account and no GitHub App
   was found; until one exists, `approval_mode=approve-event` is unusable and `review-comment` is the gate.
4. **gitflic.ru / gitverse.ru API shapes** — every probed path answered 404 / a validation error. They are
   refused as unimplemented rather than guessed at.
5. **The reviewer fan-out substrate** — the engine records `substrate` verbatim; on a dispatch path that cannot
   set or report effort it records `harness-unset` and never claims `xhigh` (§11.4.231(F.2)).
6. **Live end-to-end acceptance** — the hermetic suites prove the decision logic; a single operator-gated live
   run on a throwaway repository (captured `gh` transcripts, PR URL, merge commit, parity table) is still owed,
   and until it exists the engine is `PROVISIONAL` in §11.4.297(G) terms.

## 10. Evidence

```console
$ bash scripts/pr/selftest.sh --quiet
suite config       43 passed, 0 failed
suite preflight    77 passed, 0 failed
suite lifecycle    76 passed, 0 failed
suite recovery     45 passed, 0 failed
suite edge_cases   38 passed, 0 failed
suite independence 44 passed, 0 failed
TOTAL: 323 passed, 0 failed
RESULT: PASS

$ bash scripts/pr/selftest_mutations.sh --quiet
test_pr_mutations: 36 passed, 0 failed
RESULT: PASS (every mutant was killed)
```
