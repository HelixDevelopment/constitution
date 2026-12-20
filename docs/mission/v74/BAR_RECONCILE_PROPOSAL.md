# v74 bar reconciliation (APPROVED 2026-12-20) — the reduced blocking set for the tag

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-20 |
| Last modified | 2026-12-20T14:00:34Z |
| Status | APPROVED 2026-12-20 with the round-1 review amendments (D1-D4 and D8 decided by the operator, relayed by the conductor, not verbatim); CON-516, CON-517 and CON-435 decided and CON-459 added (all 2026-12-20); D5-D7 still OPEN. Changes no bar, no tracker row, no id |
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

- **D1 APPROVED:** the reduced blocking set (first count: 8 open blockers, 10 closed items re-checked, 27 gated by the retest, 9 engine-path, 3 operator, 1 dropped, 40 provisional). The six promotion candidates (CON-108, 328, 391, 396, 634, 435) stayed PROVISIONAL at that point.
- **D2:** land S2 and use the release engine (not the manual path). Consequence for the work order: the ENGINE-PATH class now matters for the cut, and S2 landing is on the critical path.
- **D3:** production declared a provisional-eligible release class for v74 only, recorded as a decision, each provisional item listed by id in the changelog. It covers PROVISIONAL-DONE work and open Owed items only: entries of the (E.3) classes (L1), (L6) and (L7) never ride open in any class (§11.4.230(F.3)(2)); see section 4.
- **D4:** tag first through the opt-in flag `--qa-after-tag` on `task/release-tag-before-qa`; no waiver; plain `--production` unchanged. Whether that branch is landed and reviewed is UNCONFIRMED here; the cut needs it on `main`.
- **D8 DECIDED (the scanner and security class, round-1 review F1 and F2):** CON-454, CON-455, CON-589, CON-650 and CON-446 join the blocking set as class BLOCK, fixed before the tag; with CON-585 and CON-586 that is 7 scanner and security blockers. The operator's D1 decision kept the six promotion candidates PROVISIONAL; of them CON-108, CON-328, CON-391, CON-396 and CON-634 stay PROVISIONAL, and CON-435 is now BLOCK-VERIFY (below).
- **DECIDED (operator answer of 2026-12-20, relayed, not verbatim; the three were moved by round-1 review, not by the operator, and the operator then confirmed them):** CON-516 and CON-517 are BLOCK (moved from ENGINE-PATH, review F3: a dry run cannot expose them and the engine path was chosen), and CON-435 is BLOCK-VERIFY (its fix is landed, review F10). The reviewer's note stands that the QA-22 per-push-URL loop runs only after the tag, so it detects a bad push and does not prevent it; the operator chose to block CON-516 rather than accept the loop as a compensating control.
- **CON-459 ADDED to the blockers (operator answer of 2026-12-20, relayed, not verbatim):** CON-459 (Task, low, Queued; the CON-435 class census covers replace refs only, not grafts, shallow, attributes or textconv) is OUTSIDE the 98-item bar and in the same scanner class as the D8 members. It is a BLOCK row outside the bar (TSV class `BLOCK-OUTSIDE-BAR`), listed in section 3.5, fix before the tag, and counted separately from the 98.
- **D5, D6, D7: OPEN.**

**Counts after these decisions (98 bar items = 10 + 9 + 6 + 1 + 7 + 27 + 3 + 1 + 34, plus 1 item outside the bar):** CLOSED 10; BLOCK 9 (`CON-585`, `CON-586`, `CON-454`, `CON-455`, `CON-589`, `CON-650`, `CON-446`, `CON-516`, `CON-517`); BLOCK-VERIFY 6 (`CON-653`, `CON-402`, `CON-654`, `CON-086`, `CON-158`, `CON-435`); BLOCK-RETEST 1 (`CON-642`); so **16 open blockers inside the bar, all decided, none proposed**; GATED-BY-RETEST 27; ENGINE-PATH 7; OPERATOR 3; DROPPED 1; PROVISIONAL 34. Open inside the bar 88 = 16 + 27 + 7 + 3 + 1 + 34. **Plus `CON-459`, outside the 98 count, as a BLOCK: 17 open blockers in all (16 inside the bar and 1 outside it).** The TSV has 99 data rows: the 98 bar items and the one bar-external row.

