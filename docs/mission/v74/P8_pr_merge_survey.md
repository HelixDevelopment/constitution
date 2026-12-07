# P8 — PR merge path survey: every branch holding unique commits in Constitution and llm_catalog

| Field | Value |
| --- | --- |
| Revision | 7 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T09:54:51Z |
| Status | active |

## Table of contents

- [1. Delivery mode determination (§11.4.297(A))](#1-delivery-mode-determination-114297a)
  - [1.1 Constitution — declared `pr`](#11-constitution-declared-pr)
  - [1.2 llm_catalog — no declaration, therefore `direct`](#12-llm_catalog-no-declaration-therefore-direct)
- [2. Constitution branch census](#2-constitution-branch-census)
- [3. Distinct work-sets (deduplicated)](#3-distinct-work-sets-deduplicated)
  - [3.1 Already-open pull requests (GitHub, read back live)](#31-already-open-pull-requests-github-read-back-live)
- [4. llm_catalog census](#4-llm_catalog-census)
- [5. Secondary finding — remote-only refs ahead of `main`](#5-secondary-finding-remote-only-refs-ahead-of-main)
- [6. Recommended action, ordered](#6-recommended-action-ordered)
- [7. Honest boundary (§11.4.6)](#7-honest-boundary-1146)
- [8. Evidence and control needles (§11.4.273)](#8-evidence-and-control-needles-114273)
- [9. Re-measurement against a moving `main`](#9-re-measurement-against-a-moving-main)
  - [8.1 Independent corroboration by the mission's own verifier](#81-independent-corroboration-by-the-missions-own-verifier)
  - [Per-repo totals](#per-repo-totals)

**Status summary.** `SURVEY ONLY — nothing was deleted, merged, pushed, rebased or re-tagged.`
Constitution delivery mode is **`pr`** (declared); llm_catalog has **no declaration**, so
§11.4.297(A) leaves it on the `direct` default. **Constitution: 15 of 93 local branches hold
unique commits vs `main`. Those 15 carry 8 distinct-content branches plus 7 byte-identical
duplicates, and resolve to 7 work-sets A–G — 4 of which need a new PR; the two already-open PRs
(#48, #49) cover the rest of the genuinely-unmerged work.** **llm_catalog: 1 local branch, 0 with
unique commits, 0 needing a PR — but its `main` is 2 commits ahead of every one of its 7 readable
upstreams and it carries 29 uncommitted working-tree paths, which is its merge-path gap, not a
branch.**

---

## 1. Delivery mode determination (§11.4.297(A))

### 1.1 Constitution — declared `pr`

`config/delivery.conf` exists and is a full §11.4.297(A) declaration. Keys read:

| Key | Value | Meaning |
| --- | --- | --- |
| `mode` | `pr` | pull-request delivery, not direct-to-main |
| `decision_id` / `decision_date` | `OPD-2026-11-16-PR-DELIVERY` / `2026-11-16` | recorded operator decision (§11.4.66) |
| `base` | `main` | integration base |
| `pr_remote` | `github_helixdevelopment` | the GitHub-only remote (not `origin`, which is the 10-mirror fan-out) |
| `pr_repository` | `HelixDevelopment/constitution` | canonical GitHub name as the API reports it |
| `branch_prefix` | `task` | `<prefix>/<id>-<slug>` |
| `landing_form` | `merge-commit` | first parent = previous `main` tip, second parent = reviewed head (§11.4.297(A.3)) |
| `merger` | `author-agent` | the author agent self-reviews and merges |
| `author_only_reviewer_policy` | `report-and-merge` | §11.4.297(D)(6); one GitHub identity on this host |
| `approval_mode` | `review-comment` | the platform refuses an author's own APPROVE (GitHub 422), so a read-back comment is the record |
| `review_fanout_min` | `2` | two independent reviewer PASS verdicts per head |
| `review_substrate` | `opus-xhigh` | §11.4.209 |
| `protected_branches` | `main` | |
| `direct_push_guard` | `off` | no local guard installed; declared honestly, not claimed (`STATUS: PROVISIONAL`, §11.4.297(G)) |
| `merge_window_hours` | `24` | staleness threshold for reporting only; never delays a merge |
| `parity_before_retire` | `on` | a branch is retired only after `scripts/sync/verify_upstream_parity.sh` proves the merge reached every upstream (§11.4.299) |

The verifier the mission names, `scripts/sync/verify_unmerged_have_prs.sh` (the mission brief said
`scripts/release/`; the file lives in `scripts/sync/`), implements §11.4.302(E): it reads live heads
with `git ls-remote --heads` and classifies each non-base branch `MERGED` / `OPEN-PR` / `EXEMPT` /
`NO-PR` / `UNKNOWN`; exit `0` clean, `1` at least one `NO-PR`, `2` cannot-determine (never a pass).

### 1.2 llm_catalog — no declaration, therefore `direct`

`/mnt/DATA1TB/projects/llm_catalog/config/` contains no `delivery.conf` and no `pr_delivery*.yaml`.
Under §11.4.297(A) ("without it §11.4.288 applies as written") llm_catalog is on the **`direct`**
default: work lands on `main` and is pushed, with no pull request required. **No branch of
llm_catalog needs a PR.**

---

## 2. Constitution branch census

**Method.** Local heads: `git for-each-ref --format='%(refname:short)' refs/heads/` → 94 heads
(93 non-`main`). Unique commits: `git rev-list --count main..<branch>`. Content identity:
`git diff --name-only main...<branch>` (three-dot, i.e. since the merge-base) plus a per-path
`git diff --quiet <branch> main -- <path>` to separate "the change is already in `main`" from "the
change is not". `main` was current: `main` and all 10 remote-tracking `main`s resolve to `564aeb5d`
after `git fetch --all --prune`, so 0/false-ahead is impossible.

**78 of the 93 non-`main` local branches hold 0 unique commits** (fully contained in `main`) — these
are the already-retired or already-landed class and need no action beyond deletion. The **15 that
hold unique commits** follow.

`main` moved three times while this document was being written (parallel work-streams commit to
`main` directly). The census was first measured at `564aeb5d` and **re-measured after the document
was written at `122074e1`**: the ahead set is the *same 15 branches with the same per-branch
counts*, and the two junk-only verdicts and the set-D overlap re-verified unchanged (§9). The
"behind" column below is the `564aeb5d` reading and is informational only.

| # | Branch | Unique | Behind | Paths differing | `.pi` junk only? | Class | Recommended action |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | `task/RELEASE-GATE-HOSTED-STATIC-2026-12-01` | 4 | 65 | 22 | no | **(b) genuinely unmerged work** | **PR** (§11.4.298 clause (H)) — remote sibling `…-rebased` also holds 4 |
| 2 | `pr49` | 3 | 616 | 25 | no | **(a) duplicate of an open PR** — tip `1cebbe16` **is identical** to open PR **#49**'s head | **delete after #49 lands** — no new PR |
| 3 | `fix/con-706-fastcycle-ruff` | 2 | 110 | 71 | no | **(b) genuinely unmerged work** | **PR** (CON-706 ruff fastcycle, 2 commits) |
| 4 | `fix/ruff-scripts-four-dirs` | 2 | 129 | 3 | no | **(b) unmerged, but overlaps #10** | **one PR for the pair** {#4, #10} — see §3 D |
| 5 | `y-fix-ruff-scripts-four-dirs` | 2 | 129 | 3 | no | **(c) stale vehicle / duplicate** | same SHAs as #4 → **retire** (§11.4.288(B)(4)) |
| 6 | `feat/con-693-ruff-scripts-remainder` | 2 | 146 | 45 | no | **(b) genuinely unmerged work** | **PR** (CON-693 ruff remainder, 2 commits) |
| 7 | `pi-agent-7fbeb4e7-20c6-415` | 2 | 146 | 45 | no | **(c) stale vehicle / duplicate** | same SHAs as #6 → **retire** |
| 8 | `x-feat-con-693-ruff-scripts-rema` | 2 | 146 | 45 | no | **(c) stale vehicle / duplicate** | same SHAs as #6 → **retire** |
| 9 | `y-feat-con-693-ruff-scripts-re` | 2 | 146 | 45 | no | **(c) stale vehicle / duplicate** | same SHAs as #6 → **retire** |
| 10 | `fix/con-702-deps-decisions-lint` | 1 | 110 | 3 | no | **(b) unmerged, but overlaps #4** | **one PR for the pair** {#4, #10} — see §3 D |
| 11 | `y-fix-con-702-deps-decisions-l` | 1 | 110 | 3 | no | **(c) stale vehicle / duplicate** | same SHA as #10 → **retire** |
| 12 | `fix/con-699-ruff-validation-gates` | 1 | 129 | 1 | **yes** (`.pi/todos/d73907a5.md`) | **(a) already-merged content re-branched** | the lint work is in `main`; only an 18-line agent todo file is unique → **delete** (or land the todo file and delete) |
| 13 | `pi-agent-edfee216-54fe-41d` | 1 | 129 | 1 | **yes** (same file) | **(c) duplicate vehicle** | duplicate of #12 → **delete** |
| 14 | `feat/con-691-anchors-gates-ruff-zero` | 1 | 144 | 1 | **yes** (`.pi/todos/fcd0477a.md`) | **(a) already-merged content re-branched** | the anchors/gates lint is in `main`; only an 11-line agent todo file is unique → **delete** |
| 15 | `pi-agent-033455b0-8436-4f4` | 1 | 144 | 1 | **yes** (same file) | **(c) duplicate vehicle** | duplicate of #14 → **delete** |

Classes in brief, and the arithmetic is exact — 2 + 6 + 7 = 15: **(a) already-merged content
re-branched = 2 branches** (#12, #14 — both hold only a `.pi/todos/*.md` scratch file, proven by
`git show --stat`: `1 file changed, 18 insertions(+)` and `1 file changed, 11 insertions(+)`);
**(b) genuinely unmerged = 6 branches** (#1, #2, #3, #4, #6, #10) forming **5 work-sets A–E**, of
which **4 need a new PR** — set B (#2) is already covered by open PR #49; **(c) stale vehicles /
byte-identical duplicates to retire = 7** (#5, #7, #8, #9, #11, #13, #15).

---

## 3. Distinct work-sets (deduplicated)

The 15 ahead branches carry **8 distinct-content branches and 7 byte-identical duplicates** (the
duplicate pairs share the same commit SHAs, so `git rev-list`, `git diff` and `git cherry` all agree
they are one change under different names). Those 8 resolve to **7 labelled work-sets A–G** — eight
rather than seven only because set D holds **two competing, non-identical variants** (#4 and #10)
for the same three files:

| Set | Commit(s) | Branches | Needs a real PR? |
| --- | --- | --- | --- |
| **A** §11.4.298 clause (H) hosted-static release gating | `02d3d73e`, `149f4115`, `0c879120`, `0c3d4901` | #1 | **yes — new PR** |
| **B** §11.4.301 private nested submodule | `95ca95f8`, `a55d7f45`, `1cebbe16` | #2 (`pr49`) | **no — open PR #49 already covers it** |
| **C** CON-706 fastcycle ruff | `304c0d17`, `f0203682` | #3 | **yes — new PR** |
| **D** deps_manifest ruff + pyright zero | `c6c3636f`+`c04d1f0d` (#4) **or** `c09e110d` (#10) | #4, #5, #10, #11 | **yes — exactly one PR**, resolving the overlap |
| **E** CON-693 ruff remainder (45 files) | `6b5d050e`, `29405410` | #6, #7, #8, #9 | **yes — new PR** |
| **F** CON-699 lint (junk only) | `e3e02cac` | #12, #13 | **no — already in `main`** |
| **G** CON-691 lint (junk only) | `24b0c6eb` | #14, #15 | **no — already in `main`** |

**Sets A, C, D and E need a real PR: 4 new pull requests.** Set D is the only one needing a
decision: `fix/ruff-scripts-four-dirs` (2 commits: ruff 36→0, then pyright 13→0) and
`fix/con-702-deps-decisions-lint` (1 commit: "zero ruff + zero pyright") **both rewrite the same
three files with different content** —
`scripts/deps_manifest/helix_deps_field.py`, `helix_deps_manifest.py`, `helix_deps_tsv.py`
(`git diff --stat fix/con-702… fix/ruff-scripts-four-dirs -- <those 3>` = 3 files, 52 insertions,
82 deletions). One must win; the other is superseded. Under §11.4.298/§11.4.302 the choice is the
operator's, recorded, not the survey's.

**Conflict map for sequencing the PRs** (measured with `comm` on `LC_ALL=C`-sorted path lists):

- Sets E and C are **disjoint** (0 shared paths) → can be branched and landed in parallel.
- Set E also touches the same three `scripts/deps_manifest/` files as set D (3 shared paths).
  `scripts/deps_manifest/…` is not in `shared_single_files`, but the overlap is a real content
  conflict: whichever of D wins must be reconciled with E before both land.
- Sets C and D share no path.
- Sets A and B rewrite the shared single-file set
  (`Constitution.md`, `CLAUDE.md`, `AGENTS.md`, `QWEN.md`, `GEMINI.md`, `CHANGELOG.md`, `README.md`,
  `constitution_index.yaml`, `config/full_suite_manifest.tsv`), so under §11.4.297(B)(5) they land
  **one at a time** — which also means whichever lands second must merge the new `main` into itself
  (§11.4.297(B)(6), merge not rebase) and take a fresh source-correctness GO for the new head.

### 3.1 Already-open pull requests (GitHub, read back live)

`gh pr list -R HelixDevelopment/constitution --state open` → **2 open**:

| PR | Head branch (remote-only, not a local branch) | Unique commits vs `main` | Set |
| --- | --- | --- | --- |
| **#49** | `task/SENSITIVE-DATA-PRIVATE-SUBMODULE-2026-11-30-private-nested-submodule` | 3 | B |
| **#48** | `task/R20-669-11-4-301-fix-every-spotted-issue` | 2 | §11.4.301 fix-every-spotted-issue (no local branch of that name) |

Local branch `task/R20-669-11-4-302-spotted-issue` (`ffafe66e`) is **not** PR #48's head
(`75f70325`) and holds 0 unique commits — it is an unused leftover name, not a second copy of #48.

---

## 4. llm_catalog census

| Branch (local) | Unique vs `main` | Class | Action |
| --- | --- | --- | --- |
| `main` | — | — | — |

**1 local branch, 0 with unique commits, 0 needing a PR.** Delivery mode is `direct` (§1.2).

But llm_catalog is **not** in the state the mission's "fully merged to main" requires, for two
reasons that are not branches:

1. **`main` is 2 commits ahead of every readable upstream.** `2a00b2b` ("chore(constitution): bump
   pin to d24ed403 (published on all 10 upstreams)") and `61d8875` ("chore(constitution): update
   submodules/constitution to 8c6…") are on local `main` and on **none** of `github`, `codeberg`,
   `gitflic`, `gitlab`, `gitverse`, `m3w`, `origin` (each `ahead=2 behind=0`). `upstream` has no
   `main` ref at all (`git rev-parse upstream/main` fails), so its parity is `UNKNOWN`, and the
   commit message's own claim of "published on all 10 upstreams" is **contradicted by the 7
   upstreams that can be read** — a §11.4.299 gap, and a §11.4.6 problem with the message itself.
2. **29 uncommitted working-tree paths**: 2 staged additions (`QWEN.md`, `helix-deps.yaml`) and 27
   untracked (`.agents/`, `.claude/settings.json` + a `.bak`, 12 `.claude/skills/*` entries,
   `.mcp.json`, `.opencode/`, `.pi/extensions/`). Nothing is lost, but none of it is on `main`.

The llm_catalog merge path is therefore: **commit + push `main` to every readable upstream and
resolve the `UNKNOWN` upstream, not open a PR.**

---

## 5. Secondary finding — remote-only refs ahead of `main`

Out of scope of the mission's `refs/heads/` wording, but the same §11.4.302(E) obligation applies, so
it is recorded. Across the 9 readable remotes there are **114 remote-tracking refs ahead of `main`,
which deduplicate to 23 distinct branch names** (each `wip/*` ref is mirrored on 6–7 remotes):

| Distinct name | Unique | Class | Recommended action |
| --- | --- | --- | --- |
| `wip/continue-20261105/atm1217-replace` | 15 | (c) stale vehicle | retire, or record an `EXEMPT` row with a reason |
| `wip/review-pending-20261014/atm1041-v4-r7-20261013` | 9 | (c) stale vehicle | retire / `EXEMPT` |
| `wip/evidence-con017-94a1d28` | 7 | (c) stale vehicle | retire / `EXEMPT` |
| `wip/continue-20261105/census-followups` | 5 | (c) stale vehicle | retire / `EXEMPT` |
| `wip/review-pending-20261014/atm1217_r9` | 5 | (c) stale vehicle | retire / `EXEMPT` |
| `task/RELEASE-GATE-HOSTED-STATIC-2026-12-01-rebased` | 4 | (b) unmerged work, twin of set A | fold into set A's PR; do not open a second |
| `wip/review-pending-20261014/atm1217_r8` | 4 | (c) stale vehicle | retire / `EXEMPT` |
| `wip/review-pending-20261014/held_precheck-gate-20261012` | 4 | (c) stale vehicle | retire / `EXEMPT` |
| `task/SENSITIVE-DATA-PRIVATE-SUBMODULE-2026-11-30-private-nested-submodule` | 3 | (b) — **open PR #49** | none (PR open) |
| `wip/review-pending-20261014/atm1217-r3-20261013` | 3 | (c) stale vehicle | retire / `EXEMPT` |
| `wip/review-pending-20261014/atm1217-r4-20261013` | 3 | (c) stale vehicle | retire / `EXEMPT` |
| `wip/review-pending-20261014/atm1217-r5-20261013` | 3 | (c) stale vehicle | retire / `EXEMPT` |
| `wip/review-pending-20261014/atm1217_r6` | 3 | (c) stale vehicle | retire / `EXEMPT` |
| `wip/review-pending-20261014/atm1217_r7` | 3 | (c) stale vehicle | retire / `EXEMPT` |
| `feat/con-693-ruff-scripts-remainder` | 2 | (b) — local set E | the PR is opened from the local branch |
| `fix/con-706-fastcycle-ruff` | 2 | (b) — local set C | the PR is opened from the local branch |
| `fix/ruff-scripts-four-dirs` | 2 | (b) — local set D | the PR is opened from the local branch |
| `task/R20-669-11-4-301-fix-every-spotted-issue` | 2 | (b) — **open PR #48** | none (PR open) |
| `wip/preserve-20261115/stash2_anchors_11_4_205_206` | 2 | (c) stale vehicle | retire / `EXEMPT` |
| `fix/con-702-deps-decisions-lint` | 1 | (b) — local set D | one PR for set D |
| `wip/continue-20261105b/ownership-wave2-r2` | 1 | (c) stale vehicle | retire / `EXEMPT` |
| `wip/preserve-20261115/agentlabel_r7` | 1 | (c) stale vehicle | retire / `EXEMPT` |
| `wip/preserve-20261115/issuerule_r7` | 1 | (c) stale vehicle | retire / `EXEMPT` |

The 16 `wip/*` names carry the deliberate `wip/preserve-*` / `wip/review-pending-*` /
`wip/continue-*` / `wip/evidence-*` naming of preserved refs, and are the other 7 of the 23
distinct names. They are the `EXEMPT` class the verifier's `--exempt FILE`
(`<branch glob>\t<reason>`) exists for; **no exemption file exists in the tree today** (searched:
nearest matches are `config/git_env_class_exemptions.tsv` and
`scripts/testing/doc_header_scaffold_exemptions.tsv`, neither a branch exemption). Until one is
written with a reason per row, `verify_unmerged_have_prs.sh` reports them as `NO-PR` findings.

---

## 6. Recommended action, ordered

1. **Merge PR #49 and PR #48** (already open; assignment, self-review and merge by the author agent
   under `author_only_reviewer_policy=report-and-merge`). Retiring `pr49` follows #49's landing,
   gated on `parity_before_retire=on`.
2. **Decide set D** — `fix/con-702-deps-decisions-lint` (`c09e110d`) or
   `fix/ruff-scripts-four-dirs` (`c6c3636f`+`c04d1f0d`) for the three `scripts/deps_manifest/`
   files. Recorded operator decision; the loser is retired as superseded.
3. **Open 4 PRs**, in this order (shared-single-file serialisation first, then disjoint pairs in
   parallel): **A** (§11.4.298(H)) → then **C** and **E** concurrently, with **D** reconciled against
   E before either lands. Every PR: branch `task/<id>-<slug>`, source-correctness GO for the exact
   head on the `opus-xhigh` substrate, two reviewer PASS verdicts (`review_fanout_min=2`),
   `merge-commit` landing form, upstream parity read-back before the branch is retired.
4. **Retire the 7 duplicate vehicles** (#5, #7, #8, #9, #11, #13, #15) and the **2 already-merged
   junk-only branches** (#12, #14) — 9 local branches — after confirming each tip is contained in
   `main` on every upstream. §9.2: a branch holding unique commits is never deleted.
5. **Write the branch exemption file** so the 17 preserved `wip/*` refs are recorded dispositions
   rather than `NO-PR` findings (§11.4.302(E)), and retire the ones with no preservation reason.
6. **llm_catalog**: commit the 29 working-tree paths and push `main` to every readable upstream;
   resolve why `upstream` has no `main`; then re-measure parity (§11.4.299).
7. **Constitution's own working tree**: 7 modified files (`AGENTS.pdf`, `CHANGELOG.pdf`,
   `CLAUDE.pdf`, `Constitution.pdf`, `GEMINI.pdf`, `QWEN.pdf`, `docs/mission/v74/P7_llm_catalog_live_test.md`)
   are uncommitted. They block a clean §11.4.60 composite-sync state and should land as their own
   task branch + PR, not be folded into the PRs above.

---

## 7. Honest boundary (§11.4.6)

- **Nothing was changed.** No branch was deleted, no ref was moved, no pull request was created,
  merged, edited or commented on, nothing was pushed, and `config/delivery.conf` was not modified.
  The single write is this document.
- **"Already merged" is proven by content, not asserted.** For every ahead branch,
  `git diff --name-only main...<branch>` was re-measured per path with `git diff --quiet <branch> main -- <path>`;
  a path that still differs is reported as still differing. `git cherry main <branch>` agreed with
  that reading on all 15 branches (every commit `+`, i.e. no patch-id present in `main`), so no
  branch was called already-merged on a patch-id coincidence.
- **`main` was current when the census ran.** `git fetch --all --prune` completed, then all 10
  remote-tracking `main`s resolved to `564aeb5d`, the same commit as local `main`. A stale `main`
  cannot manufacture a false "unique commits" verdict here. `main` then advanced 3 commits from
  parallel work-streams during the write-up; §9 records the re-measurement at the new tip, which
  reproduced every count and every verdict in this document.
- **Not measured:** whether the platform would reject any of these PRs for permission, whether the
  ruff/pyright work in sets C/D/E is still wanted now that `main` has moved 110–146 commits, and
  whether any `wip/*` ref is a required preservation under an operator decision. Each is the
  operator's call and is marked as such above rather than guessed.
- **Two upstreams could not be read:** `upstream` in llm_catalog has no `main`. That is reported
  `UNKNOWN`, never a pass (§11.4.299(D): a `2`/`UNKNOWN` is never a pass).

## 8. Evidence and control needles (§11.4.273)

Every count in this document was produced by an instrument proven able to see a positive and a
negative before its result was believed:

| Control | Command | Observed | Meaning |
| --- | --- | --- | --- |
| positive | `git rev-list --count main..pr49` | `3` | the counter finds a known-ahead branch |
| negative | `git rev-list --count main..main` | `0` | the counter is not always-nonzero |
| negative | `git rev-list --count main..refs/heads/__no_such_branch__` | `fatal: … unknown revision` | a missing ref fails loudly, never silently `0` |
| positive | `git diff --name-only main...feat/con-691-… \| wc -l` | `1` | the path-diff instrument sees the junk-only delta |
| positive | `gh pr list … --json number --jq length` | `2` | the open-PR reader is talking to the platform |
| positive | `git show --stat 24b0c6eb` | `1 file changed, 11 insertions(+)` | the "junk only" claim is read from the commit, not inferred |
| positive | `git show --stat e3e02cac` | `1 file changed, 18 insertions(+)` | same for CON-699 |
| positive | `git diff --stat fix/con-702… fix/ruff-scripts-four-dirs -- <3 paths>` | `3 files changed, 52 insertions(+), 82 deletions(-)` | set D's overlap is measured, not assumed |
| positive | `comm -12` on C-sorted path lists | `∅` (C∩E) and 3 paths (D∩E) | the conflict map distinguishes disjoint from overlapping |
| positive | `verify_unmerged_have_prs.sh` (the mission's own instrument) | `RESULT: FINDINGS … branches=89 no-pr=21 unknown=0`, true exit `1` | the official classifier reaches the same population as this survey |

Commands used, verbatim, all read-only:
`git for-each-ref`, `git rev-list --count`, `git log`, `git show --stat`, `git diff --name-only`,
`git diff --stat`, `git diff --quiet`, `git cherry`, `git rev-parse`, `git ls-remote` (via
`git fetch --all --prune` and `git rev-parse <remote>/main`), `git status --porcelain`,
`gh pr list -R HelixDevelopment/constitution --state open`, `comm`.

## 9. Re-measurement against a moving `main`

The census in §2–§5 was measured at `main = 564aeb5d`. During the write-up two parallel
work-streams committed to `main` (`afc7f5b1`, `481f95f0`) and a third landed the `.go.txt`
rename (`122074e1`), so every count was **re-run at the new tip**. Result — **nothing in this
document changed**:

| Check | At `564aeb5d` | At `122074e1` | Verdict |
| --- | --- | --- | --- |
| non-`main` local branches | 93 | 93 | unchanged |
| branches with unique commits | 15 | **15** | unchanged |
| per-branch unique counts | see §2 | identical set and identical counts | unchanged |
| `feat/con-691-…` paths differing | `.pi/todos/fcd0477a.md` only | `.pi/todos/fcd0477a.md` only | still junk-only |
| `fix/con-699-…` paths differing | `.pi/todos/d73907a5.md` only | `.pi/todos/d73907a5.md` only | still junk-only |
| `pr49` tip vs open PR #49 head | `1cebbe16` = `1cebbe16` | `1cebbe16` = `1cebbe16` | still identical |
| set D overlap on the 3 `scripts/deps_manifest/` files | 3 paths | 3 paths (123 insertions, 82 deletions vs the new `main`) | still overlapping |

**One live observation, recorded as measured and not as a verdict.** The same parallel streams
pushed their 2 new commits to only **2 of the 10 upstreams**: at the re-measurement instant
`codeberg` and `gitflic` were at `122074e1` while `github`, `github_helixdevelopment`,
`github_vasic_digital`, `gitlab_helixdevelopment1`, `gitlab_vasic_digital`, `gitverse`, `m3w` and
`upstream` were still at `afc7f5b1` (`ahead=2`). A follow-up reading a few minutes later found
`main` at `ed64d47d` with 5 upstreams at the new tip and 5 lagging `ahead=1`. **The fan-out is
simply slower than the commit rate, and the lag is closing on its own** — so this is a *transient
in-flight* state under another work-stream's ownership, not a defect this survey may attribute,
and not something it may push. It is recorded only because a mission whose exit condition is "both
projects fully merged to `main` and published" must re-check parity **at the end**, and because a
10-upstream fan-out is exactly where a partial push hides until someone looks. The lesson for P8 is
the re-check, not the number.

### 8.1 Independent corroboration by the mission's own verifier

`scripts/sync/verify_unmerged_have_prs.sh --repo . --remote github_helixdevelopment --gh
HelixDevelopment/constitution` — read-only — reported:

```
RESULT: FINDINGS remote=github_helixdevelopment git@github.com:HelixDevelopment/HelixConstitution.git branches=89 no-pr=21 unknown=0
true exit status: 1   (1 = at least one NO-PR; 2 = cannot determine, never a pass)
```

Its 89 live remote branches split `MERGED 66` / `OPEN-PR 2` / `NO-PR 21`, `unknown=0`. The
**`OPEN-PR 2` are exactly PR #49 and PR #48** (§3.1), and the **`NO-PR 21` decompose to exactly the
work-sets this survey classified as needing action**: 4 branch names for the 4 genuinely-unmerged
local sets (`feat/con-693-ruff-scripts-remainder`, `fix/con-706-fastcycle-ruff`,
`fix/ruff-scripts-four-dirs`, `fix/con-702-deps-decisions-lint`), 1 remote twin of set A
(`task/RELEASE-GATE-HOSTED-STATIC-2026-12-01-rebased`), and the 16 preserved `wip/*` refs
(4 + 1 + 16 = 21). Two independently-written instruments, this survey's `rev-list`/`diff` census and
the repo's own `ls-remote` classifier, therefore agree on the population — which is the
cross-check that makes the table in §2 defensible.

The instrument also demonstrates the survey's own conclusion in its exit-code contract: a `NO-PR`
branch makes it exit **1**, and an unreadable platform makes it exit **2**, which §11.4.302(E)
records as never a pass.

> Instrument honesty note (§11.4.273(g)): the first invocation printed `EXIT=0`, which was
> **`tail`'s** status, not the script's — the exit status was read after a pipeline. The run was
> repeated with the status captured on its own line immediately after the command, yielding the
> true `1`. The zero was an artefact of the wrapper and was not believed.

### Per-repo totals

| Repository | Delivery mode | Local branches | With unique commits | Distinct work-sets | Need a real PR |
| --- | --- | --- | --- | --- | --- |
| **Constitution** | `pr` (declared) | 94 (93 non-`main`) | **15** | **8** | **4 new PRs** (+2 already open = 6 work-sets covered) |
| **llm_catalog** | `direct` (no declaration) | 1 | **0** | 0 | **0** (gap is 2 unpushed commits + 29 uncommitted paths) |
