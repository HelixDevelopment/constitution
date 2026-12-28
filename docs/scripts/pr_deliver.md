# pr_deliver.sh — guide

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-04 |
| Last modified | 2026-12-28 |
| Status | active |

## Table of contents

- [Why](#why)
- [State machine](#state-machine)
- [Usage](#usage)
  - [The reviewer verdict file](#the-reviewer-verdict-file)
  - [The author ≠ reviewer invariant (§11.4.240 producer ≠ verifier)](#the-author-reviewer-invariant-114240-producer-verifier)
- [Exit codes (closed set)](#exit-codes-closed-set)
- [Refusal and blocking codes](#refusal-and-blocking-codes)
- [Why an APPROVE event is not the gate](#why-an-approve-event-is-not-the-gate)
- [Honest boundary (section 11.4.6)](#honest-boundary-section-1146)
- [Evidence](#evidence)

Engine: `scripts/pr/pr_deliver.sh`. Libraries: `scripts/pr/lib/{common,config,journal,lock,provider,provider_github,provider_rest,preflight,steps}.sh`.
Declaration it reads: `config/delivery.conf` (§11.4.297(A)). Operator guide: `docs/guides/pr_delivery_engine_guide.md`.
Reference manual: `docs/manuals/pr_delivery_engine_manual.md`. Task guide:
`docs/guides/pr_delivery_task_guide.md`. FAQ: `docs/faq/pr_delivery_faq.md`.
Tests: `scripts/pr/selftest.sh` (323 assertions) and `scripts/pr/selftest_mutations.sh` (11 mutants, 36 assertions).

## Why

§11.4.297 already described the policy: one task branch, one pull request per task id, an independent review,
a merge that keeps every reviewed commit reachable, a read-back, then retirement. What did not exist was an
**executable** form of it, and therefore no mechanical way to answer the operator's absolute constraint — that a
delivery flow may be used **only if the pull request can genuinely be created, reviewed AND merged**, because a
pull request left hanging is worse than no pull request at all.

This engine is that executable form. Three properties are load-bearing:

1. **A tool's exit status is never the proof.** Every step reads its effect back from the provider or from git.
2. **Preflight refuses before anything is created.** It proves, from the provider's own API, that a merge is
   reachable; if it cannot prove that, it exits with a closed reason and creates nothing.
3. **Every step is idempotent and resumable.** An interrupted run is adopted, never duplicated, and `recover`
   drives any state to a terminal one.

## State machine

```text
(no journal) → preflighted → branch_ready → committed → pushed → pr_opened
             → reviewed → go_posted → approval_recorded → merge_ready → merging
             → merged → parity_ok → cleaned → done
any state → refused | blocked | failed        (terminal for that run; `recover` resumes the work)
```

| Step | Subcommand | Reads back |
| --- | --- | --- |
| S0 preflight | `preflight` | repo reachability, credential, base branch, merge method, protection, drift, tree, mergeability |
| S1 branch | `create` | the task branch on the remote (`git ls-remote`), a merged-but-present branch is refused |
| S2 change | (outside the engine) | — |
| S3 commit | `create` | the `Roadmap-Item:` trailer parsed back from the new commit |
| S4 push | `create` | the remote tip equals the local head |
| S5 open | `create` | the pull request number, its head **and** its base, and that it is not a draft |
| S6 review | `review` | the review object listed by the provider, naming the exact head and the findings digest |
| S7/S8 approval | `review` | the reviewer request, or the author-only report, read back |
| S9 merge | `merge` | GO record, quorum, base ancestry, mergeability, head re-read, then `--match-head-commit` |
| S10 read-back | `merge` | `state=MERGED` and that the merge commit's **second parent is the reviewed head** |
| S11 parity | `merge` | `scripts/sync/verify_upstream_parity.sh` exit 0 (§11.4.299) |
| S12 retire | `merge` | the branch is absent from the remote |

## Usage

```text
pr_deliver.sh preflight [--task ID]
pr_deliver.sh create    --task ID [--slug S] [--message M] [--roadmap-item ID]... [--multi-task-reason R]
                        [--no-commit]
pr_deliver.sh review    --task ID --verdict-file F --reviewer NAME [--substrate S] [--no-post-go] [--dry-run]
pr_deliver.sh merge     --task ID [--no-cleanup] [--dry-run]
pr_deliver.sh status    [--task ID]
pr_deliver.sh recover   [--task ID] [--all]
pr_deliver.sh reap      [--age-hours N]
pr_deliver.sh config    [--audit]
pr_deliver.sh --help | --version
```

`create` runs `preflight` itself and refuses to continue without `READY`; there is no flag that skips it.

### The reviewer verdict file

`review` takes the reviewer's own artifact, so the reviewer cannot hand-wave the digest:

```text
VERDICT: PASS              # PASS | FAIL
HEAD: <40-hex sha>         # the head being reviewed; must equal the pull request's current head
REVIEWER: <name>           # the independent agent's identifier
SUBSTRATE: opus-xhigh      # the model + effort that ran, or `harness-unset` when the path cannot set/report it
FINDINGS: 0
---
src/a.sh:12: minor: an example finding      # optional; the digest is computed over these lines
```

The engine posts a **single-line** marker plus prose:

```text
PR-VERDICT|v=1|head=<sha>|verdict=PASS|reviewer=<name>|substrate=<s>|findings=<n>|digest=<sha256>
```

and the aggregate record, posted once per head:

```
PR-GO|v=1|head=<sha>|reviews=<n>|reviewers=<a,b>|substrate=<s>
```

Both are re-read from the provider before they are believed.

### The author ≠ reviewer invariant (§11.4.240 producer ≠ verifier)

The engine protects one invariant on two independent layers, because either layer alone can be defeated:

1. **`review` refuses a self-review before writing anything.** `--reviewer` is compared with the pull request's
author as the provider reports it (`author=` on the view; the acting identity when a provider reports nothing).
Equality is refused with `reviewer_is_author:<name>` — for a comment and for an event, and in `--dry-run` too —
because a platform refuses an author's own approving review (measured: GitHub `422`, see below) and a
self-review recorded as an independent verdict would be the self-certification the engine exists to stop.
The output states the comparison it made: `INDEPENDENCE: reviewer=<r> author=<a> (distinct)`.
2. **`merge` never counts a self-authored PASS toward the quorum.** A `PR-VERDICT` whose `reviewer=` equals the
author is counted separately and the count is disclosed (`CONDITION: self_reviews_ignored=<n> (author=<a>)`);
when the only PASS verdicts on record are the author's, the merge is refused with
`review_not_independent:<author>` rather than reported as merely short of quorum.

`--dry-run` on `review` prints the exact marker and body the provider would receive
(`DRY-RUN-PAYLOAD-BEGIN` … `DRY-RUN-PAYLOAD-END`), the call it would make, and posts nothing. It is a rehearsal
of the real decision: every refusal above still fires under `--dry-run`.

## Exit codes (closed set)

| Code | Word | Meaning |
| --- | --- | --- |
| 0 | `OK` / `READY` / `NO-OP` | the step ran and its effect was read back (or a NO-OP that needed no effect) |
| 1 | `FAIL` | the step ran and the provider or local git contradicted the requested outcome |
| 2 | `USAGE` | bad arguments, unknown subcommand |
| 3 | `REFUSED` | a precondition refused **before** anything was created |
| 4 | `BLOCKED` | cannot proceed now and nothing is broken; resumable with `recover` |
| 5 | `CANNOT-DETERMINE` | an instrument could not answer (offline, unreadable provider state) — never a pass |
| 6 | `CONFIG` | `config/delivery.conf` schema or closed-set violation |
| 7 | `LOCKED` | another run holds the per-repository+task lock |

Every run ends with `RESULT: <WORD>` on stdout, preceded by `REASON: <code>` whenever the outcome is not
success. A consumer may parse stdout alone.

## Refusal and blocking codes

`config_absent`, `config_malformed_line:<n>`, `config_unknown_key:<k>`, `config_duplicate:<k>`,
`config_missing:<k>`, `config_invalid_value:<k>`, `config_invalid_combination:approval_mode`,
`usage_no_subcommand`, `usage_unknown_subcommand`, `usage_missing_required:<opt>`, `usage_unknown_argument:<a>`,
`pr_tool_absent:<tool>`, `pr_tool_broken:<tool>`, `credentials_absent:<vars>`, `credentials_refused:<tried>`,
`credentials_no_merge_right:<repo>`, `provider_ambiguous:<detail>`, `unknown_forge:<host>`,
`provider_unimplemented:<p>`, `base_absent:<b>`, `base_not_declared:<b>`, `merge_method_not_allowed:<form>`,
`approvals_unobtainable:<n>>obtainable`, `status_checks_unrunnable:<ctx>`, `guard_claim_unproven`,
`task_already_in_flight:<branch>`, `stale_branch:<branch>`, `multi_branch_for_task:<id>`,
`task_branch_absent:<branch>`, `tree_not_quiescent:<detail>`, `tree_detached`, `no_changes_to_deliver`,
`roadmap_item_absent`, `roadmap_item_annotated:<id>`, `multi_task_reason_absent`,
`push_rejected:<branch>`, `push_readback_mismatch:<a>_vs_<b>`, `pr_create_failed:<text>`,
`precheck_receipt_absent:<head>`, `precheck_red:<result>`, `receipt_invalid:<why>`, `receipt_head_mismatch:<a>_vs_<b>`, `receipt_unreadable`,
`pr_create_unverified:head`, `pr_absent:<branch>`, `pr_not_adopted:<n>`, `pr_is_draft:<n>`,
`duplicate_pr:<branch>`, `base_mismatch:<n>`, `fork_pr_unsupported:<owner>`, `review_absent`,
`review_incomplete:verdict_file`, `review_failed:<reviewer>`, `review_head_mismatch:<a>_vs_<b>`,
`review_quorum_unmet:<n>/<min>`, `review_not_independent:<author>`, `reviewer_is_author:<name>`,
`review_digest_mismatch`, `review_not_landed:<reviewer>`, `review_timeout`,
`go_record_absent:<head>`, `go_record_head_mismatch`, `self_approval_impossible:<me>`,
`approval_identity_absent`, `approval_not_landed:<detail>`, `head_moved:<a>_to_<b>`,
`mergeability_unknown:waited_<n>s`, `pr_conflicts:<detail>`, `merge_rejected:<provider text>`,
`merge_not_confirmed:<detail>`, `landing_form_unexpected:<mc>`, `parity_incomplete`,
`mirror_lag:<detail>`, `unreachable_upstream:<detail>`, `lock_held:<repo>:<task>`,
`interrupted`, `state_unreadable:<detail>`, `state_unreachable:<detail>`, `already_landed`, `nothing_to_do:<detail>`.

A code that is not in this list is reported as `engine_reason_unlisted_<code>`, so an omission is visible
instead of silent (`tests/pr/test_pr_mutations.sh` M7 is the paired mutation for that).

## Why an APPROVE event is not the gate

With one identity, a platform refuses the author's own approval — measured on GitHub:

```console
$ gh api -X POST repos/O/R/pulls/N/reviews -f event=APPROVE -f body=probe
{"message":"Unprocessable Entity","errors":["Review Can not approve your own pull request"],"status":422}
```

Enabling required approvals in that state would make **every** pull request permanently un-mergeable — exactly
the stranded pull request this engine exists to prevent. So:

* `approval_mode=review-comment` (default): the recorded, read-back **review comment** of an independent
  reviewer agent is the approval the merge gate consumes. This is advisory and agent-enforced, **not**
  platform-enforced, and nothing here claims otherwise. The independence of that reviewer is enforced by the
  two layers described above (`reviewer_is_author` at `review`, the self-review exclusion at `merge`).
* `approval_mode=approve-event`: an APPROVE event is attempted, and only then; it requires `pr_approvers` naming
  an account distinct from `pr_assignees`, and the engine refuses with `self_approval_impossible:<me>` if the
  authenticated identity is the author. Config validation refuses the combination up front
  (`config_invalid_combination:approval_mode`).

## Honest boundary (section 11.4.6)

* The engine proves **that a delivery happened and that its evidence was read back**. It does not prove the
  change is correct: that stays §11.4.108 / §11.4.235.
* A platform that reports a merge commit gives the engine something to verify locally (second parent = reviewed
  head). A provider whose merge endpoint carries **no head pin** (Gitea) is verified by a re-read immediately
  before and after the call — a narrower guarantee, recorded rather than glossed over.
* `preflight` P11 answers `SKIP no_pull_request_yet` when no pull request exists: mergeability is computed by
  the platform only once there is one. That is a stated skip, never a pass.
* `review_timeout` is a **dispatch-layer** condition (§11.4.232(G)): the engine does not wait for a reviewer
  that never returns. If the reviewer's verdict file never arrives, `review` is simply not called, and
  `recover` reports the task as parked with its reason.
* The GitLab and Gitea **write** verbs are UNCONFIRMED-live: on this host `glab` is broken before it parses any
  argument, no Gitea CLI exists at all, and no merge request was ever merged on either. The hermetic suites
  prove how the adapters DECIDE on given answers; they never prove those APIs.
* Nothing in this engine closes a pull request it did not open, and `reap` never closes or merges anything.

## Evidence

`scripts/pr/selftest.sh` — 323 assertions, 0 failures (config 43, preflight 77, lifecycle 76, recovery 45,
edge cases 38, independence 44). `scripts/pr/selftest_mutations.sh` — 11 mutants across 36 assertions, 0 failures: every mutant
is killed.
The suites are fully hermetic: `gh`, `glab` and `curl` are replay shims driven by JSON scenarios and the
"provider" repository is a local bare repository reached through a `url.<path>.insteadOf` rewrite, so no socket
is opened and no account is used.