Where section 6 and section 7 below still describe a manual path or a §11.4.271 waiver, the decisions above govern.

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

**17 open items block the tag**: 16 inside the 98-item bar (9 need new work, 6 are expected to close by evidence only, 1 is the retest itself; all 16 decided) and `CON-459` outside the bar (section 3.5). In addition there are **10 already-closed items** whose closure evidence must be re-read at the evidence class the defect needs. Every other open bar item is non-blocking (section 5). The real size of the blocking set is decided by the retest, which is the discoverer (§11.4.238): see class `GATED-BY-RETEST`.

### 3.1 Class BLOCK — new work needed before the tag (9)

| id | Type | Sev | Status 12-09 | Why (evidence in the TSV) |
| --- | --- | --- | --- | --- |
| `CON-446` | Bug | medium | Queued | Operator decision D8 of 2026-12-20 (relayed, not verbatim): the scanner/security false-negative class blocks the tag, all five added members fix before tag. land_vehicle step 6b runs the drift-check scripts from the vehicle head, so a vehicle can weaken the check it is judged by (§11.4.240 producer/verifier; round-1 review F2, body read). |
| `CON-454` | Bug | medium | Queued | Operator decision D8 of 2026-12-20 (relayed, not verbatim): the scanner/security false-negative class blocks the tag, all five added members fix before tag. gitleaks_run_scan.sh runs `gitleaks detect` without `-m`, so a secret added only in a merge commit is never scanned; this repository lands everything through merge commits (round-1 review F1, body read, graded important). |
| `CON-455` | Bug | medium | Queued | Operator decision D8 of 2026-12-20 (relayed, not verbatim): the scanner/security false-negative class blocks the tag, all five added members fix before tag. .git/info/grafts and .git/shallow hide history and the CON-435 fix (GIT_NO_REPLACE_OBJECTS) does not disable them; a clean scan can be a false PASS (round-1 review F1, body read, graded important). |
| `CON-516` | Bug | medium | Queued | Round-1 review F3 (body read), reclassified from ENGINE-PATH to BLOCK because the real dry run cannot expose it, and the engine path was chosen (D2). `tag_and_release.sh` verifies with `git ls-remote <remote>` (the fetch URL) while `git push` uses the push URL; a remote whose fetch and push URLs differ makes the read-back read a different server than was pushed to and pass silently. No existing step read the tag back per push URL; QA-22 now does. DECIDED BLOCK by the operator 2026-12-20. |
| `CON-517` | Bug | medium | Queued | Round-1 review F3 (body read), reclassified from ENGINE-PATH to BLOCK because the real dry run cannot expose it, and the engine path was chosen (D2). The defect IS the dry run: `tag_and_release.sh --dry-run` skips the auth check, the repository-id de-duplication and the token check and prints `RESULT: OK dry-run` before any platform check; SCOPE_DECISION.md named it a tag falsifier. DECIDED BLOCK by the operator 2026-12-20. |
| `CON-585` | Bug | high | Queued | High-severity security: the secret scanners return a false PASS (a tag pointing straight at a blob/tree is skipped; forced log options and whitespace in --log-opts defeat the scan). v74 ships these scanners and a release cites a clean scan, so the claim would be false. No vehicle for either was found on any local branch. |
| `CON-586` | Bug | high | Queued | High-severity security: the secret scanners return a false PASS (a tag pointing straight at a blob/tree is skipped; forced log options and whitespace in --log-opts defeat the scan). v74 ships these scanners and a release cites a clean scan, so the claim would be false. No vehicle for either was found on any local branch. |
| `CON-589` | Bug | medium | Queued | Operator decision D8 of 2026-12-20 (relayed, not verbatim): the scanner/security false-negative class blocks the tag, all five added members fix before tag. the scanner self-check ignores GITLEAKS_CONFIG, so the self-check can pass while the real run uses a different configuration (round-1 review F1). |
| `CON-650` | Bug | medium | Queued | Operator decision D8 of 2026-12-20 (relayed, not verbatim): the scanner/security false-negative class blocks the tag, all five added members fix before tag. install.sh downloads setup.sh from a raw URL and executes it with no digest pin: a supply-chain item (round-1 review F2, body read). |

