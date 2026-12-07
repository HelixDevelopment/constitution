# FORGOTTEN — commitments written down but absent from code or tracker (v77 phase 1)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07T12:55:00Z |
| Last modified | 2026-12-07T12:55:19Z |
| Status | active |
| Status summary | Five cross-references completed against `main` at `457b2372`; 10 ranked findings, 3 of them LOST work that no upstream or tracker can see. |
| Scope | read-only audit except this file |
| Measured at | HEAD `457b2372` (2026-12-07), `main`; the tree advanced `59b50c77` → `457b2372` mid-audit and every headline was re-measured at the new HEAD |
| Anchor | §11.4.227(A) (named-gate ledger), §11.4.299 (merged is not delivered), §11.4.302 (every spotted issue fixed), §11.4.212 (docs reachability), §11.4.44 (this header) |

## Table of contents

- [1. What this report answers, and how](#1-what-this-report-answers-and-how)
- [2. XR-1 — gate commitments vs implementations and deferrals](#2-xr-1--gate-commitments-vs-implementations-and-deferrals)
- [3. XR-2 — plan and research deliverables](#3-xr-2--plan-and-research-deliverables)
- [4. XR-3 — open commitments in CONTINUATION.md and the QA verification docs](#4-xr-3--open-commitments-in-continuationmd-and-the-qa-verification-docs)
- [5. XR-4 — work never merged: refs, tags, stash, worktrees](#5-xr-4--work-never-merged-refs-tags-stash-worktrees)
- [6. XR-5 — unreachable code, flags defaulting off, commented-out code](#6-xr-5--unreachable-code-flags-defaulting-off-commented-out-code)
- [7. The ranked list of genuinely-lost work](#7-the-ranked-list-of-genuinely-lost-work)
- [8. What is deliberately NOT in this list](#8-what-is-deliberately-not-in-this-list)
- [9. Reproduction commands](#9-reproduction-commands)

## 1. What this report answers, and how

The question is narrow: **which commitments exist in writing but nowhere in code or tracker.** Three verdicts are used throughout, and they are not interchangeable.

| Verdict | Meaning | Why it matters |
| --- | --- | --- |
| **LOST** | written as done or as owed, and no code, no tracker item, no upstream carries it | nobody will ever pick it up |
| **STALLED (tracked)** | written as owed and a live tracker item carries it | recoverable, still a live commitment |
| **SUPERSEDED / STALE WRITING** | the written artifact is out of date but the work landed | the writing is the defect, not the work |

Evidence discipline (§11.4.273, §11.4.201(7)(b)): every count below was produced by a command, and every absence was licensed by a positive control needle. Two examples of that discipline in this audit: the "0 real unaccounted gate names" result is only admissible because the same extractor returns 736 rows and finds 311 implementations; and the "0 orphan non-gate scripts" result is only admissible because the same reference scan returns >0 hits for a control script (`scripts/release.sh`).

Honest boundaries of the method, stated up front:

- This is a **static and git-level** audit. It does not execute the full suite (hours, §12 bounds) beyond the two targeted gate runs named in §2.
- Package and platform work outside this repository (consumer projects, upstream submodule repos) is out of scope; only refs and commitments **inside this repository** are measured.
- A finding is only "LOST" when the tracker was also checked, because a written-but-tracked commitment is a scheduling problem, not a loss.

## 2. XR-1 — gate commitments vs implementations and deferrals

### 2.1 The population, measured

| Quantity | Value | How measured |
| --- | --- | --- |
| Distinct `CM-*` gate tokens named across the 5 governance mirrors | **740** | `grep -ohE 'CM-[A-Z0-9][A-Z0-9-]*'` over `Constitution.md` + 4 mirrors |
| `*.sh` files under `scripts/gates/` | **720** | `ls scripts/gates/*.sh \| wc -l` |
| Gate implementations (`cm_*.sh`, excluding `_test` / `_mutation_test`) | **350** | `ls scripts/gates/cm_*.sh \| grep -vE '(_mutation_test\|_test)\.sh$' \| wc -l` |
| Registered deferral rows | **451** data rows, **136** distinct ids | `scripts/gates/gate_ledger_deferrals.tsv` |
| Fresh ledger run (this tree, 5 governance files) | **311 IMPLEMENTED / 420 DEFERRED / 5 UNIMPLEMENTED** | `gate_ledger.sh generate …` (736 rows) |
| Tokens with neither an implementation nor a deferral row | **0 real** (4 hits, all regex truncations of names that do exist) | set difference, then each hit read |

So at the token level the corpus is, unusually, disciplined: **no gate name is silently unaccounted.** That is the good news and it is real.

### 2.2 The gate that checks this is itself RED, and it is a false refusal

This is the headline of XR-1. The §11.4.227(A) self-custody ratchet fails on the tree:

```text
$ bash scripts/gates/cm_gate_ledger_ratchet.sh ; echo EXIT=$?
LEDGER-FAIL: ratchet violated — unimplemented=13 exceeds checked-in baseline=0
LEDGER: unimplemented=13 baseline=0 fails=1
❌ CM-GATE-LEDGER-RATCHET: FAIL
EXIT=1
```text

Its own paired mutation test fails at the same seam, with the control row naming the cause exactly:

```text
MUTATION-TEST-FAIL: T6 control: the REAL checked-in inputs did not PASS —
T6 cannot attribute a FAIL to the deletion
```text

The 13 are not 13 missing gates. Read one at a time:

| Reported name | Truth | Evidence |
| --- | --- | --- |
| `CM-COVENANT-114-163`, `-177`, `-214`, `-216`, `-230`, `-239`, `-254`, `-257`, `-262` | **the gates exist**, as `scripts/gates/cm_covenant_114_<N>_propagation.sh` | `ls scripts/gates/` shows all 9 pairs |
| `CM-CODEGRAPH-WRITER-EXCLUSIVE` | implemented as `cm_codegraph_single_writer.sh` | recorded as a **comment** in the deferrals header, not as a row |
| `CM-DEPENDENCY-EXISTENCE-VERDICT-REGISTER` | implemented as `cm_dependency_register_verdicts.sh` | same: comment only |
| `CM-REOPENS-DOC-REVISION-HEADER` | implemented as `cm_doc_revision_header_present.sh` | same: comment only |
| `CM-SCRIPT-DOCS-SYNC` | implemented as `cm_script_docs_ratchet.sh` | same: comment only |

Root cause of the 9 phantoms, measured rather than guessed: the extractor does not model two spellings that occur in the status-summary archive it reads.

| Archive spelling | Line | What the extractor yields | What is lost |
| --- | --- | --- | --- |
| `CM-COVENANT-114-214/215-PROPAGATION` | archive:80 | `CM-COVENANT-114-214` (bare stem) | the `-PROPAGATION` suffix and sibling `215` |
| `CM-COVENANT-114-239 through CM-COVENANT-114-254` | archive:58 | two bare stems `…-239`, `…-254` | both suffixes |

The extractor already joins a token split **after a trailing hyphen** (`gate_ledger.sh:392-400`, which retired 18 phantoms on 2026-12-07). It does not join a token split **before** the suffix, and it does not expand slash-groups or `through` ranges. The 2026-12-07 retirement was therefore applied to the register (18 names added to a comment) and not to the instrument, and the same class promptly recurred at 9 sites.

Consequence, and why this ranks first in §7: the corpus's own enforcement-ratio metric is **permanently red** until the extractor is fixed, because the names it manufactures cannot be registered — they are not gate names anyone wrote. Every downstream consumer of "is the gate ledger green" is reading a FAIL-bluff (§11.4.201(1)) rather than a real gate gap. A fixer who trusts the ledger will chase nine gates that already exist.

### 2.3 Deferral custody: 451 rows, 0 of them on a tracked item

§11.4.227(A) requires each deferral row to point "at a tracked work item (§11.4.197)". Measured:

| Check | Result |
| --- | --- |
| Deferral rows | 451 |
| Rows whose id exists in `docs/workable_items.db` (the SSoT) | **0** |
| Id shape used | `OWED-GATE-NNN` (the DB keys on `CON-NNN`) |
| DB items that mention `OWED-GATE` at all | **2** (`CON-062`, `CON-627`), neither a per-gate item |
| Ids referenced by rows but absent from **both** the doc register and the DB | **8**: `OWED-GATE-156/157/158/159` (the four §11.4.287 structural-replacement gates) and `OWED-GATE-194/195/196/198` (§11.4.303 sensitive-data gates, §11.4.302 `CM-EVERY-SPOTTED-ISSUE-FIXED`) |

Two readings are possible and both are reported honestly:

- **Charitable:** `docs/owed_gate_implementations.md` *is* the register (193 distinct ids, 201 per-id bullets, 2 full sections), and the ledger engine accepts it; then gate debt is "registered in a doc".
- **Literal (§11.4.227(A) text):** a doc section is not a tracked workable item, so **451 rows / 420 deferred gate names are not tracked anywhere the tracker can see** — including in v76's 638-item inventory, which counts none of them.

Under either reading the 8 phantom ids are unambiguously lost: no doc section, no DB row, no gate. This needs an operator ruling (§11.4.66): promote the `OWED-GATE-*` register into the DB as items, or amend the anchor to accept a checked-in doc register.

## 3. XR-2 — plan and research deliverables

113 plan/research documents were scanned (`docs/mission/**`, `docs/research/**`, `docs/proposals/**`, `docs/notes/**`, `docs/optimization/**`, `specs/**`). A blanket "cited path that does not exist" sweep returned 618 hits, of which the overwhelming majority are deliberate (external host paths, planned-but-labelled-future files, relative names that resolve inside their own directory). The findings below are the subset where a document commits to producing a specific artifact **in this repo** and the artifact is absent.

### 3.1 `specs/001-v74-production-readiness/` — an active spec with 60 of 60 tasks unchecked

| Field | Value |
| --- | --- |
| Promised | 60 numbered tasks, each naming its deliverable |
| Where written | `specs/001-v74-production-readiness/tasks.md` (Status `active`, Revision 1) |
| Exists? | **partially** — 14 of 37 cited paths exist; **23 absent** |
| Tracker | **0** DB items reference spec 001 or `001-v74` (measured with a `like '%001-v74%'` query) |
| Verdict | **LOST** (with one honesty correction, below) |

Hard absences, each read one by one:

| Task | Deliverable promised | Present? |
| --- | --- | --- |
| T005 | `scripts/gates/ledger_per_gate_custody.py` + `tests/gates/test_ledger_per_gate_custody_mutation.sh` + `docs/scripts/ledger_per_gate_custody.md` | **all three absent** (`find` returns nothing for `*ledger_per_gate*`) |
| T017 | `scripts/gates/cm_requests_proper_form.sh` + its mutation test — "make CON-600's proper-form checkable" | **absent**; the phrase "proper form" appears only in `docs/mission/v74/P3_speckit_lifecycle.md` |
| T024 | `scripts/hooks/request_capture.sh` — the §11.4.210 operator-request auto-capture hook | **absent** (see §4.3) |
| T002–T013 | six custody evidence docs `docs/mission/v74/p3_custody_baseline.md`, `p3_239_262_enforcement.tsv`, `p3_con614_evidence.md`, `p3_operator_ruling_packet.md`, `p3_review_owed.tsv`, `p3_unconfirmed_verification.md` | **all six absent** (`ls docs/mission/v74/` shows `P3_bridge_repair.md` and `P3_speckit_lifecycle.md` only) |

Honesty correction that the raw checkbox count would hide: **the "0 checked" is itself stale.** Four setup tasks did run and captured evidence — `docs/mission/v75/spec001/T001_bridge.txt`, `T002_custody_before.txt`, `T003_validate.txt`, `T004_doc_headers.txt` (all timestamped `20261206T…`). So the real state is 4 done / 56 not, and `tasks.md` is not a reliable status instrument in either direction. Any reader who trusts the checkboxes will both re-do four tasks and under-count the 56.

### 3.2 The Speckit bridge integration plan — 35 unchecked deliverables, no directory

| Field | Value |
| --- | --- |
| Promised | `constitution/scripts/speckit/` with `bridge_lifecycle.sh`, `nano_task_decomposer.sh` ("task DAG generator"), `tdd_harness.sh` ("RED-first verdict-pair toolkit"), plus an anchor text, number allocation and a propagation gate across 5 mirrors |
| Where written | `docs/research/extensions/speckit_superpowers/implementation/CONSTITUTION_INTEGRATION.md` (35 `- [ ]`, 1 `- [x]`) |
| Exists? | **no** — `scripts/speckit` absent; `find` for `*bridge_lifecycle*` and `*nano_task*` returns nothing |
| Tracker | 0 items (the 6 `speckit` items in the DB — `CON-001`…`CON-005`, `CON-252` — are unrelated findings) |
| Verdict | **LOST** |

### 3.3 Proposal awaiting an operator decision, not tracked

`docs/proposals/1814-182-model-name-optional.md` (Status `active`, 2026-12-03) exists to record a decision the file itself says only the operator can take: "flipping the default is an OPERATOR decision that needs the canon sentence below amended first." There is no tracker item for it and no record in `docs/operator_decisions/`. **STALLED (untracked)** — a decision-owed item invisible to every tracker-derived metric.

### 3.4 The inverse class — written as pending, actually landed (do not re-do this work)

| Written as | Reality |
| --- | --- |
| `docs/jev/MASTER_TODO.md` J-15 (D14) unchecked: "update.sh/setup.sh post-update codegraph+lumen SYNC" | **landed**: `scripts/update.sh:144,236-239` performs CodeGraph init/sync through the writer entry and `lumen index .` |
| `specs/…/tasks.md` T001–T004 unchecked | **ran**, evidence in `docs/mission/v75/spec001/` |

These are recorded so the next cycle does not spend time on them.

## 4. XR-3 — open commitments in CONTINUATION.md and the QA verification docs

`docs/CONTINUATION.md` is Revision 17 and keeps most of its body as dated HISTORY. Two current sections were mined: "Outstanding work — counted, not remembered" and "Known blockers (stated honestly)".

### 4.1 Independent review is owed for 17 landings and has never run

| Field | Value |
| --- | --- |
| Promised | §11.4.142 / §11.4.209: every change independently reviewed (Opus `xhigh`) before acceptance |
| Where written | `docs/qa/release-runbook.md:160` ("**OWED** — `grep -c REVIEW-OWED` = 12 … `UNCONFIRMED:` whether D20 is still in force") and the commits themselves |
| Exists? | **no review artifact** — `docs/reports/` holds 2 files, neither a review; no review record names these commits |
| Tracker | none (the owed reviews are a runbook row, not items) |
| Verdict | **STALLED (untracked) → LOST if not picked up** |

Measured now: **17** commits carry a `REVIEW-OWED` trailer (all dated 2026-12-03, e.g. `d0dc0885`, `b29d8a0a`, `628191e2`, `4dc46a50`…). `git log -300 --format='%B' | grep -c REVIEW-OWED` = 0 outside that window, i.e. nothing has closed the debt since. The blocking cause recorded at the time is decision D20 (a ban on the claude-native aliases §11.4.209 requires), itself recorded as `UNCONFIRMED:` — so the debt is blocked on a fact nobody has re-established.

### 4.2 Two known blockers are still open and correctly tracked

`CON-091` and `CON-263` are `Operator-blocked` in the DB — honest, tracked, not lost.

### 4.3 §11.4.210's mandated request-capture hook is unimplemented — tracked

| Field | Value |
| --- | --- |
| Promised | §11.4.210: the request ledger "MUST be CAPTURED … MECHANICALLY at intake via a WIRED verified-runtime-state `UserPromptSubmit` auto-capture hook (NOT a manual step)" |
| Where written | the anchor; `docs/requests/history.md` (Rev 1, 2026-12-05) which says so in its own words |
| Exists? | **no** — the only `UserPromptSubmit` hook in `.claude/settings.json` is `scripts/label-sync/hooks/label-sync-prompt.sh`; `scripts/hooks/request_capture.sh` is absent |
| Tracker | **yes**: `CON-645` (Queued) |
| Verdict | **STALLED (tracked)** — surfaced because the ledger it feeds is the input to the operator mandate, and because `specs/001` T024 is the same deliverable counted a second time |

### 4.4 The QA verification docs — checked and clean

16 `docs/qa/**/VERIFICATION.md` files were scanned for open language. Every hit resolves:

| File | Hit | Status |
| --- | --- | --- |
| `repro-gate-unset-2026-12-04/VERIFICATION.md:135` | "no captured RED exists … Implemented-and-unverified" (CON-255) | **resolved honestly** — demoted to `Reopened`; the DB shows exactly 2 `Reopened` items, `CON-255` and `CON-257`, the two this document demotes |
| `env-read-census-2026-12-03/VERIFICATION.md` | "two remaining uncovered reads" | resolved the same cycle, cross-referenced by `ready-for-testing-2026-12-03/VERIFICATION.md:44` |
| `update-rev3`, `setup-rev4` | "tracked follow-up, not claimed" | the documents refuse to claim completion; no contradiction found |

No VERIFICATION.md claims a result that the tree contradicts. This is the one cross-reference with no lost work.

## 5. XR-4 — work never merged: refs, tags, stash, worktrees

### 5.1 LOST — 104 commits on `main` are on no upstream at all

This is the largest finding in the report and the corpus names the tool that proves it.

```text
$ bash scripts/sync/verify_upstream_parity.sh --repo . ; echo EXIT=$?
== .  branch=main sha=457b2372523b
  BEHIND  ssh://codeberg.org/HelixDevelopment/constitution.git        tip a459d925…  push owed (fast-forward)
  BEHIND  git@gitflic.ru:helixdevelopment/helixconstitution.git       tip a459d925…
  BEHIND  git@github.com:HelixDevelopment/constitution.git            tip a459d925…
  BEHIND  git@github.com:HelixDevelopment/HelixConstitution.git       tip a459d925…
  BEHIND  git@github.com:vasic-digital/HelixConstitution.git          tip a459d925…
  BEHIND  git@gitlab.com:helixdevelopment1/helixconstitution.git      tip a459d925…
  BEHIND  git@gitlab.com:vasic-digital/HelixConstitution.git          tip a459d925…
  BEHIND  git@gitverse.ru:helixdevelopment/HelixConstitution.git      tip a459d925…
  BEHIND  ssh://git.m3w.org:2222/Helix/constitution.git               tip a459d925…
RESULT: BEHIND-OR-DIVERGED (9 finding(s), 0 undetermined) -- exit 1
```text

Confirmed independently after a real `git fetch --all --prune` (not a stale ref reading): `git rev-list --count refs/remotes/<r>/main..main` = **103** for all five `origin`-class remotes at `59b50c77`, and **104** at the later HEAD `457b2372`. The parity tool covers **9** upstreams — four more than the configured remotes — and all 9 are behind.

What those commits contain, measured:

| Quantity | Value |
| --- | --- |
| Commits | 104 |
| Files changed vs upstream tip | **2,908 files, +142,266 / −8,905** (re-measured at `457b2372`) |
| Tracked item ids named in their messages | 38 (`CON-011` … `CON-…`) |
| Of those, items already **CLOSED** in the tracker | **28** terminal (`Fixed`/`Implemented`/`Completed (→ Fixed.md)`), e.g. `CON-011, CON-020, CON-035, CON-044, CON-066, CON-071, CON-116, CON-122, CON-128, CON-144, CON-256` |

So: **28 items are closed in the tracker on the strength of commits that exist only in one working copy.** A fresh clone of any of the 9 upstreams gets `a459d925` and none of it. §11.4.299 is explicit that "merged is not delivered until pushed", and §11.4.288(B)(1) makes the landing incomplete until every upstream holds it. Verdict: **LOST until pushed** — one `push_all_upstreams.sh --apply` recovers all of it, which is why it ranks #1.

### 5.2 LOST — 8 logical lines hold 16 commits that never reached `main`

`git for-each-ref` finds **77 local branches**; 15 of them, plus 4 worktrees, hold commits not on any upstream `main`. Collapsed to logical lines (the alias branches are duplicates of the same tip):

| Line | Unique commits | Other `main` missing | Verdict | Evidence |
| --- | --- | --- | --- | --- |
| `pr49` | 3 | — | **SUPERSEDED-BY-LANDING, ref stale** | tip `1cebbe16` is the §11.4.301 private-submodule anchor; `Constitution.md` carries §11.4.303 with the same precedence notes → content landed under the renumbered anchor; ref not retired |
| `task/RELEASE-GATE-HOSTED-STATIC-2026-12-01` (= `pr50`) | 4 | 203 | **PARTLY LOST** | clause (H), the evidence dir and the manifest landed — **but one file did not** (see 5.3) |
| `fix/ruff-scripts-four-dirs` | 2 | 270 | **LOST** | ruff 36→0 and pyright 13→0 in `scripts/deps_manifest/`; current `main` re-measures **34 ruff errors** there and **266** across `scripts/` |
| `fix/con-702-deps-decisions-lint` | 1 | 251 | **LOST** | same class; "zero ruff + zero pyright in the 11.4.31 manifest engine" |
| `feat/con-693-ruff-scripts-remainder` | 2 | 287 | **LOST** | "clear the remaining ruff debt in the 14 in-scope subtrees" |
| `fix/con-706-fastcycle-ruff` | 2 | 251 | **LOST** | RUF100/SIM905/BLE001 batch 1+2 |
| `feat/con-691-anchors-gates-ruff-zero` | 1 | 285 | **SUPERSEDED** | the v74 P8 survey classed it "(a) already-merged content re-branched — only an 11-line agent todo file is unique" |
| `fix/con-699-ruff-validation-gates` | 1 | 270 | **SUPERSEDED** | same survey verdict: "the lint work is in `main`; only an 18-line agent todo file is unique" |

Two independent checks make the four "LOST" rows safe to call lost: `git cherry main <branch>` marks every one of their commits `+` (no patch-equivalent in `main`), **and** the end-state test disagrees with the branch's claim — `ruff check scripts/` = 266 errors, `scripts/deps_manifest/` = 34, while the branches assert 0.

The ratchet cannot see this: `cm_python_lint_ratchet.sh` PASSes at `TOTAL 371 <= ceiling 2980`, with per-rule headroom up to 922. A reduction achieved on a branch and never merged is invisible to a ceiling with 8× headroom, which is exactly how 16 commits of remediation evaporate without a single gate going red.

### 5.3 LOST — the one file that makes §11.4.298(H) evidence reachable

| Field | Value |
| --- | --- |
| Promised | `docs/qa/release_gate_hosted_static_2026_12_01/README.md`, committed as "index the hosted-static evidence dir so it is reachable (§11.4.212)" (`0c879120`) |
| Where written | branch `task/RELEASE-GATE-HOSTED-STATIC-2026-12-01`; `docs/qa/release_gate_hosted_static_2026_12_01/convergence_assessment.md` references it as the dir's entry point |
| Exists on `main`? | **no** — `git ls-tree -r --name-only main \| grep release_gate_hosted_static` returns **1** file (`convergence_assessment.md`), the branch returns **2** |
| Tracker | the branch's own item id `ATM-2356` matches **no row** in `docs/workable_items.db` (which keys `CON-NNN`; 638 items, max `CON-673`) |
| Verdict | **LOST** |

This is the worst *shape* of loss in the report: the anchor text landed, the evidence landed, and the index that makes the evidence reachable under §11.4.212 did not. On `main` the evidence dir is an orphan, and nothing red goes off, because "the directory exists" is what any existence check tests.

### 5.4 Backed up, not lost

| Ref class | Count | State |
| --- | --- | --- |
| `backup/*` tags | 8 | each holds 2–15 commits not on `main`, and **all 8 are pushed** (`git ls-remote --tags github \| grep -c backup/` = 8) → recoverable |
| `git stash` | 1 | present, unexamined beyond count; not claimed as lost work |
| worktrees | 22 | **16 of the 22 live under `/tmp` or `~/.cache/claude-tmp`** (ephemeral: 8 and 8), yet **every one of their HEADs is either merged or already counted in 5.2** — verified per worktree with `git rev-list --count github/main..<head>`, which returned 0 for all but the 4 already listed |

The `/tmp` worktree placement is nonetheless a §11.4.207-style durability smell worth fixing separately: had any of them held a unique commit, a tmp reaper would have taken it.

## 6. XR-5 — unreachable code, flags defaulting off, commented-out code

This is the cross-reference that came back **clean**, and the measurements are reported so the negative is credible rather than assumed.

| Probe | Result |
| --- | --- |
| `TODO`/`FIXME`/`XXX`/`HACK` in `scripts/**/*.sh,*py` | **40 hits, 0 real to-dos** — every hit read: each is detector text ("`TODO:` is a NO-OP"), a doc sentence, or a fixture string. No orphaned TODO/FIXME inside shipped logic |
| Non-gate scripts referenced by nothing | **0 of 575** non-gate `.sh`/`.py` files (control: `scripts/release.sh` returns hits, so the scanner sees) |
| Gate scripts never reachable by any runner | **0.** The 27 that no code/registry names by filename are driven by data: 18 by `covenant_propagation_anchors.tsv` (verified: all 115 propagation gate scripts are rows there), and the remaining four (`cm_continuation_doc_insync`, `cm_issue_sync_template_default_off`, `cm_label_sync_core`, `cm_label_sync_render`) are each listed in `config/full_suite_manifest.tsv` |
| `enabled: false` defaults | 2 sites, both in `templates/workable-items-sync.yaml.template`, and **that default is the mandate** (§11.4.300(A) default-off, gate `CM-ISSUE-SYNC-TEMPLATE-DEFAULT-OFF`) — not a hidden feature |
| Zero-byte tracked files | 263, all `.gitkeep` or fixture `expected` markers — legitimate |
| Production path that answers from canned data | none found in `scripts/`; the Jev fixture servers are confined to `tests/jev/` and are classified unit/gate-logic by §11.4.289(I) |

One honest caveat: this probe is static and heuristic. It cannot prove the absence of unreachable code in a 2,900-file diff; it proves the *named* classes are absent, which is the claim made here.

## 7. The ranked list of genuinely-lost work

Ranked by "how completely will this be forgotten, and how bad is it when it is". The top three are the ones that will not be rediscovered by accident.

| # | Finding | Verdict | Where documented as done | Why it is lost | Fix cost |
| --- | --- | --- | --- | --- | --- |
| **1** | **104 commits on `main` are on none of 9 upstreams**, including the closures of **28 terminal items**; 2,908 files, +142k lines | **LOST** | §11.4.299 requires parity; the corpus's own `verify_upstream_parity.sh` exits 1 | a fresh clone of any upstream lacks all of it; 28 items are closed against code no one else has | minutes: `scripts/sync/push_all_upstreams.sh --apply` |
| **2** | **The §11.4.227(A) gate ledger is RED (13 vs baseline 0) and 9 of the 13 are phantom stems** of gates that exist; its own mutation test fails at T6 | **LOST (instrument)** | the deferrals header records an identical 18-phantom retirement on 2026-12-07 | the fix was applied to the register (a comment), not the extractor; slash-groups and `N through M` ranges still truncate — so the metric can never go green and every reader sees a false refusal | small: extend `extract_names` at `gate_ledger.sh:392-400` |
| **3** | **`docs/qa/release_gate_hosted_static_2026_12_01/README.md` never landed**, so §11.4.298(H)'s evidence dir is an orphan on `main` | **LOST** | commit `0c879120` says "index the … dir so it is reachable (§11.4.212)" | the anchor and the evidence landed; only the reachability index did not, and no existence check notices | minutes: land the one file |
| **4** | **Four lint/typing remediation lines (7 commits) never merged**: ruff 36→0 + pyright 13→0 in `scripts/deps_manifest/`, plus CON-693 / CON-706 batches | **LOST** | branch commits assert zero; `main` measures **266** ruff errors (34 in `deps_manifest/`) | the ratchet passes at 371 ≤ 2980, so the reduction never counted; and the branch names cite `CON-687…715`, which are **not tracker items** | merge + re-run ruff |
| **5** | **`specs/001-v74-production-readiness` — 56 of 60 tasks undone, 23 cited deliverables absent** (`ledger_per_gate_custody.py`, `cm_requests_proper_form.sh`, `request_capture.sh`, 6 `p3_*` evidence docs) | **LOST** | tasks.md Status `active`; 0 DB items reference it | an active spec invisible to the tracker; and its checkboxes are themselves stale by 4 (T001–T004 did run) | scope call: re-file as items or retire the spec |
| **6** | **8 deferral rows point at ids that exist nowhere** (`OWED-GATE-156/157/158/159` = the §11.4.287 structural guards; `194/195/196/198` = §11.4.303/§11.4.302 gates) | **LOST** | the TSV claims a "tracked item" | no doc section, no DB row, no gate — mandated anchors (§11.4.287, §11.4.302, §11.4.303) with phantom custody | small: mint the items |
| **7** | **451 deferral rows rest on a doc-only register**; 0 ids resolve in the SSoT, 420 gate names therefore absent from every tracker-derived metric | **LOST (custody)** | §11.4.227(A) requires "a tracked work item" | the ledger's "legal silent debt is CLOSED" claim holds only if a doc section counts as a tracked item — an operator ruling (§11.4.66) is owed | decision + bulk import |
| **8** | **17 landings carry `REVIEW-OWED` and no review exists**; the blocking cause (D20) is recorded `UNCONFIRMED` | **STALLED → LOST** | `docs/qa/release-runbook.md:160` | a runbook row, not an item; nobody owns closing it; the blocker may no longer exist | establish D20's status, then review |
| **9** | **`scripts/speckit/` never created** — 35 unchecked deliverables (`bridge_lifecycle.sh`, `nano_task_decomposer.sh`, `tdd_harness.sh`) | **LOST** | `docs/research/extensions/speckit_superpowers/implementation/CONSTITUTION_INTEGRATION.md` | a 1,000-plus-line integration plan in a research dir, no tracker item, no code | decide: build or close (§11.4.197) |
| **10** | **`docs/proposals/1814-182-model-name-optional.md` awaits an operator decision**, untracked | **STALLED (untracked)** | the file's own `Status: active` | a decision with no item and no `docs/operator_decisions/` row | one operator answer |

Duplicates worth naming so they are not counted twice: #5's T024 and #-§4.3's `CON-645` are the **same** deliverable (`scripts/hooks/request_capture.sh`); #2 and #6 overlap only in that both are custody-graph defects, not in subject.

## 8. What is deliberately NOT in this list

Being strict about the assignment means excluding three classes that look like findings and are not.

- **Excluded — "exists but is undocumented."** Example: the un-tagging of 8 `backup/*` tags, or the 22 worktrees. Real hygiene items, not lost work; the commits are recoverable from pushed tags.
- **Excluded — superseded refs presented as work.** `pr49` (landed as §11.4.303), `feat/con-691` and `fix/con-699` (already-merged content re-branched, only an agent todo file unique). These are un-retired refs, not lost commits; the v74 P8 survey already prescribed "delete" and the deletion was simply not done.
- **Excluded — stale writing about landed work.** `MASTER_TODO` J-15 and `tasks.md` T001–T004 are the inverse error: the work is in the tree and the document says otherwise. They cost time, not capability.

## 9. Reproduction commands

Every number above is re-derivable. Run from the repository root.

```bash
# XR-4 #1 — parity: 9 upstreams, all behind (§11.4.299)
git fetch --all --prune
bash scripts/sync/verify_upstream_parity.sh --repo .          # expect exit 1, RESULT: BEHIND-OR-DIVERGED
git rev-list --count refs/remotes/github/main..main           # 104 at 457b2372
git diff --stat github/main..main | tail -1                   # 2908 files changed
git log --format='%B' github/main..main | grep -oE '\bCON-[0-9]{3}\b' | sort -u | wc -l   # 38

# XR-4 #2 — the 8 unmerged lines
for b in $(git for-each-ref --format='%(refname:short)' refs/heads); do
  n=$(git rev-list --count "github/main..$b"); [ "$n" != 0 ] && echo "$b unique=$n"; done
git cherry main fix/ruff-scripts-four-dirs                     # every row '+' => no patch-equivalent in main
ruff check scripts/ --statistics | tail -2                     # 266 errors on main

# XR-4 #3 — the missing reachability index
git ls-tree -r --name-only main | grep -c 'release_gate_hosted_static'                      # 1
git ls-tree -r --name-only task/RELEASE-GATE-HOSTED-STATIC-2026-12-01 | grep -c 'release_gate_hosted_static'  # 2

# XR-1 — the ledger is red, and why
bash scripts/gates/cm_gate_ledger_ratchet.sh; echo EXIT=$?     # exit 1, unimplemented=13 baseline=0
grep -o 'CM-COVENANT-114-214/215-PROPAGATION' docs/amendment-log/status-summary-constitution.md
ls scripts/gates/cm_covenant_114_214_propagation.sh             # the gate the ledger calls missing

# XR-1 §2.3 — deferral custody
sqlite3 docs/workable_items.db "select count(*) from items where description like '%OWED-GATE%';"   # 2
grep -cE 'OWED-GATE-(156|157|158|159|194|195|196|198)' docs/owed_gate_implementations.md            # 0

# XR-2 / XR-3
grep -c '^- \[ \] T' specs/001-v74-production-readiness/tasks.md                                    # 60 unchecked
ls docs/mission/v75/spec001/                                                                        # 4 tasks DID run
ls scripts/speckit 2>&1                                                                             # absent
git log --grep='REVIEW-OWED' --format='%h %ad %s' --date=short | wc -l                              # 17
python3 -c "import json;print(json.load(open('.claude/settings.json'))['hooks']['UserPromptSubmit'])"

# XR-5 — the clean probes, with their controls
grep -rnE '(TODO|FIXME|XXX|HACK)' --include=*.sh --include=*.py scripts/ | wc -l                    # 40, all detector text
bash scripts/gates/cm_python_lint_ratchet.sh | tail -1                                              # PASS 371 <= 2980
```text

---

**Honest boundary of this report (§11.4.6).** It proves these ten commitments are absent from code, tracker or upstream as measured at `457b2372`. It does not prove they are the *only* such commitments: a written promise that never names a path, a test or a gate is not reachable by any of the five probes above, and no scanner in this report reads prose for intent. Findings #1–#4 are exact and re-runnable; #7 requires an operator reading before it becomes actionable.
