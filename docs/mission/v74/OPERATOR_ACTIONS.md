# v74 — Operator actions required: the four tag-bar items that no agent may complete

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T17:11:39Z |
| Status | active |
| Scope | `CON-498`, `CON-574`, `CON-624`, `CON-645` — the four of the 34 v74 tag-bar items that `SCOPE_DECISION.md` §5 records as needing an operator act |
| Anchor | §11.4.21 (Operator-blocked: what / why-exhausted / unblock-condition / who), §11.4.66 (a recorded operator decision), §11.4.197 (a started requirement never evaporates) |
| Cross-reference | `docs/findings/queue_t005_con_574_con_624.md` — an independent queue pass over `CON-574` and `CON-624` at the same revision; its measurements corroborate and extend §2 and §3 below, and it corrected the id drift in `docs/operator_decisions/2026-11-12_relayed_decisions.md` decision 7 |

## Table of contents

- [0. How to use this document](#0-how-to-use-this-document)
- [1. CON-498 — confirm the recorded author-only reviewer answer](#1-con-498--confirm-the-recorded-author-only-reviewer-answer)
- [2. CON-574 — rotate the reported credentials in 27 own-org repositories](#2-con-574--rotate-the-reported-credentials-in-27-own-org-repositories)
- [3. CON-624 — merge or close pull requests 48 and 49](#3-con-624--merge-or-close-pull-requests-48-and-49)
- [4. CON-645 — arm the §11.4.210 operator-request capture ledger](#4-con-645--arm-the-114210-operator-request-capture-ledger)
- [5. Summary: one line per item](#5-summary-one-line-per-item)
- [6. What this document does not do](#6-what-this-document-does-not-do)
- [7. Evidence and method](#7-evidence-and-method)

## 0. How to use this document

Each section states, for one item:

1. **The action** — the one operator act that unblocks it, in the item's own terms.
2. **The verbatim command** to run, in a fenced block, copy-pasteable from the repository root.
3. **The observable result** that proves it worked — the exact output or file state to expect.

Nothing here changes an item's `Status` to a closed value. Each item is `Operator-blocked`
in `docs/workable_items.db` with its §11.4.21 details recorded in the
`operator_block_details` table (`workable_items block`, the sanctioned single writer).
An agent may not perform, assume or self-confirm any of these four acts: they are the
operator's under §11.4.66, §11.4.10 or §11.4.287 as cited per item.

**Current state measured 2026-12-07 at `HEAD` `0a4c2a2a`.** Every "now" statement below
was read at that revision, not recalled.

## 1. CON-498 — confirm the recorded author-only reviewer answer

**Item:** `CON-498` · Task · High · Status `In progress` · v74 tag bar
**Why it is blocked on you:** the item asks a question only you may answer — the
recorded 2026-11-16 answer reached this repository **relayed through the conductor and
paraphrased** (the item's own wording: "paraphrased by the conductor, not verbatim").
An agent may not promote a relayed paraphrase to a confirmed decision.

**Already done on your behalf, and verified now.** The answer you gave on 2026-11-16 was
option **(b) amend §11.4.297**, and both halves have landed:

- `config/delivery.conf` records the decision and the policy:
  `decision_id=OPD-2026-11-16-PR-DELIVERY` and
  `author_only_reviewer_policy=report-and-merge`.
- `Constitution.md` §11.4.297 clause **(D)(6)** is present: it names the author-only
  reviewer list as a declared case and relaxes exactly one merge condition, `(C)(2)(c)`.

**The action.** Confirm that the recorded answer stands. One of:

- **[A] confirm** (b) is final → the item closes once its independent §11.4.209 review of
  the amendment is recorded (agent work, not yours);
- **[B] revert** to (a): keep the consumer departure in `config/delivery.conf` and
  withdraw the anchor amendment;
- **[C] switch** to (c): add a second reviewer account so §11.4.297(D)(2) is met the
  ordinary way.

**Verbatim command — verify the current recorded state before you decide:**

```bash
cd /home/milosvasic/Projects/constitution
grep -n 'author_only_reviewer_policy\|^decision_id=' config/delivery.conf
grep -c 'AUTHOR-ONLY REVIEWER LIST (amendment of 2026-11-16)' Constitution.md
grep -c 'author_only_reviewer_policy' config/delivery.conf
```

**Observable result that proves the answer is recorded (the first block prints four
matching lines — two of them prose comments carrying the same key, which is why the last
count is `4` and not `2`; the second block prints `1`):**

```
24:#       declared case of §11.4.297(D)(6) (author_only_reviewer_policy below), no longer a consumer departure.
37:#        keep author_only_reviewer_policy=report-and-merge. Operator mandate, verbatim:
40:#        own_repositories, author_only_reviewer_policy and go_record_location are allow-listed as known
44:decision_id=OPD-2026-11-16-PR-DELIVERY
75:author_only_reviewer_policy=report-and-merge
```

```
1
4
```

**Observable result of your answer, once recorded:** for **[A]** the conductor adds one
line — `CONFIRMED 2026-12-<dd>: option (b) stands, recorded decision
OPD-2026-11-16-PR-DELIVERY` — to `config/delivery.conf`, and `CON-498` closes after its
review. For **[B]** `author_only_reviewer_policy` is removed from `config/delivery.conf`
and §11.4.297(D)(6) is withdrawn through its own reviewed vehicle. For **[C]** a second
account appears in `pr_reviewers` and `author_only_reviewer_policy` is removed.

**Note — the item's premise is partly stale.** Round 3 of this item already reads
"answered. The operator chose to amend §11.4.297". What remains is your confirmation of a
relayed paraphrase, not a fresh decision between three options.

## 2. CON-574 — rotate the reported credentials in 27 own-org repositories

**Item:** `CON-574` · Task · High · Status `Queued` · v74 tag bar
**Why it is blocked on you:** §11.4.10 makes credential handling the operator's. No agent
may read, print, copy or rotate a credential, and this repository holds no access to the
providers' consoles. The item records the decision itself: "report only (paths and key
kinds, no values); **the operator rotates**".

**What was reported (the whole report, values and paths deliberately omitted).** 1082
unique `(repository, kind, path)` rows / 2216 matching lines across 27 repositories:

| Repository | hits / rows |
| --- | --- |
| `vasic-digital/sftp` | 1922 / 991 |
| `vasic-digital/caf-cline` | 107 / 6 |
| `vasic-digital/HelixAgent` | 30 / 16 |
| `vasic-digital/LLMsVerifier` | 25 / 9 |
| `HelixDevelopment/agent` | 22 / 16 |
| `vasic-digital/caf-codex` | 18 / 2 |
| `vasic-digital/ATMOSphere-SmartTube` | 13 / 2 |
| `vasic-digital/ATMOSphere-Rhythm-Player` | 11 / 2 |
| `vasic-digital/caf-gemini-cli` | 11 / 1 |
| `vasic-digital/caf-bridle` | 9 / 3 |
| `vasic-digital/Integrations` | 7 / 7 |
| `vasic-digital/Yole` | 7 / 4 |
| `HelixDevelopment/qa` | 5 / 2 |
| `vasic-digital/caf-forge` | 5 / 3 |
| `vasic-digital/helix_qa` | 5 / 2 |
| `vasic-digital/caf-x-cmd` | 4 / 2 |
| `vasic-digital/caf-warp` | 3 / 3 |
| `vasic-digital/ATMOSphere-TorrServe` | 2 / 1 |
| `vasic-digital/catalogizer` | 2 / 2 |
| `HelixDevelopment/seller` | 1 / 1 |
| `HelixDevelopment/translate` | 1 / 1 |
| `Helix-Track/Core` | 1 / 1 |
| `vasic-digital/ATMOSphere-Presenter` | 1 / 1 |
| `vasic-digital/caf-codename-goose` | 1 / 1 |
| `vasic-digital/caf-vtcode` | 1 / 1 |
| `vasic-digital/herald` | 1 / 1 |
| `vasic-digital/Pure_v2_Firmware` | 1 / 1 |

Rows by kind: `jwt` 1000 (991 of them in `vasic-digital/sftp`), `curl-auth-header` 28,
`gcp-api-key` 24, `private-key` 12, `curl-auth-user` 8, `huggingface-access-token` 3,
`kubernetes-secret-yaml` 2, `aws-access-token` 2, `rapidapi-access-token` 1,
`github-pat` 1, `github-fine-grained-pat` 1.

Skipped as over 3 GB and recorded as skipped: `vasic-digital/ATMOSphere-Android-15`,
`vasic-digital/ATMOSphere-Android-15-Main`.

**Measured 2026-12-07 — the per-file report is gone.** The item warned that the scan files
(`real_by_path.txt`, `SKIPPED.tsv`, `CONTROLS.tsv`) lived in an ephemeral session
scratchpad. They are no longer present anywhere an agent can read: a `find` over
`/mnt/DATA1TB/claude-work`, `/tmp` and `/home/milosvasic/Projects` at depth 6 returns
nothing for any of the three names. The instrument was control-needled, so this is a real
absence and not a blind scan: the same `find` at the same roots and depth finds
`v74_scope.tsv` (positive control) and finds nothing for a fabricated name (negative
control). **Consequence:** the per-file list must be regenerated before any rotation can
be targeted; the repository-kind table above is all that survives.

The same conclusion was reached independently by a second queue pass over this item on the
same day, with a second control-needled search over `/tmp`, `/var/tmp` and
`/home/milosvasic` to depth 5 and a check that no such artefact is tracked in the
repository — see `docs/findings/queue_t005_con_574_con_624.md` ("the per-file report is
LOST"). Two independent measurements agree; the loss is not an artefact of one
instrument.

**The action — four parts, in this order.**

1. **Name a durable location** for the per-file report, outside the tracker and the
   repository (the item records this as `UNCONFIRMED: an operator decision is owed,
   §11.4.66`), and authorise a re-scan into it.
2. **Re-scan** the 27 repositories under that authorisation. This is agent work once (1)
   is given — the agent may not re-scan credentials without it.
3. **Rotate**, per kind, at the provider. The kinds are the item's; the rotation surface
   for each is the provider's own credential page — **flagged UNVERIFIED-by-capture, since
   this repository holds no evidence of any provider's console**:
   `github-pat` / `github-fine-grained-pat` → GitHub → Settings → Developer settings →
   Personal access tokens (revoke, then re-issue); `gcp-api-key` → Google Cloud Console →
   APIs & Services → Credentials (delete the key); `aws-access-token` → IAM → Users →
   Security credentials (deactivate, then delete); `huggingface-access-token` →
   huggingface.co → Settings → Access tokens (revoke); `rapidapi-access-token` → RapidAPI
   dashboard → My Apps → Security; `kubernetes-secret-yaml` → `kubectl` against the
   cluster, after the underlying value is regenerated; `jwt`, `private-key`,
   `curl-auth-header`, `curl-auth-user` → the issuing service's own signing key / key pair
   / basic-auth password.
4. **Record** the rotation per repository, and confirm the two skipped repositories are
   recorded as skipped.

**Verbatim command — reproduce the surviving report from the tracker (names and counts
only; this reads no credential value and no path):**

```bash
cd /home/milosvasic/Projects/constitution
# the 11 credential kinds and their row counts
awk '/^## CON-574 —/{f=1;next} f&&/^## /{exit} f' docs/Issues.md \
  | grep -oE '(jwt|curl-auth-header|gcp-api-key|private-key|curl-auth-user|huggingface-access-token|kubernetes-secret-yaml|aws-access-token|rapidapi-access-token|github-pat|github-fine-grained-pat) [0-9]+' \
  | sort -u
# the repositories (27 with findings + the 2 recorded as skipped = 29)
awk '/^## CON-574 —/{f=1;next} f&&/^## /{exit} f' docs/Issues.md \
  | grep -oE '(vasic-digital|HelixDevelopment|Helix-Track)/[A-Za-z0-9_.-]+' \
  | sed 's/\.$//' | sort -u | wc -l
```

**Observable result that proves the report is intact (11 rows, then `29`):**

```
aws-access-token 2
curl-auth-header 28
curl-auth-user 8
gcp-api-key 24
github-fine-grained-pat 1
github-pat 1
huggingface-access-token 3
jwt 1000
kubernetes-secret-yaml 2
private-key 12
rapidapi-access-token 1
29
```

**Verbatim command — record a rotation for one repository** (repeat per repository; this
writes the record, not the credential):

```bash
cd /home/milosvasic/Projects/constitution
./scripts/workable-items/workable-items diary add --id CON-574 --db docs/workable_items.db \
  --tested-by Operator --result PASS \
  --detail "rotated: <owner>/<repo> — kinds <kind-list> — all credentials reissued and old ones revoked" \
  --evidence docs/mission/v74/OPERATOR_ACTIONS.md
./scripts/workable-items/workable-items diary list --id CON-574 --db docs/workable_items.db
```

**Observable result of a completed rotation:** `diary list` prints one `PASS` row per
rotated repository, 27 in total, each naming the repository and the kinds; `CON-574` then
closes with those rows as its evidence. Until then the item stays `Operator-blocked` and
**no claim that any credential was rotated is written anywhere in this repository**.

## 3. CON-624 — merge or close pull requests 48 and 49

**Item:** `CON-624` · Task · High · Status `Queued` · v74 tag bar
**Why it is blocked on you:** merging or closing a pull request is the merger's act
(§11.4.297(C)(2)); the item records that "the consumer ledger lists the acceptance of
pull request 48 under the operator's id as an act agents may not do".

**Current state measured 2026-12-07 — one of the three is already resolved, and both open
ones are superseded by content already on `main`:**

| PR | State | What it adds | Where that content is on `main` |
| --- | --- | --- | --- |
| 48 | **OPEN**, `mergeable: CONFLICTING`, `mergeStateStatus: DIRTY` | `§11.4.301` "every spotted issue is fixed, never left behind" | **`§11.4.302`** — byte-identical rule body (27/27 lines, 0 diff lines after normalising the anchor number) |
| 49 | **OPEN**, `mergeable: CONFLICTING`, `mergeStateStatus: DIRTY` | `§11.4.301` "sensitive data lives only in a PRIVATE nested git submodule" | **`§11.4.303`** — identical rule body (39/39 lines; the only diff hunks are on blank lines) |
| 50 | **MERGED** 2026-12-05T21:22:16Z | `§11.4.298` clause (H) | already resolved — no action |

Both open branches are **`CONFLICTING`** against the current `main`, so a merge is not
available without resolving conflicts first — and merging as-is would overwrite
`progressive/rules/11.4.301.md` (the cost-tier default-deny anchor) with a different
anchor. **Close-as-superseded is therefore the only action that does not re-introduce the
defect the item was opened for.**

Every non-anchor carrier file the two pull requests touch is already present at `HEAD`:
for 48, `scripts/sync/verify_unmerged_have_prs.sh` and
`scripts/gates/cm_unmerged_have_prs_mutation_test.sh`; for 49, `progressive/rules/11.4.10.md`
(carrying the 2026-11-30 amendment), `progressive/rules/11.4.30.md`,
`groups/git-and-data-safety.md` and `scripts/gates/gate_ledger_baseline.txt`. The
duplicate-`11.4.301` collision the item describes has therefore already been resolved on
`main` by renumbering the two claims to `302` and `303`.

**The action.** For **each** of PR 48 and PR 49, one of:

- **[A] close as superseded** — its content is already on `main` under a different anchor
  number (the recommended reading of the measurement above);
- **[B] merge after renumbering** — only if you believe the branch carries something the
  `main` version lacks; the renumbering itself is agent work and must land first, because
  a merge as-is would re-introduce a duplicate `§11.4.301`;
- **[C] merge one and close the other.**

**Verbatim command — verify the state before you decide:**

```bash
cd /home/milosvasic/Projects/constitution
gh pr list --state open --json number,title,mergeable
gh pr view 48 --json number,state,mergeable,mergeStateStatus
gh pr view 49 --json number,state,mergeable,mergeStateStatus
grep -c '^### §11.4.302' Constitution.md
grep -c '^### §11.4.303' Constitution.md
```

**Observable result that proves the supersession (all as shown):**

```
[{"number":48,...},{"number":49,...}]
{"mergeStateStatus":"DIRTY","mergeable":"CONFLICTING","number":48,"state":"OPEN"}
{"mergeStateStatus":"DIRTY","mergeable":"CONFLICTING","number":49,"state":"OPEN"}
1
1
```

**Verbatim command — option [A], close as superseded:**

```bash
cd /home/milosvasic/Projects/constitution
gh pr close 48 --comment "Superseded: this pull request's §11.4.301 is already on main as §11.4.302 (identical rule body, 0 diff lines after normalising the anchor number) and every carrier file it touches is present at HEAD. Closing per CON-624, operator decision 2026-12-<dd>."
gh pr close 49 --comment "Superseded: this pull request's §11.4.301 is already on main as §11.4.303 (identical rule body; only blank-line hunks differ) and every carrier file it touches is present at HEAD. Closing per CON-624, operator decision 2026-12-<dd>."
```

**Observable result that proves option [A] worked:**

```bash
gh pr list --state open --json number
# must print: []
gh pr view 48 --json state --jq .state   # CLOSED
gh pr view 49 --json state --jq .state   # CLOSED
```

**Verbatim command — option [B], merge after the agent has renumbered the anchor:**

```bash
cd /home/milosvasic/Projects/constitution
gh pr merge <48|49> --merge
```

**Observable result that proves option [B] worked:** `gh pr view <n> --json state,mergeCommit`
shows `"state":"MERGED"` with a merge commit id, and
`grep -c '^### §11.4.301' Constitution.md` still prints exactly `1` (the cost-tier
default-deny anchor) — a merge that pushes that count to `2` means the renumbering was
skipped and the duplicate landed.

## 4. CON-645 — arm the §11.4.210 operator-request capture ledger

**Item:** `CON-645` · Task · High · Status `Queued` · v74 tag bar
**Why it is blocked on you:** §11.4.287 requires the operator's consent before a hook is
registered in a settings file, and `SCOPE_DECISION.md` §5 records this item as exactly
that: "consent to edit the operator's settings.json, §11.4.287". The hook captures **your
own prompts**, so an agent may neither arm it nor decide where it lands without your say.

**Measured 2026-12-07 — the report's premise has partly changed, and the real gap is
narrower than filed.** The report says "no `.claude/` directory at all". Since 2026-12-05
there is one:

- `.claude/settings.json` **exists and is tracked**, and already registers a
  `UserPromptSubmit` hook running
  `bash "$CLAUDE_PROJECT_DIR/scripts/label-sync/hooks/label-sync-prompt.sh"`.
- That hook **does** append a §11.4.208 ledger row — via
  `scripts/label-sync/hooks/request_history_append.sh`, and also writes the
  human-readable twin into `docs/requests/history.md` when that file exists. It does so
  **only when `LABEL_SYNC_REQUEST_LEDGER` names the ledger path**.
- `LABEL_SYNC_REQUEST_LEDGER` is set in **neither** file: not in the project
  `.claude/settings.json` (which has no `env` block), and not in
  `/home/milosvasic/.claude/settings.json` (whose only `UserPromptSubmit` hook is
  `codegraph prompt-hook`).
- The document gate already passes:
  `scripts/gates/cm_request_history_doc_present.sh` → `PASS` (present, tracked,
  revision-header-ed, all five columns declared, timezone discipline held).

So the surviving defect is precisely **the capture is unarmed**: prompts are still not
recorded mechanically, because the hook fires into a ledger path that nothing names.

**Verbatim command — see the gap yourself before you decide:**

```bash
cd /home/milosvasic/Projects/constitution
jq -r '.env.LABEL_SYNC_REQUEST_LEDGER // "ABSENT"' .claude/settings.json
jq -r '.env.LABEL_SYNC_REQUEST_LEDGER // "ABSENT"' /home/milosvasic/.claude/settings.json
```

**Observable result — this is the current, unarmed state (both lines print `ABSENT`):**

```
ABSENT
ABSENT
```

**The action — consent, plus a scope choice.** One of:

- **[A] consent, project scope** — arm the ledger in the tracked
  `.claude/settings.json`. It applies to every session in this repository, is reviewed
  with the change, and is the scope the item's own fix describes. **Recommended.**
- **[B] consent, user scope** — arm it in `/home/milosvasic/.claude/settings.json`, so
  every project on this host captures. Operator-only, since it edits your personal
  settings.
- **[C] decline**, with the reason recorded — the item then closes as an accepted gap
  rather than staying open forever.

**Verbatim command — option [A], dry run first (writes nothing, shows the diff):**

```bash
cd /home/milosvasic/Projects/constitution
scripts/label-sync/install_label_sync.sh --scope project --request-ledger docs/requests/history.jsonl
```

**Observable result of the dry run:** a unified diff adding an `env` block
`{"LABEL_SYNC_REQUEST_LEDGER": "docs/requests/history.jsonl"}` to
`.claude/settings.json`, plus the installer's warning that the path sits inside a git work
tree and is not git-ignored (a `git add .` wrapper would commit prompts — §11.4.10 says
this must be a deliberate choice, not a surprise).

**Verbatim command — option [A], apply:**

```bash
cd /home/milosvasic/Projects/constitution
scripts/label-sync/install_label_sync.sh --scope project --request-ledger docs/requests/history.jsonl --apply
```

**Observable result that proves the arming worked (the item's own acceptance criterion: "a
fresh session's first prompt appears in `docs/requests/history.md` without any agent
action"):**

```bash
cd /home/milosvasic/Projects/constitution
jq -r '.env.LABEL_SYNC_REQUEST_LEDGER' .claude/settings.json
# must print: docs/requests/history.jsonl
ls -l docs/requests/history.jsonl
# must exist after the next prompt in a new session
grep -c '|' docs/requests/history.md
# the row count must be ONE GREATER after the next prompt than before it
```

**Verbatim command — option [B], user scope (operator-only):**

```bash
scripts/label-sync/install_label_sync.sh --scope user --request-ledger \
  /home/milosvasic/Projects/constitution/docs/requests/history.jsonl --apply
```

**Observable result of option [B]:**
`jq -r '.env.LABEL_SYNC_REQUEST_LEDGER' /home/milosvasic/.claude/settings.json` prints the
absolute ledger path, and a prompt in **any** project appends to this repository's ledger.

**What remains after your consent, and is not yours to do:** the item also asks for a gate
that proves the hook is present in the live hook path and that the ledger's newest row is
newer than the session start (§11.4.75). That is agent work and stays tracked even after
the ledger is armed.

## 5. Summary: one line per item

| Item | Operator act | Command that proves the end state | Agent work that follows |
| --- | --- | --- | --- |
| `CON-498` | confirm the recorded 2026-11-16 answer (option **(b)**, already landed) | `grep -c 'AUTHOR-ONLY REVIEWER LIST (amendment of 2026-11-16)' Constitution.md` → `1` | the independent §11.4.209 review of the amendment, then close |
| `CON-574` | name a durable location, authorise a re-scan, rotate the 11 kinds in 27 repositories, record each | `workable-items diary list --id CON-574` → 27 `PASS` rows | re-scan into the chosen location; keep the report current |
| `CON-624` | merge or close PR 48 and PR 49 (PR 50 already merged; 48 and 49 are also `CONFLICTING`) | `gh pr list --state open --json number` → `[]` | renumber before any merge option (B) |
| `CON-645` | consent to arm the §11.4.210 ledger, and pick project or user scope | `jq -r '.env.LABEL_SYNC_REQUEST_LEDGER' .claude/settings.json` → the ledger path | the §11.4.75 live-hook-path + freshness gate |

## 6. What this document does not do

- It does **not** mark any item fixed. All four remain open; each is `Operator-blocked`
  with its §11.4.21 details in `docs/workable_items.db`.
- It does **not** invent an action. Each action is stated in the item's own words:
  `CON-498`'s three options, `CON-574`'s "the operator rotates", `CON-624`'s "operator
  acceptance owed", `CON-645`'s consent per `SCOPE_DECISION.md`.
- It does **not** claim any credential was rotated, any pull request merged, or any hook
  armed. The "observable result" lines are what the operator will see **after** acting;
  none of them has been produced yet.
- It does **not** touch `Constitution.md`, `config/delivery.conf`,
  `.claude/settings.json`, `docs/requests/history.md` or any pull request.

## 7. Evidence and method

Everything above was read at `HEAD` `0a4c2a2a` on 2026-12-07, and the counts are
reproducible with the commands listed. The measurements worth naming:

| Claim | How it was measured |
| --- | --- |
| The four items are the v74 tag-bar operator-act set | `docs/mission/v74/v74_scope.tsv` rows marked `V74-TAG-BAR`; `SCOPE_DECISION.md` §5 sentence "4 of the 34 need an operator act" |
| `CON-498`'s answer is recorded and landed | `config/delivery.conf` (`decision_id`, `author_only_reviewer_policy`) and `Constitution.md` `§11.4.297(D)(6)` |
| PR 48 is byte-identical to `§11.4.302` | `gh pr diff 48` → the `progressive/rules/11.4.301.md` body, anchor number normalised, `diff` against `progressive/rules/11.4.302.md` → **0 diff lines** (27/27) |
| PR 49 is identical to `§11.4.303` | same method against `progressive/rules/11.4.303.md` → 39/39 lines, diff hunks only on blank lines |
| PR 50 is already resolved | `gh pr view 50 --json state,mergedAt` → `MERGED`, `2026-12-05T21:22:16Z` |
| Both open PRs are unmergeable as-is | `gh pr view 48/49 --json mergeable,mergeStateStatus` → `CONFLICTING` / `DIRTY` for both |
| The per-file secret report is lost | `find` at depth 6 over `/mnt/DATA1TB/claude-work`, `/tmp`, `/home/milosvasic/Projects` for `real_by_path.txt`, `SKIPPED.tsv`, `CONTROLS.tsv` → nothing; **control-needled** per §11.4.201(7)(b): positive control `v74_scope.tsv` found, negative control (fabricated name) absent |
| The capture ledger is unarmed | `.claude/settings.json` and `/home/milosvasic/.claude/settings.json` both lack `LABEL_SYNC_REQUEST_LEDGER`; `label-sync-prompt.sh` guards the append with `[ -n "${LABEL_SYNC_REQUEST_LEDGER:-}" ]`; `cm_request_history_doc_present.sh` → `PASS` |