### 3.2 Class BLOCK-VERIFY — expected to close on captured evidence, no new code (6)

Each is a claim "main passes X". The proposal is to RUN X on the candidate commit and attach the output; if X fails the item becomes class BLOCK.

| id | Type | Sev | Status 12-09 | Why (evidence in the TSV) |
| --- | --- | --- | --- | --- |
| `CON-086` | Bug | medium | In progress | full-suite --verify-manifest must exit 0 before the retest can start (MANIFEST-MISMATCH ends the run). Manifest rows were added by 18d04c71, 837cf60a and PR #76; verify at the candidate. |
| `CON-158` | Bug | high | In progress | High-severity data-safety: meta_test_verification.sh renamed a submodule and edited a tracked gate in place. It is a heavy-tier row of the full-suite manifest (config/full_suite_manifest.tsv:989), so --include-heavy runs it; a tool that dirties the tree during the retest ends the run PARTIAL-DIRTY-TREE. Fix rounds 5-6 are recorded in docs/qa/con146_con147_con158_fix_round6_2026_11_11.txt; verify the fix is on main. |
| `CON-402` | Bug | high | In progress | High-severity data-safety class (ambient git variables redirect a write into a foreign repository); the whole-class scrub landed with CON-653. Closes with the same census evidence plus the item's own regression test. |
| `CON-435` | Bug | medium | In progress | Round-1 review F10: the fix is landed (2ad83e18, an ancestor of this branch) with a recorded live RED to GREEN 8/8. Verify on the candidate: one run, output attached, or close with that evidence. Operator decision D1 kept it out of the hard blockers; it is listed with the verify runs because it needs no new code. |
| `CON-653` | Bug | high | Queued | main must pass its own git-env census; PR #70 (merged 2026-12-17) scrubbed the class but the tracker still says Queued. Closes by one census run on the candidate with captured output. |
| `CON-654` | Bug | medium | Queued | A registered gate (cm_oracle_strategy_named_and_independent) was permanently RED at the 2026-12-07 measurement, so a PASS-FULL retest or a green readiness is impossible while it stays RED. Gate PRs #72-#76 landed since; re-run this one gate and record the verdict. |

### 3.3 Class BLOCK-RETEST — the seam itself (1)

| id | Type | Sev | Status 12-09 | Why (evidence in the TSV) |
| --- | --- | --- | --- | --- |
| `CON-642` | Bug | medium | Queued | The tag's own precondition: no §11.4.40 retest record exists for any v74 candidate (docs/qa/release-evidence holds only TEMPLATE files). Closed by running the retest on the candidate and recording PASS-FULL. |

### 3.4 Class CLOSED — precondition re-check (10)

`CON-423`, `CON-425`, `CON-450`, `CON-453`, `CON-539`, `CON-590`, `CON-591`, `CON-624`, `CON-669`, `CON-674`. Closed at the 12-09 snapshot (CON-669 Obsolete, CON-624 Completed, the rest Fixed). Re-check: no `Reopened` event exists since, and the closure evidence is re-read at the evidence class the defect needs (§11.4.226: a runtime or user-visible defect needs runtime-class evidence; a path that merely resolves proves a file exists, not that the fix holds). An item whose evidence is below that class is listed under PROVISIONAL, with its verification job named, not under VERIFIED. UNCONFIRMED: the closure evidence was not re-read for this file.

### 3.5 Class BLOCK-OUTSIDE-BAR — one item that is not in the 98 (1)

| id | Type | Sev | Status 12-09 | Why (evidence in the TSV) |
| --- | --- | --- | --- | --- |
| `CON-459` | Task | low | Queued | OUTSIDE the 98-item bar (`v74_scope.tsv` line 345, class `DEFER-V75-TASK`) and ADDED to the blockers by the operator on 2026-12-20 (relayed, not verbatim): same secret-scanner class as the D8 members; the CON-435 class census covers replace refs only, not grafts, shallow, attributes or textconv (CON-435 review F6). Fix before the tag. It is not counted in the 98 or the 88. Its row is not a change to the bar document, which stays as it is. |

