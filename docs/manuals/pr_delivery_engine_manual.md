# Pull-request delivery engine manual — contract, phases, exit codes, reason codes, configuration

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-29 |
| Status | active |

## Table of contents

- [1. What this manual is](#1-what-this-manual-is)
- [2. The output contract](#2-the-output-contract)
- [3. Exit codes (closed set)](#3-exit-codes-closed-set)
- [4. Phases (the closed state machine)](#4-phases-the-closed-state-machine)
- [5. Configuration reference](#5-configuration-reference)
  - [5.1 Keys](#51-keys)
  - [5.2 Validation a declaration must survive](#52-validation-a-declaration-must-survive)
- [6. Reason codes (closed inventory)](#6-reason-codes-closed-inventory)
- [7. Provider support](#7-provider-support)
- [8. Testing and evidence](#8-testing-and-evidence)
- [9. Known gaps (stated, not hidden)](#9-known-gaps-stated-not-hidden)
- [10. Honest boundary (§11.4.6)](#10-honest-boundary-1146)

| Field | Value |
| --- | --- |
| Subject | `scripts/pr/` — the executable form of §11.4.297 (one task branch, one pull request per task id) |
| Companion task guide | [`docs/guides/pr_delivery_task_guide.md`](../guides/pr_delivery_task_guide.md) |
| Companion FAQ | [`docs/faq/pr_delivery_faq.md`](../faq/pr_delivery_faq.md) |
| Operator guide | [`docs/guides/pr_delivery_engine_guide.md`](../guides/pr_delivery_engine_guide.md) (wiring, recovery) |
| Policy steps | [`docs/guides/pr_delivery_landing_guide.md`](../guides/pr_delivery_landing_guide.md) |
| Script guides | [`pr_deliver.md`](../scripts/pr_deliver.md), [`steps.md`](../scripts/steps.md), [`preflight.md`](../scripts/preflight.md), [`provider.md`](../scripts/provider.md), [`journal.md`](../scripts/journal.md), [`lock.md`](../scripts/lock.md) |
| Authority | §11.4.297 / §11.4.288 / §11.4.299 govern the flow; this manual documents the implementation and adds no anchor |
| Scope | Universal (§11.4.17): no account name, no host path, no project literal — the consumer supplies every value as data |

## 1. What this manual is

The reference for the engine: what it promises, the phases it runs, every exit code and reason code it can
emit, and every configuration key it reads. Read this when you need to know **what a specific code or key
means**. Use the task guide to perform a delivery, and the FAQ when something behaved unexpectedly.

The engine's three load-bearing properties, which everything below follows from:

1. **A tool's exit status is never the proof.** Every step reads its effect back from the provider or from git.
2. **Preflight refuses before anything is created.** It proves a merge is reachable, or creates nothing.
3. **Every step is idempotent and resumable.** An interrupted run is adopted, never duplicated.

## 2. The output contract

One run prints human-readable detail lines and three machine-readable ones on **stdout** (diagnostics go to
stderr):

```text
RESULT: <WORD>          # OK | READY | NO-OP | FAIL | REFUSED | BLOCKED | CANNOT-DETERMINE | LOCKED
REASON: <code>[:<detail>]   # present whenever RESULT is not a success word
STATE: <journal state>  # after a step that advanced the journal
```

A consumer may parse stdout alone. Additional line shapes, all stable:

| Line | Emitted by | Meaning |
| --- | --- | --- |
| `CHECK <id> <name> <verdict> <detail>` | `preflight` | one preflight check; verdict is `PASS`, `NOTE`, `SKIP <reason>`, `FAIL` or `CANNOT-DETERMINE` |
| `BRANCH:` / `COMMIT:` / `PUSH:` / `PR:` | `create` | the effect each step read back |
| `REVIEW:` / `REVIEWS:` / `APPROVAL:` / `GO:` | `review` | the verdict read back, the quorum, the approval record, the aggregate GO |
| `PR:` / `CONDITION:` / `MERGED:` / `LANDING:` / `PARITY:` / `CLEANUP:` | `merge` | each merge condition and each read-back |
| `TASK:` / `JOURNAL:` / `JOURNAL-PR:` / `JOURNAL-HEAD:` / `PROVIDER:` | `status` | journal and provider side by side |
| `RECOVER:` / `RECOVER-REASON:` | `recover` | per-task resume decision and the parked reason |

Every line passes through `pr_redact` (`lib/common.sh`), which replaces any known credential VALUE with `***`.
A value shorter than 6 characters is not redacted by value — and the engine never prints one in the first
place.

## 3. Exit codes (closed set)

| Code | Word | Meaning | What to do |
| --- | --- | --- | --- |
| 0 | `OK` / `READY` / `NO-OP` | the step ran and its effect was read back | nothing |
| 1 | `FAIL` | the step ran and the provider or local git contradicted the request | read `REASON:`, fix the cause, `recover` |
| 2 | `USAGE` | bad arguments, unknown subcommand | fix the arguments |
| 3 | `REFUSED` | a precondition refused **before** anything was created | fix the condition; nothing to clean up |
| 4 | `BLOCKED` | cannot proceed now and nothing is broken | `recover` finishes it once the owed act happens |
| 5 | `CANNOT-DETERMINE` | an instrument could not answer (offline, unreadable state) | **never** treat as a pass; retry or investigate |
| 6 | `CONFIG` | `config/delivery.conf` schema or closed-set violation | `pr_deliver.sh config --audit` |
| 7 | `LOCKED` | another run holds the per-repository+task lock | find it (`status`), then retry |

## 4. Phases (the closed state machine)

Each phase names its subcommand, what it mutates, and what it reads back. The journal state after each phase is
in brackets.

| Phase | Subcommand | Mutates | Reads back | Blocking codes |
| --- | --- | --- | --- | --- |
| **S0 preflight** | `preflight` (and inside every mutating step) | nothing | — | the `REASON` of the first failing check (§6) |
| **S1 branch** [`branch_ready`] | `create` | a local/remote task branch | the branch on the remote; a merged-but-present branch is refused | `stale_branch`, `push_rejected:…` |
| **S2 change** | (outside the engine) | the working tree | — | — |
| **S3 commit** [`committed`] | `create` | one commit with the `Roadmap-Item:` trailer | the trailer parsed back out of the message | `no_changes_to_deliver`, `roadmap_item_absent`, `roadmap_item_annotated`, `multi_task_reason_absent` |
| **S4 push** [`pushed`] | `create` | the task branch on `pr_remote` | the remote tip equals the local head | `push_rejected`, `push_readback_mismatch` |
| **S5 open** [`pr_opened`] | `create` | a pull request (idempotent: adopt, never duplicate) | number, head, base, draft flag | `pr_create_failed`, `pr_create_unverified`, `base_mismatch`, `pr_is_draft`, `duplicate_pr` |
| **S6 review** [`reviewed`] | `review` | one review comment carrying the `PR-VERDICT` marker | the review object the provider lists, with the head and findings digest | `pr_absent`, `review_incomplete`, `review_head_mismatch`, `review_not_landed`, `review_failed` |
| **S7 approval** [`approval_recorded`] | `review` | a reviewer request, or the "no reviewer possible" note | which of the two the provider shows | `approval_identity_absent`, `approval_not_landed`, `self_approval_impossible` |
| **S8 GO** [`go_posted`] | `review` | one aggregate `PR-GO` comment per head | the aggregate record, plus the quorum count | `review_quorum_unmet`, `go_record_absent` |
| **S9 merge** [`merge_ready` → `merging`] | `merge` | the merge, head-pinned where the provider supports it | mergeability, base ancestry, a final head re-read | `go_record_absent`, `review_quorum_unmet`, `pr_conflicts`, `mergeability_unknown`, `head_moved`, `merge_rejected`, `fork_pr_unsupported`, `pr_is_draft` |
| **S10 read-back** [`merged`] | `merge` | nothing | `state=MERGED` and the merge commit's second parent equals the reviewed head | `merge_not_confirmed`, `landing_form_unexpected` |
| **S11 parity** [`parity_ok`] | `merge` | nothing | `scripts/sync/verify_upstream_parity.sh` (exit 0) | `mirror_lag`, `unreachable_upstream` |
| **S12 retire** [`cleaned` → `done`] | `merge` | deletion of the task branch | the branch is absent from the remote | `merge_not_confirmed:branch_*` |

Terminal-for-this-run states: `refused`, `blocked`, `failed`. `recover` resumes the work from any of them.

## 5. Configuration reference

The declaration is `config/delivery.conf` (override: `PR_DELIVERY_CONF`). Format: `key=value`, one per line,
`#` starts a comment. **Unknown keys, duplicate keys, malformed lines, missing required keys and values outside
a closed set are all refused** (exit 6, see §6).

### 5.1 Keys

`R` required · `S:<a|b>` closed set · `I` positive integer · `N` non-negative integer · `L` comma list ·
`T` free text · `B` `on|off` · `M` `none` or a positive integer.

| Key | Type | Default | Who reads it |
| --- | --- | --- | --- |
| `decision_id` | R | — | engine (`config`, preflight P2, PR body) |
| `decision_date` | R | — | preflight P2 (must be `YYYY-MM-DD`) |
| `pr_repository` | R | — | engine (slug for every provider call, lock key) |
| `mode` | `S:direct / pr` | `direct` | engine (every subcommand: a `direct` project gets `NO-OP` / `SKIP mode_direct`) |
| `base` | T | `main` | engine (validated as a branch name) |
| `pr_remote` | T | *(empty)* | engine (single-host remote; see `provider.md`) |
| `branch_prefix` | T | `task` | engine (`<prefix>/<task>-<slug>`) |
| `pr_reviewers` | L | *(empty)* | engine (required when `mode=pr`; the reviewer request and the quorum notice) |
| `pr_assignees` | T | *(empty)* | engine (the author-identity comparison for self-approval) |
| `pr_approvers` | T | *(empty)* | engine + config validation (`approval_mode=approve-event`) |
| `landing_form` | `S:ff-only / merge-commit` | `merge-commit` | engine; `ff-only` is refused (`merge_method_not_allowed`) |
| `merge_window_hours` | M | `24` | engine (`reap` default age) |
| `author_only_reviewer_policy` | `S:report-and-merge / report-and-stop` | `report-and-stop` | engine (S7) |
| `direct_push_guard` | `S:off / expected / enforced` | `off` | preflight P12 (reported, never claimed as installed) |
| `review_fanout_min` | I (≤8) | `2` | engine (S6 quorum, and again at S9) |
| `review_substrate` | `S:opus-xhigh / sonnet-fallback / harness-unset` | `opus-xhigh` | engine (recorded in the markers) |
| `approval_mode` | `S:review-comment / approve-event` | `review-comment` | engine (S6/S7); `approve-event` needs a distinct approver |
| `mergeable_poll_budget_s` | N | `90` | engine (S9 mergeability poll) |
| `delivery_journal_dir` | T | *(empty → `$HOME/.local/state/helix-pr-delivery/<slug>`)* | engine (`journal.md`) |
| `parity_before_retire` | B | `on` | engine (S11) |
| `precheck_required` | B | `on` | engine (review step): the engine runs the mechanical pre-review check itself for the base and the head and needs it GREEN, see `docs/guides/precheck_receipt_guide.md` |
| `precheck_size_target` | N | `1500` | engine (review step): the size limit passed to the precheck; a per-PR exception is `config/precheck_size_exceptions.tsv` |
| `precheck_receipt_dir` | T | *(empty → `<git common dir>/precheck-receipts`)* | engine (review step) |
| `required_checks_assume_run` | B | `off` | preflight P8 (the operator's recorded assumption that required checks run) |
| `pr_provider` | `S:github / gitlab / gitea / (empty)` | *(empty)* | engine (must agree with `config/forge/hosts.tsv`) |
| `decision_id_round2`, `protected_branches`, `shared_single_files`, `tool_written_paths`, `evidence_dir`, `go_record_location`, `merger`, `own_repositories` | T / S | see `pr_deliver.sh config --audit` | **policy tooling and gates**, not the state machine: `scripts/gates/cm_pr_delivery_account_name_free.sh`, `scripts/gates/cm_pr_delivery_anchor_wired.sh` |
| `preflight_max_age_minutes`, `skip_reason_allowlist` | N / T | `0` / *(empty)* | **nothing today** — declared, validated, and read by no consumer (a recorded gap, §9) |

### 5.2 Validation a declaration must survive

- `mode=pr` requires a non-empty `pr_reviewers`.
- `pr_repository` must be exactly `owner/repo`; `base` must be a legal branch name; `branch_prefix` must be one
  path component.
- `approval_mode=approve-event` requires `pr_approvers` with **at least one account distinct from
  `pr_assignees`** (`config_invalid_combination:approval_mode`), because the platform refuses an author's own
  approval.
- `review_fanout_min` above 8 is refused.

## 6. Reason codes (closed inventory)

A code outside this list is reported as `engine_reason_unlisted_<code>`, so an omission is visible instead of
silent. The paired mutation M7 asserts exactly that.

| Group | Codes |
| --- | --- |
| configuration | `config_absent`, `config_malformed_line:<n>`, `config_unknown_key:<k>`, `config_duplicate:<k>`, `config_missing:<k>`, `config_invalid_value:<k>`, `config_invalid_combination:approval_mode`, `config_no_effect` |
| usage | `usage_no_subcommand`, `usage_unknown_subcommand:<s>`, `usage_missing_required:<opt>`, `usage_unknown_argument:<a>` |
| tooling and credentials | `pr_tool_absent:<tool>`, `pr_tool_broken:<tool>`, `credentials_absent:<vars>`, `credentials_refused:<tried>`, `credentials_no_merge_right:<repo>` |
| provider | `provider_ambiguous:<detail>`, `unknown_forge:<host>`, `provider_unimplemented:<p>`, `base_absent:<b>`, `base_not_declared:<b>`, `merge_method_not_allowed:<form>`, `approvals_unobtainable:<n>>obtainable`, `status_checks_unrunnable:<ctx>`, `guard_claim_unproven` |
| task and tree | `task_already_in_flight:<b>`, `stale_branch:<b>`, `multi_branch_for_task:<id>`, `task_branch_absent:<b>`, `tree_not_quiescent:<d>`, `tree_detached`, `no_changes_to_deliver` |
| commit and push | `roadmap_item_absent`, `roadmap_item_annotated:<id>`, `multi_task_reason_absent`, `push_rejected:<b>`, `push_readback_mismatch:<a>_vs_<b>` |
| pull request | `pr_create_failed:<text>`, `pr_create_unverified:head`, `pr_absent:<b>`, `pr_not_adopted:<n>`, `pr_is_draft:<n>`, `duplicate_pr:<b>`, `base_mismatch:<n>`, `fork_pr_unsupported:<owner>` |
| review | `review_absent`, `review_incomplete:verdict_file`, `review_failed:<r>`, `review_head_mismatch:<a>_vs_<b>`, `review_quorum_unmet:<n>/<min>`, `review_not_independent:<author>`, `reviewer_is_author:<name>`, `review_digest_mismatch`, `review_not_landed:<r>`, `review_timeout`, `review_fanout_below_min` |
| approval and GO | `go_record_absent:<head>`, `go_record_head_mismatch`, `self_approval_impossible:<me>`, `approval_identity_absent`, `approval_not_landed:<detail>` |
| merge and landing | `head_moved:<a>_to_<b>`, `mergeability_unknown:waited_<n>s`, `pr_conflicts:<detail>`, `merge_rejected:<text>`, `merge_not_confirmed:<detail>`, `landing_form_unexpected:<mc>` |
| parity and retirement | `parity_incomplete`, `mirror_lag:<detail>`, `unreachable_upstream:<detail>` |
| run state | `lock_held:<repo>:<task>`, `interrupted`, `state_unreadable:<detail>`, `state_unreachable:<detail>`, `already_landed`, `nothing_to_do:<detail>` |

## 7. Provider support

| Provider | Client | Create / merge / delete | Status |
| --- | --- | --- | --- |
| GitHub | `gh` | `gh pr create`, `gh pr merge --merge --match-head-commit`, git-refs DELETE | **measured on this host** end to end; an author APPROVE answers 422 |
| GitLab | REST (`curl`+`jq`) | `POST /merge_requests`, `PUT …/merge` with `sha=` | reads proved; the **merge write is UNCONFIRMED-live** (no MR was ever merged here) |
| Gitea / Forgejo | REST | `POST /pulls/{n}/merge` (**no head pin**) | reads proved; the **write verbs are UNCONFIRMED-live** |
| gitflic / gitverse | — | — | refused as `provider_unimplemented`; nothing is guessed |

## 8. Testing and evidence

Both suites are hermetic: `gh`, `glab` and `curl` are replay shims over JSON scenarios and the "provider
repository" is a local bare repository reached through a `url.<path>.insteadOf` rewrite, so no socket is opened
and no account is used. Measured at this revision:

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

## 9. Known gaps (stated, not hidden)

1. **`preflight_max_age_minutes` and `skip_reason_allowlist` are declared and validated but read by no
   consumer.** A key that gates nothing is a promise the code does not keep; treat both as reserved.
2. **The header comment of `config/delivery.conf` still says no delivery tool reads it.** That comment predates
   the engine; the engine does read the file. The comment is left untouched here (it is the operator's
   declaration) and this line records the contradiction.
3. **GitLab and Gitea write verbs are UNCONFIRMED-live** (§7).
4. **Live end-to-end acceptance is owed**: a single operator-gated run on a throwaway repository, with captured
   `gh` transcripts, the pull request URL, the merge commit and the parity table. Until it exists the engine is
   `PROVISIONAL` in §11.4.297(G) terms.
5. **`docs/scripts/common.md` and `docs/scripts/config.md` are credited by the §11.4.18 ratchet for
   `scripts/pr/lib/common.sh` and `scripts/pr/lib/config.sh` by basename**, although those guides document the
   Forge tool and the `issue_sync` Python config. Both guides now carry a section for the engine's file; the
   name collision itself is the ratchet's, and is reported rather than renamed away.

## 10. Honest boundary (§11.4.6)

The engine proves **that a delivery happened and that its evidence was read back**. It does not prove the
change is correct — that stays §11.4.108 / §11.4.235 — and it does not replace the independent review, which is
§11.4.142 / §11.4.209 work the reviewer performs before the verdict file exists.
