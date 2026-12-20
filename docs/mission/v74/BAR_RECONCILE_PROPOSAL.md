# v74 bar reconciliation (APPROVED 2026-12-20) — the reduced blocking set for the tag

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-20 |
| Last modified | 2026-12-20T14:00:00Z |
| Status | APPROVED 2026-12-20 (D1-D4 decided by the operator, relayed by the conductor, not verbatim); D5-D8 still OPEN. Changes no bar, no tracker row, no id |
| Decision owner | operator |
| Supersedes | nothing. `SCOPE_DECISION.md` (revision 2) and `v74_scope.tsv` stay as they are; the 98-item bar (N_BAR) of the 2026-12-16 decision is NOT edited by this file |
| Companion data | [`bar_reconcile_proposal.tsv`](bar_reconcile_proposal.tsv) — one row per bar item: proposed class, justification, evidence, confidence |
| Anchors | §11.4.290(G) (labelling), §11.4.230(F.3) (release seam, release class), §11.4.40, §11.4.236, §11.4.185, §11.4.6, §11.4.66, §11.4.201 |
| Measured on | `main` = `ad180370` (merge of PR #76), tracker snapshot `docs/workable_items.db` last committed 2026-12-09 |

## Table of contents

- [1. What the operator decided, and what this file does with it](#1-what-the-operator-decided-and-what-this-file-does-with-it)
- [1a. Decisions recorded 2026-12-20 (second round)](#1a-decisions-recorded-2026-12-20-second-round)
- [2. Measured baseline](#2-measured-baseline)
- [3. The proposed blocking set](#3-the-proposed-blocking-set)
- [4. Seams that are not bar items and still block](#4-seams-that-are-not-bar-items-and-still-block)
- [5. Everything else, by class](#5-everything-else-by-class)
- [6. Decisions the operator must take to sign this off](#6-decisions-the-operator-must-take-to-sign-this-off)
- [7. Order of work to the tag](#7-order-of-work-to-the-tag)
- [8. What the changelog must say](#8-what-the-changelog-must-say)
- [9. UNCONFIRMED, honest limits, reproduction](#9-unconfirmed-honest-limits-reproduction)

## 1. What the operator decided, and what this file does with it

Three decisions of 2026-12-20, relayed by the conductor (not verbatim):

1. **A smaller bar.** `helixconstitution-v74` is tagged when the §11.4.40 retest and the §11.4.236 readiness verdict are green and the *blocking* items are closed. The remaining open bar items are listed PROVISIONAL / OVERDUE in the changelog (§11.4.290(G)) and move to v75.
2. **Tag first, QA confirms after.** The §11.4.185 manual QA runs against the tag; its findings become v75 scope.
3. **CON-641 (HLBA-2) is dropped from the bar** and replaced by a MANUAL release-notes step ([`docs/qa/v74_manual_release_notes_step.md`](../../qa/v74_manual_release_notes_step.md)). The eight open decisions D-1..D-8 of the HLBA-2 proposal (branch `task/hlba2-proposal-v2`) become v75 follow-ups.

This file turns decision 1 into a concrete list so the operator can approve one thing. Method: every one of the 98 bar items (`bar=1` in `v74_scope.tsv`) got exactly one proposed class; a class says *how* the item relates to the tag. A cut is justified only from evidence that was read; anything inferred is marked UNCONFIRMED. Terminology: §11.4.290(G) uses PROVISIONAL for work marked done pending verification and OVERDUE for a verification job past its due date; an item that is simply still open is listed in the changelog as owed debt by id, and this file calls that class PROVISIONAL because that is the word of the decision.

## 1a. Decisions recorded 2026-12-20 (second round)

Relayed by the conductor from the operator's answers, not verbatim:

- **D1 APPROVED:** the reduced blocking set as proposed (8 open blockers, 10 closed items re-checked, 27 gated by the retest, 9 engine-path, 3 operator, 1 dropped, 40 provisional). The six promotion candidates (CON-108, 328, 391, 396, 634, 435) stay PROVISIONAL; this closes D8 for them.
- **D2:** land S2 and use the release engine (not the manual path). Consequence for the work order: the ENGINE-PATH class (9 items) now matters for the cut, and S2 landing is on the critical path.
- **D3:** production declared a provisional-eligible release class for v74 only, recorded as a decision, each provisional item listed by id in the changelog.
- **D4:** tag first through the opt-in flag `--qa-after-tag` on `task/release-tag-before-qa`; no waiver; plain `--production` unchanged. Whether that branch is landed and reviewed is UNCONFIRMED here; the cut needs it on `main`.
- **D5, D6, D7: OPEN.** **D8: OPEN for any item other than the six above** (the six stay provisional).

Where section 6 and section 7 below still describe D2(b) or a §11.4.271 waiver, the decisions above govern.

## 2. Measured baseline

Read with `git`, `sqlite3 -readonly` and file reads; no test, gate sweep or runner was run for this file.

| Fact | Value | Source |
| --- | --- | --- |
| Tags | only `helixconstitution-v74-pre-1` and `-pre-2`, both PROVISIONAL, cut by the manual path (release notes by pull request, annotated tag on the merge commit, tag pushed to each upstream, Release objects per forge) | `CHANGELOG.md:33-36`, `git tag --list` |
| Release engine | still refuses every invocation while a `-pre-N` tag is the newest tag (`VER_RELEASE`/`case ... *[!0-9.]*) die 2`); the fix is the unlanded vehicle `task/release-accept-pre-n` (12 commits, tip `1898dcee`, no open pull request); its review state after round 5 is UNCONFIRMED | `scripts/release/release_all.sh:190-196`; `git rev-list --count main..task/release-accept-pre-n` |
| Retest evidence | none: `docs/qa/release-evidence/` holds only `README.md` and two `.TEMPLATE` files | `git ls-tree main docs/qa/release-evidence/` |
| What the engine needs for a FULL label | BOTH `retest-latest.json` and the human `manual-qa-latest.confirmed`, before the cut | `scripts/release/release_all.sh:371-470` |
| Landed since the 12-15 catalogue | PRs #68 (S1/S3 retest-evidence fixes), #69 (doc links), #70 (git-env scrub, CON-653), #71 (review protocol v2, §11.4.276(H)/(I)), #72 (gate timing store), #73 (poppler setup dependency), #74 (env allowlist), #75 (symlink writers, CON-655), #76 (header and manifest gates) | `git log --merges main` |
| Tracker | snapshot of 2026-12-09; eleven PRs merged after it, so statuses lag the code (e.g. CON-653 reads Queued, its fix is PR #70). UNCONFIRMED whether it is also stale in the other direction | `git log -1 -- docs/workable_items.db` |
| Bar at 12-09 snapshot | 98 items: 10 closed (Fixed 8, Completed 1, Obsolete 1), 88 open (71 Queued, 11 In progress, 3 Operator-blocked, 2 Reopened, 1 Ready for testing) | `sqlite3 -readonly` over the `bar=1` ids |

## 3. The proposed blocking set

**8 open items block the tag** (2 need new work, 5 are expected to close by evidence only, 1 is the retest itself), plus **10 already-closed items** whose closure evidence must still resolve at the candidate commit. Every other open bar item is non-blocking (section 5). The real size of the blocking set is decided by the retest, which is the discoverer (§11.4.238): see class `GATED-BY-RETEST`.

### 3.1 Class BLOCK — new work needed before the tag (2)

| id | Type | Sev | Status 12-09 | Why (evidence in the TSV) |
| --- | --- | --- | --- | --- |
| `CON-585` | Bug | high | Queued | High-severity security: the secret scanners return a false PASS (a tag pointing straight at a blob/tree is skipped; forced log options and whitespace in --log-opts defeat the scan). v74 ships these scanners and a release cites a clean scan, so the claim would be false. No vehicle for either was found on any local branch. |
| `CON-586` | Bug | high | Queued | High-severity security: the secret scanners return a false PASS (a tag pointing straight at a blob/tree is skipped; forced log options and whitespace in --log-opts defeat the scan). v74 ships these scanners and a release cites a clean scan, so the claim would be false. No vehicle for either was found on any local branch. |

### 3.2 Class BLOCK-VERIFY — expected to close on captured evidence, no new code (5)

Each is a claim "main passes X". The proposal is to RUN X on the candidate commit and attach the output; if X fails the item becomes class BLOCK.

| id | Type | Sev | Status 12-09 | Why (evidence in the TSV) |
| --- | --- | --- | --- | --- |
| `CON-086` | Bug | medium | In progress | full-suite --verify-manifest must exit 0 before the retest can start (MANIFEST-MISMATCH ends the run). Manifest rows were added by 18d04c71, 837cf60a and PR #76; verify at the candidate. |
| `CON-158` | Bug | high | In progress | High-severity data-safety: meta_test_verification.sh renamed a submodule and edited a tracked gate in place. It is a heavy-tier row of the full-suite manifest (config/full_suite_manifest.tsv:989), so --include-heavy runs it; a tool that dirties the tree during the retest ends the run PARTIAL-DIRTY-TREE. Fix rounds 5-6 are recorded in docs/qa/con146_con147_con158_fix_round6_2026_11_11.txt; verify the fix is on main. |
| `CON-402` | Bug | high | In progress | High-severity data-safety class (ambient git variables redirect a write into a foreign repository); the whole-class scrub landed with CON-653. Closes with the same census evidence plus the item's own regression test. |
| `CON-653` | Bug | high | Queued | main must pass its own git-env census; PR #70 (merged 2026-12-17) scrubbed the class but the tracker still says Queued. Closes by one census run on the candidate with captured output. |
| `CON-654` | Bug | medium | Queued | A registered gate (cm_oracle_strategy_named_and_independent) was permanently RED at the 2026-12-07 measurement, so a PASS-FULL retest or a green readiness is impossible while it stays RED. Gate PRs #72-#76 landed since; re-run this one gate and record the verdict. |

### 3.3 Class BLOCK-RETEST — the seam itself (1)

| id | Type | Sev | Status 12-09 | Why (evidence in the TSV) |
| --- | --- | --- | --- | --- |
| `CON-642` | Bug | medium | Queued | The tag's own precondition: no §11.4.40 retest record exists for any v74 candidate (docs/qa/release-evidence holds only TEMPLATE files). Closed by running the retest on the candidate and recording PASS-FULL. |

### 3.4 Class CLOSED — precondition re-check (10)

`CON-423`, `CON-425`, `CON-450`, `CON-453`, `CON-539`, `CON-590`, `CON-591`, `CON-624`, `CON-669`, `CON-674`. Closed at the 12-09 snapshot (CON-669 Obsolete, CON-624 Completed, the rest Fixed). Re-check: each closure evidence path still resolves at the candidate commit and no `Reopened` event exists since. UNCONFIRMED: the closure evidence was not re-read for this file.

## 4. Seams that are not bar items and still block

The operator's decision names the retest and readiness; the engine, the constitution and the plan add more. None of these is relaxed by a smaller bar.

| Seam | Requirement | State at `ad180370` |
| --- | --- | --- |
| §11.4.40 retest | `run_full_suite.sh --include-heavy` ends `RESULT: PASS-FULL`, exit 0, on a clean tree with every submodule initialised and a fresh §11.4.46 recent-work artefact; recorded for the candidate commit. `PASS-FULL-WITH-KNOWN` is not a retest. After it nothing but generated documents may change | NOT DONE; last recorded suite state 31 pass / 7 fail (`docs/superpowers/plans/2026-12-07-v74-production-release.md:150`) |
| §11.4.236 readiness | a candidate-fingerprinted verdict; README badges: none red or orange (operator rule R17 in the plan's Global Constraints) | NOT COMPUTED; badge colours UNCONFIRMED |
| §11.4.299 parity | the tag and `main` read back on EVERY declared upstream of the root and each own submodule, per upstream, after the release-notes pull request merges | UNCONFIRMED (`scripts/sync/verify_upstream_parity.sh --fleet` not run here) |
| §11.4.129 | no open huge blocker | none recorded; UNCONFIRMED |
| Independent digests | `scripts/release/lib/require_independent_digests.sh --root .` exit 0 | not run |
| §11.4.298 | product gate state of this repository (a governance and tooling repository, no flashed hardware): which state applies is not recorded | UNCONFIRMED; operator decision D7 |
| Release path | either the engine accepts `-pre-N` (S2 landed) or the cut follows the pre-1/pre-2 manual path | decision D2 |
| Catalogue and release notes | current catalogue ([`docs/qa/v74_manual_qa_catalogue.md`](../../qa/v74_manual_qa_catalogue.md), revision 6) and the manual release-notes step ([`docs/qa/v74_manual_release_notes_step.md`](../../qa/v74_manual_release_notes_step.md)) | drafted by this change |
| Changelog entry | `helixconstitution-v74` entry with VERIFIED, PROVISIONAL, REOPENED, OVERDUE as separate lists (§11.4.290(G)) | NOT WRITTEN |

## 5. Everything else, by class

None of these blocks the tag. All stay open and tracked (§11.4.261(D), §11.4.197); none is closed or edited by this file.

### 5.1 GATED-BY-RETEST (27) — blocks only if the retest fails, hangs or leaks on it

`CON-030`, `CON-098`, `CON-124`, `CON-125`, `CON-126`, `CON-150`, `CON-151`, `CON-152`, `CON-153`, `CON-166`, `CON-167`, `CON-168`, `CON-169`, `CON-174`, `CON-175`, `CON-261`, `CON-290`, `CON-292`, `CON-293`, `CON-294`, `CON-325`, `CON-326`, `CON-492`, `CON-552`, `CON-632`, `CON-257`, `CON-656`.

Defects of the full-suite harness or of suites it runs. The cut: a defect that does not surface in the PASS-FULL run does not make the tag wrong. The risk is the other direction: any FAIL, hang or leak in the run is root-caused (§11.4.292) and fixed, and the item then moves to class BLOCK. Host-safety members to watch during the run: `CON-152` (CPU spin after a group TERM, leaks up to 334 MB of work directory on KILL), `CON-325` (host tmux scope hits `pids.max`), `CON-656` (a mutation test survived `timeout 90` for 4 h at 98% CPU), `CON-632` (Go engine tests block over 300 s when TMPDIR is on a particular mount). `CON-257` (REOPENED): promote to BLOCK if the retest log contains `NOTE SKIPPED` from a review_record suite, because a skipped proof leg read as PASS would make the PASS-FULL claim untrue.

### 5.2 ENGINE-PATH (9) — matters only if the cut uses `scripts/release.sh`

`CON-416`, `CON-417`, `CON-479`, `CON-485`, `CON-512`, `CON-513`, `CON-516`, `CON-517`, `CON-595`.

Defects of the release tooling. Under the manual path (decision D2) the engine does not run, so they do not block; under the engine path the real dry run exposes each and any that reproduces becomes BLOCK. `CON-479` and `CON-485` (GitVerse release leg) are handled by decision D5: the cut excludes that leg and records SKIP-with-reason.

### 5.3 OPERATOR (3) — a decision or act only the operator can make

`CON-498`, `CON-574`, `CON-645`. They do not change the build. `CON-574` (credential rotation in other own-org repositories) is security-urgent regardless of the tag date. Each is listed in the changelog as owed.

### 5.4 DROPPED (1)

`CON-641`: replaced by the manual release-notes step, by decision 3. It remains an open tracked item (nothing is closed by this file) and its follow-ups D-1..D-8 go to v75. The release notes MUST NOT claim SLSA Build Level 2; the current level is L0 (`docs/security/SLSA_LEVEL.md`).

### 5.5 PROVISIONAL (40) — listed in the changelog, moved to v75

`CON-034`, `CON-036`, `CON-047`, `CON-085`, `CON-108`, `CON-112`, `CON-123`, `CON-133`, `CON-139`, `CON-163`, `CON-254`, `CON-070`, `CON-328`, `CON-391`, `CON-396`, `CON-435`, `CON-446`, `CON-449`, `CON-454`, `CON-455`, `CON-456`, `CON-497`, `CON-519`, `CON-521`, `CON-524`, `CON-541`, `CON-578`, `CON-587`, `CON-589`, `CON-593`, `CON-600`, `CON-622`, `CON-255`, `CON-634`, `CON-640`, `CON-643`, `CON-650`, `CON-665`, `CON-667`, `CON-668`.

Medium and low severity items that neither make the tag's claim false nor make the build wrong for QA. This is the class the 2026-12-07 scope decision called `DEFER-V75-BACKLOG`, now applied to what is left of the 98. Six are flagged PROMOTE-CANDIDATE because they are data-safety or security items at medium severity and the blocking criteria given for this proposal list such items: `CON-108`, `CON-328`, `CON-391`, `CON-396`, `CON-435`, `CON-634`. They are kept provisional here because each has a narrow trigger or may already be covered; the operator decides (D8). `CON-255` is REOPENED and goes in the REOPENED list.

## 6. Decisions the operator must take to sign this off

| # | Decision | Why it cannot be an agent's | Recommendation |
| --- | --- | --- | --- |
| D1 | Approve this blocking set (8 open + 10 re-checked) and the class of every row in the TSV | it narrows an operator-decided 98-item bar | approve; edit single rows if wanted |
| D2 | Release path | engine vs manual cut | **DECIDED 2026-12-20: land S2 (`task/release-accept-pre-n`) and cut with the release engine; not the manual path.** The S2 review follow-ups (F1-F12) stay owed work on the way to the cut |
| D3 | Release class of `helixconstitution-v74` | class declarations are operator DATA | **DECIDED 2026-12-20: production is declared a provisional-eligible release class FOR v74 ONLY** (§11.4.230(F.3)(2), §11.4.290(G)), a recorded decision, not a waiver; every provisional item is listed by id in the changelog; it is not a standing class and v75 must be declared again |
| D4 | Ordering of the §11.4.185 record | engine refuses the FULL label without the human record | **DECIDED 2026-12-20: tag first through an opt-in engine flag `--qa-after-tag` (branch `task/release-tag-before-qa`, unlanded at the time of writing, its landing and review state UNCONFIRMED); no waiver; plain `--production` is unchanged and still needs the human record before the cut.** With the flag the retest record, readiness, an empty huge-blocker register and upstream parity are still required; only the human record follows the tag, via `--confirm-manual-qa` or by hand |
| D5 | GitVerse release leg: SKIP-with-reason at the cut (`--platforms` without it, or manual Release objects without it), tag still pushed to the GitVerse git remote and parity-read-back | it drops a platform from a release | approve |
| D6 | Operator acts: confirm or change the CON-498 answer; rotate (CON-574); arm the capture hook (CON-645) | §11.4.66, §11.4.10, §11.4.287 | answer CON-498 now (one line); CON-574 is independent of the tag |
| D7 | §11.4.298 state for this repository (no flashed hardware): N/A by recorded decision, or a named state | not recorded anywhere I read | decide |
| D8 | Promote any of the six PROMOTE-CANDIDATE rows to BLOCK | severity judgement | (D1 of 2026-12-20 kept all six PROVISIONAL; reopen only on a new finding) was: promote `CON-108` and `CON-391` only if reproduced in one cheap check; otherwise keep provisional |

## 7. Order of work to the tag

1. Operator signs D1-D7 (this file, one sitting).
2. Refresh the tracker and `docs/CONTINUATION.md` to current `main` (statuses lag eleven PRs). Agent.
3. In parallel: BLOCK items `CON-585`, `CON-586` (new fix + review); BLOCK-VERIFY runs for `CON-653`, `CON-402`, `CON-654`, `CON-086`, `CON-158` (one run each, output attached); land the release-notes pull request (catalogue revision 6, manual step, changelog entry).
4. Quiet host: refresh the §11.4.46 recent-work artefact, then the §11.4.40 full retest (`--include-heavy`) on the clean candidate; any failure is root-caused and fixed, and the run repeats on the new commit (a retest covers only its own commit).
5. §11.4.236 readiness sweep, README badges, independent digests, parity.
6. Cut per D2 (S2 landed, engine, `--production --qa-after-tag` per D4, class per D3); read the tag and every Release object back per upstream (§11.4.299).
7. Operator runs the QA catalogue against the tag and records the human confirmation (`--confirm-manual-qa` or by hand); findings become v75.

Step 4 is the critical path: no fix landing after the retest may touch code (only generated documents), or the retest must run again.

## 8. What the changelog must say

One entry `helixconstitution-v74` with, as separate lists: **VERIFIED** (the BLOCK and BLOCK-VERIFY items with their evidence, the retest record), **PROVISIONAL** (landed pull requests carrying GO-with-follow-ups, with their open follow-ups), **REOPENED** (`CON-255`, `CON-257`, and any item the retest reopens; the pre-2 entry also lists `CON-651`, which is not in the bar), **OVERDUE** (verification jobs past due; UNCONFIRMED until the ledger is read), and an **Owed** list naming every open bar item by id with its class (88 at the 12-09 snapshot; the 8 blocking items are closed by then). It states the release class (D3), the QA ordering exception (D4), the skipped GitVerse leg (D5), that the §11.4.185 record is pending, and the supply-chain statement of the manual release-notes step. It carries no bare "N done" (§11.4.290(F)).

## 9. UNCONFIRMED, honest limits, reproduction

- The tracker is the 12-09 snapshot. Counts are of that snapshot; the refresh in step 2 may move items between classes.
- No per-item body was read for the 40 PROVISIONAL and 27 GATED rows; the cut for those is by recorded severity, title and surface, the same heuristic and the same limit as `SCOPE_DECISION.md` section 9.
- Whether the fixes for the five BLOCK-VERIFY items are all on `main` was not run; the classification expects yes and the verification decides.
- The review state of `task/release-accept-pre-n` after round 5 is UNCONFIRMED; the open vehicles (id allocator, dynamic limits, Jev calibration, gate vehicles) are not in the proposed blocking set. The id allocator is not a bar item; items owed without ids (S2 and others) are not minted here.
- A smaller bar ships a tag whose own sentence is weaker than the 34-item bar of `SCOPE_DECISION.md`: it can state that the retest and readiness are green and the blocking items closed, and nothing about the 88 minus 8 open items except that they are listed.
- This file is a proposal; if signed off, the operator's decision (not this file) is the record, and the bar document and tracker are changed by a separate, reviewed change.

Reproduce the class counts: `awk -F'\t' 'NR>1{print $5}' docs/mission/v74/bar_reconcile_proposal.tsv | sort | uniq -c`; the status column is `sqlite3 -readonly docs/workable_items.db "select atm_id,status from items"` joined on the `bar=1` rows of `v74_scope.tsv`.