## 4. Seams that are not bar items and still block

The operator's decision names the retest and readiness; the engine, the constitution and the plan add more. None of these is relaxed by a smaller bar.

| Seam | Requirement | State at `ad180370` |
| --- | --- | --- |
| §11.4.40 retest | `run_full_suite.sh --include-heavy` ends `RESULT: PASS-FULL`, exit 0, on a clean tree with every submodule initialised and a §11.4.46 recent-work artefact whose verdict is PASS (or the accepted skip form), not merely fresh: `CON-642`'s own body measured that verdict as FAIL (7 non-PASS tests owned by CON-015, CON-016, CON-044, CON-066, CON-614, CON-144, CON-631; most of these now read fixed or implemented in the tracker snapshot, UNCONFIRMED); recorded for the candidate commit. `PASS-FULL-WITH-KNOWN` is not a retest. After it nothing but generated documents may change | NOT DONE; last recorded suite state 31 pass / 7 fail (`docs/superpowers/plans/2026-12-07-v74-production-release.md:153`) |
| §11.4.236 readiness | a candidate-fingerprinted verdict; README badges: none red or orange (operator rule R17 in the plan's Global Constraints) | NOT COMPUTED; badge colours UNCONFIRMED |
| §11.4.299 parity | the tag and `main` read back on EVERY declared upstream of the root and each own submodule, per upstream, after the release-notes pull request merges | UNCONFIRMED (`scripts/sync/verify_upstream_parity.sh --fleet` not run here) |
| §11.4.129 | no open huge blocker | none recorded; UNCONFIRMED |
| Independent digests | `scripts/release/lib/require_independent_digests.sh --root .` exit 0 | not run |
| §11.4.298 | product gate state of this repository (a governance and tooling repository, no flashed hardware): which state applies is not recorded | UNCONFIRMED; operator decision D7 |
| Release path | the engine accepts `-pre-N` (S2 landed) and the cut is `--production --qa-after-tag` (decisions D2 and D4); until S2 and the flag are on `main` the engine refuses | decided; S2 and `task/release-tag-before-qa` landing UNCONFIRMED; the engine branch also needs its own round-2 fixes (a zero-byte huge-blocker register is refused; an earlier PENDING tag is refused by the F-chain check) before it will cut |
| §11.4.230(F.3)(2) | in a provisional-eligible class (D3) the entries of (E.3) classes (L1) no live verdict, (L6) retest not passed, (L7) unmet §11.4.260 invariant never ride open; an open (L7) entry blocks every class. Candidates to decide before the cut: `CON-668` (two §11.4.27 test types PARTIAL) may be an unmet §11.4.260 testability invariant | UNCONFIRMED whether an (E.3) ledger exists for this repository; if none exists, say so in the changelog, and treat `CON-668` as an (L7) candidate to be decided by the operator, not silently provisional |
| Huge-blocker register | `docs/qa/release-evidence/huge_blockers.tsv` present, with its header row `id<TAB>status<TAB>summary` and no open rows (the engine is meant to refuse an absent, zero-byte or malformed file; at engine commit `e67e810e` it accepts a zero-byte file, and the round-2 engine fix is UNCONFIRMED until it lands; a header-only file with no open rows is the intended valid state; written by the operator, never seeded by an agent) | not created; UNCONFIRMED |
| Catalogue and release notes | current catalogue ([`docs/qa/v74_manual_qa_catalogue.md`](../../qa/v74_manual_qa_catalogue.md), revision 9 or later) and the manual release-notes step ([`docs/qa/v74_manual_release_notes_step.md`](../../qa/v74_manual_release_notes_step.md)) | drafted by this change; the catalogue is at revision 10 on this branch |
| Changelog entry | `helixconstitution-v74` entry with VERIFIED, PROVISIONAL, REOPENED, OVERDUE as separate lists (§11.4.290(G)) | NOT WRITTEN |

## 5. Everything else, by class

None of these blocks the tag. All stay open and tracked (§11.4.261(D), §11.4.197); none is closed or edited by this file.

### 5.1 GATED-BY-RETEST (27) — blocks only if the retest fails, hangs or leaks on it

`CON-030`, `CON-098`, `CON-124`, `CON-125`, `CON-126`, `CON-150`, `CON-151`, `CON-152`, `CON-153`, `CON-166`, `CON-167`, `CON-168`, `CON-169`, `CON-174`, `CON-175`, `CON-261`, `CON-290`, `CON-292`, `CON-293`, `CON-294`, `CON-325`, `CON-326`, `CON-492`, `CON-552`, `CON-632`, `CON-257`, `CON-656`.

Defects of the full-suite harness or of suites it runs. The cut: a defect that does not surface in the PASS-FULL run does not make the tag wrong. The risk is the other direction: any FAIL, hang or leak in the run is root-caused (§11.4.292) and fixed, and the item then moves to class BLOCK. Host-safety members to watch during the run: `CON-152` (CPU spin after a group TERM, leaks up to 334 MB of work directory on KILL), `CON-325` (host tmux scope hits `pids.max`), `CON-656` (a mutation test survived `timeout 90` for 4 h at 98% CPU), `CON-632` (Go engine tests block over 300 s when TMPDIR is on a particular mount). `CON-257` (REOPENED): promote to BLOCK if the retest log contains `NOTE SKIPPED` from a review_record suite, because a skipped proof leg read as PASS would make the PASS-FULL claim untrue.

Host-safety handling of those members during the `--include-heavy` run (round-1 review F12): the suite runner runs each unit under `nice -n 15 ionice -c3` in its own session with its own timer (default 900 s, doubled for the run_all unit and for the Go units, `scripts/run_full_suite.sh:179`) and kills leaked token-holding processes; that, not watching the host, is the mitigation. Whether it defeats the CON-656 mechanism (a mutation test that survived `timeout 90` for about 4 hours at 98% CPU, load 41.76 on 16 cores; heavy row at `config/full_suite_manifest.tsv:813`) is UNCONFIRMED, because the cause of CON-656 is not established. Before the run check §12 headroom: free memory against the 60% ceiling, and `pids.current` against `pids.max` of the session scope (CON-325). If any unit outlives its timer, stop only the processes that run started, by their own process group (never `pkill` by name, §11.4.196(D), §11.4.263), record the unit and its CON id as a finding, and do not restart the run on a loaded host.

### 5.2 ENGINE-PATH (7) — matter for the cut because the engine path was chosen (D2)

`CON-416`, `CON-417`, `CON-479`, `CON-485`, `CON-512`, `CON-513`, `CON-595`.

Defects of the release tooling. Decision D2 (2026-12-20) chose the engine path, so each is checked by the real dry run and by the per-push-URL tag read-back of catalogue QA-22; any that reproduces becomes BLOCK. `CON-516` and `CON-517` were in this class and are now decided blockers (section 1a, review F3, operator answer of 2026-12-20): `CON-517` is the dry run itself (the dry run skips the auth check, the repository-id de-duplication and the token check and prints `RESULT: OK dry-run` before any platform check), so a dry run cannot expose it; `CON-516` verifies with `git ls-remote <remote>` (the fetch URL) while the push goes to the push URL, so the read-back can read a different server than the one pushed to. `CON-521` (the vehicle for this class) is PROVISIONAL; whether it lands before the cut is UNCONFIRMED. `CON-479` and `CON-485` (GitVerse release leg) are handled by decision D5, still open: the proposal is that the cut excludes that leg and records SKIP-with-reason.

### 5.3 OPERATOR (3) — a decision or act only the operator can make

`CON-498`, `CON-574`, `CON-645`. They do not change the build. `CON-574` (credential rotation in other own-org repositories) is security-urgent regardless of the tag date. Each is listed in the changelog as owed.

### 5.4 DROPPED (1)

`CON-641`: replaced by the manual release-notes step, by decision 3. It remains an open tracked item (nothing is closed by this file) and its follow-ups D-1..D-8 go to v75. The release notes MUST NOT claim SLSA Build Level 2; the current level is L0 (`docs/security/SLSA_LEVEL.md`).

### 5.5 PROVISIONAL (34) — listed in the changelog's Owed list, moved to v75

`CON-034`, `CON-036`, `CON-047`, `CON-085`, `CON-108`, `CON-112`, `CON-123`, `CON-133`, `CON-139`, `CON-163`, `CON-254`, `CON-070`, `CON-328`, `CON-391`, `CON-396`, `CON-449`, `CON-456`, `CON-497`, `CON-519`, `CON-521`, `CON-524`, `CON-541`, `CON-578`, `CON-587`, `CON-593`, `CON-600`, `CON-622`, `CON-255`, `CON-634`, `CON-640`, `CON-643`, `CON-665`, `CON-667`, `CON-668`.

Items of medium and low severity, plus nine high-severity Tasks (`CON-519`, `CON-521`, `CON-541`, `CON-600`, `CON-622`, `CON-640`, `CON-665`, `CON-667`, `CON-668`) and one row with no recorded severity (`CON-634`, severity null in the tracker), that neither make the tag's claim false nor make the build wrong for QA (`CON-668` is flagged in section 4 for an (L7) decision). This is the class the 2026-12-07 scope decision called `DEFER-V75-BACKLOG`, now applied to what is left of the 98. The class label is the operator's word: these rows are Queued, In progress or Reopened and are NOT PROVISIONAL-DONE work in the §11.4.290(B) sense, so the changelog puts them in its Owed list, and decision D3 (provisional-eligible class) is read as covering PROVISIONAL-DONE work and that Owed list only (review F5). Five flagged PROMOTE-CANDIDATE rows remain, kept provisional because each has a narrow trigger: `CON-108`, `CON-328`, `CON-391`, `CON-396`, `CON-634`; the operator may still promote any of them. The earlier flagging was not class-exhaustive (review F2: the bodies of CON-454, CON-455, CON-589, CON-650 and CON-446 fit the same criterion); decision D8 moved those five to BLOCK, and a re-run of the flagging over the bodies of the remaining 34 is owed and not done here (the round-2 review's own pass found no further member inside the bar; that is recorded here and is not a substitute for the owed pass). The operator answered that D8 reaches `CON-459`, which is outside the bar (section 3.5). `CON-255` is REOPENED and goes in the REOPENED list.

## 6. Decisions the operator must take to sign this off

| # | Decision | Why it cannot be an agent's | Recommendation |
| --- | --- | --- | --- |
| D1 | Approve this blocking set | it narrows an operator-decided 98-item bar | **APPROVED 2026-12-20**, then amended by D8, the three confirmations and CON-459: 16 open blockers inside the bar (all decided) + `CON-459` outside it = 17, plus 10 closed items re-read |
| D2 | Release path | engine vs manual cut | **DECIDED 2026-12-20: land S2 (`task/release-accept-pre-n`) and cut with the release engine; not the manual path.** The S2 review follow-ups (F1-F12) stay owed work on the way to the cut |
| D3 | Release class of `helixconstitution-v74` | class declarations are operator DATA | **DECIDED 2026-12-20: production is declared a provisional-eligible release class FOR v74 ONLY** (§11.4.230(F.3)(2), §11.4.290(G)), a recorded decision, not a waiver; every provisional item is listed by id in the changelog; it is not a standing class and v75 must be declared again |
| D4 | Ordering of the §11.4.185 record | engine refuses the FULL label without the human record | **DECIDED 2026-12-20: tag first through an opt-in engine flag `--qa-after-tag` (branch `task/release-tag-before-qa`, unlanded at the time of writing, its landing and review state UNCONFIRMED); no waiver; plain `--production` is unchanged and still needs the human record before the cut.** With the flag the retest record, readiness, an empty huge-blocker register and upstream parity are still required; only the human record follows the tag, via `--confirm-manual-qa` or by hand |
| D5 | GitVerse release leg: SKIP-with-reason at the cut (`--platforms` without it, or manual Release objects without it), tag still pushed to the GitVerse git remote and parity-read-back | it drops a platform from a release | approve |
| D6 | Operator acts: confirm or change the CON-498 answer; rotate (CON-574); arm the capture hook (CON-645) | §11.4.66, §11.4.10, §11.4.287 | answer CON-498 now (one line); CON-574 is independent of the tag |
| D7 | §11.4.298 state for this repository (no flashed hardware): N/A by recorded decision, or a named state | not recorded anywhere I read | decide |
| D8 | Treatment of the scanner and security false-negative class | severity judgement | **DECIDED 2026-12-20: CON-454, 455, 589, 650 and 446 block, fix before the tag** (with CON-585 and CON-586); the operator then confirmed CON-516 and CON-517 as BLOCK and CON-435 as BLOCK-VERIFY, and added `CON-459` (outside the bar). Still open: promote any of CON-108, 328, 391, 396, 634 only on a new finding |

## 7. Order of work to the tag

1. Operator decides the open items D5, D6, D7 (D1-D4 and D8 are decided; CON-516, CON-517, CON-435 and CON-459 are decided blockers).
2. Refresh the tracker and `docs/CONTINUATION.md` to current `main` (statuses lag eleven PRs). Agent. **Guard (review F4):** the `sync md-to-db` direction is NOT run (CON-391 and CON-396 record silent data loss on it: description rewritten on 190 rows, `parent_atm_id` on 17, severity on 3, `last_modified` on 407, while `workable-items diff` reports the two in sync). The database is the source and only `db-to-md` is run. First take a §9.2 backup of `docs/workable_items.db` (a copy whose sha256 is recorded). Then compare a census of the WHOLE row (a hash over every column, including `body_md`, `reproduction_*` and `investigation_*`, keyed by `atm_id` so that an item moving between Issues and Fixed is followed) of the database before and after, using `sqlite3 -readonly` outside the engine, with a per-column breakdown (description, severity, `parent_atm_id`, `last_modified`, status) for naming the changes; any change in a column that the refresh did not intend is a refusal: restore the backup and file the finding. `CON-578` (a fail-open `update --status`) is a further reason to verify the status column by the census, not by the engine's exit code.
3. In parallel: BLOCK items `CON-446`, `CON-454`, `CON-455`, `CON-516`, `CON-517`, `CON-585`, `CON-586`, `CON-589`, `CON-650` (new fix + review), plus `CON-459` (outside the bar); BLOCK-VERIFY runs for `CON-086`, `CON-158`, `CON-402`, `CON-435`, `CON-653`, `CON-654` (one run each, output attached); land the release-notes pull request (catalogue, manual step, changelog entry).
4. Quiet host: §12 pre-checks (section 5.1), refresh the §11.4.46 recent-work artefact until its verdict is PASS (or the accepted skip form), then the §11.4.40 full retest (`--include-heavy`) on the clean candidate; any failure is root-caused and fixed, and the run repeats on the new commit (a retest covers only its own commit).
5. §11.4.236 readiness sweep, README badges, independent digests, parity; the OPERATOR (a human) creates `docs/qa/release-evidence/huge_blockers.tsv` from `huge_blockers.tsv.TEMPLATE`, with the header row as line 1, and lists the real state of open huge blockers; an agent never seeds it (the TEMPLATE says an empty register written by the agent that wants the tag is exactly the unchecked assertion §11.4.236 forbids). The TEMPLATE exists only on the unlanded engine branch `task/release-tag-before-qa`, so this step depends on that branch landing; a literal copy of the TEMPLATE without the header as line 1 is refused as MALFORMED.
6. Cut per D2 (S2 landed, engine, `--production --qa-after-tag` per D4, class per D3); read the tag and every Release object back per upstream (§11.4.299), including `git ls-remote <push URL> refs/tags/<tag>` for every push URL.
7. Operator runs the QA catalogue against the tag and records the human confirmation (`--confirm-manual-qa` or by hand); findings become v75.

Step 4 is the critical path: no fix landing after the retest may touch code (only generated documents), or the retest must run again.

## 8. What the changelog must say

One entry `helixconstitution-v74` with, as separate lists: **VERIFIED** (the BLOCK and BLOCK-VERIFY items with their evidence, the retest record, and the CLOSED items whose evidence was re-read at the class the defect needs, §11.4.226; `CON-669` on its own line as Obsolete), **PROVISIONAL** (PROVISIONAL-DONE work only: landed pull requests carrying GO-with-follow-ups with their open follow-ups, and any CLOSED item whose evidence is below the needed class, with its verification job named), **REOPENED** (`CON-255`, `CON-257`, and any item the retest reopens; the pre-2 entry also lists `CON-651`, which is not in the bar), **OVERDUE** (verification jobs past due; UNCONFIRMED until the ledger is read), and an **Owed** list naming every open bar item that is not PROVISIONAL-DONE by id with its class (Queued and In progress items are Owed, never PROVISIONAL; 88 open at the 12-09 snapshot; the 17 blocking items (16 inside the bar, plus `CON-459`) are closed by then, so 72 bar items are listed, UNCONFIRMED until the tracker is refreshed). It states the release class (D3, decision not waiver, for v74 only), the QA ordering (D4), the skipped GitVerse leg if D5 so decides, that the §11.4.185 record is pending (`manual QA: PENDING (post-tag confirmation)`), the (L1)/(L6)/(L7) position of section 4, and the supply-chain statement of the manual release-notes step. It carries no bare "N done" (§11.4.290(F)).

## 9. UNCONFIRMED, honest limits, reproduction

- The tracker is the 12-09 snapshot. Counts are of that snapshot; the refresh in step 2 may move items between classes.
- Round 1 of the independent review read the bodies of 35 rows (every BLOCK, BLOCK-VERIFY and BLOCK-RETEST row, and samples) and the database descriptions of all PROVISIONAL rows. Bodies of the remaining PROVISIONAL, GATED and ENGINE-PATH rows were not read: the cut for those is by recorded severity, title and surface, the same heuristic and the same limit as `SCOPE_DECISION.md` section 9.
- Whether the fixes for the six BLOCK-VERIFY items are all on `main` was not run; the classification expects yes and the verification decides.
- The review state of `task/release-accept-pre-n` after round 5 is UNCONFIRMED; the open vehicles (id allocator, dynamic limits, Jev calibration, gate vehicles) are not in the proposed blocking set. The id allocator is not a bar item; items owed without ids (S2 and others) are not minted here.
- A smaller bar ships a tag whose own sentence is weaker than the 34-item bar of `SCOPE_DECISION.md`: it can state that the retest and readiness are green and the blocking items closed, and nothing about the other open items except that they are listed.
- This file records the approved reduced blocking set; the operator's decisions (relayed, not verbatim) are the authority, and the bar document and tracker are changed only by a separate, reviewed change. D5, D6 and D7 are open; CON-516, CON-517 and CON-435 are decided blockers and CON-459 is added (section 1a).
- Owed follow-up, spotted outside this change by the round-3 review and not fixed here (§11.4.302, tracked item to be filed through the allocator): the id `CON-650` is used twice. The tracker item CON-650 is the install.sh digest-pin defect (a decided blocker, D8); `docs/qa/proxy_eval_2026_12_05/` (README, INTEGRATION, MANIFEST, `commands.sh`, `tools/*.py`) names an unrelated compression-proxy evaluation "Roadmap item CON-650", Status Complete. Anyone looking for the closing evidence of the blocker CON-650 (catalogue QA-24(a)) can find that Complete document by mistake; the evidence for the blocker must be the install.sh digest-pin change, not that evaluation.
- Owed follow-up (round-3 review F3-8, carried from round 2): the `CON-585` and `CON-586` justification says a release cites a clean scan; round 2 measured 0 call sites, so the sentence is to be reworded or given its call site.

Reproduce the class counts: `awk -F'\t' 'NR>1{print $5}' docs/mission/v74/bar_reconcile_proposal.tsv | sort | uniq -c` (99 data rows: the 98 bar rows plus one `BLOCK-OUTSIDE-BAR` row for `CON-459`, which is not in the 98 or the 88); the status column is `sqlite3 -readonly docs/workable_items.db "select atm_id,status from items"` joined on the `bar=1` rows of `v74_scope.tsv`.
