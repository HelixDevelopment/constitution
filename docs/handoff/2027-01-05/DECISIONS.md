# DECISIONS (overnight autonomous mode)

**Revision:** 2
**Last modified:** 2027-01-01T17:46:13Z

## Decision rules
- Pick the cheapest safe reversible option.
- Never treat generic or pasted orders as approval of operator-only actions.
- No merges without a positive review.
- No force-push, ever.
- Heavy fan-out is gated by host load and IO.

## Log
| Time | Decision | Options | Reasoning | Reversible? |
|------|----------|---------|-----------|-------------|
|      |          |         |           |             |
| 2026-12-31 23:50 | PARK #189 as unmerged draft at head d465c6098; apply the tested R6-1 fix (+R6-2..R6-5) as ONE follow-up PR after the V74 tag | (a) another fix round, (b) accept as follow-up, (c) park; #189 after 6 rounds, each tiny fix introduced a new minor regression | Overnight mode forbids blocking, host I/O saturated, the fix-regression-fix loop is not converging, speed PRs land only after the tag anyway. Tool is unwired; failure modes fail closed or leave a removable stale index.lock, never a false PASS. | yes |
| 2027-01-01 | #189 stays PARKED as draft; follow-up PR after V74 tag applies GIT_OPTIONAL_LOCKS=0 fix (patch: /home/milosvasic/.cache/helix-work/rev6-s9/ev/cand6.patch) plus R6-2..R6-5 | extra round vs follow-up | 6 rounds used; fix is tested and narrow | yes |
| 2027-01-01 | Widening the GENERATED_PATH_RE docs-only allow-list to CHANGELOG.html/.pdf: OPEN OPERATOR DECISION, NOT applied | (a) widen, (b) keep as is | Changes a gate's allow-list; operator-owned | yes |
| 2027-01-01 | #189 stays PARKED (draft, after 6 rounds); follow-up PR after the V74 tag | extra round vs follow-up | Unchanged from the earlier row | yes |
| 2027-01-01 | Branch delete of merged task/v74-judge-success-forms was declined twice by the permission layer; left as a harmless stale branch | retry vs leave | Not worked around; no impact on main | yes |
| 2027-01-01 | Speed PRs #181..#189 wait for the V74 tag | land now vs after tag | Non-docs merges void retest evidence | yes |
| 2027-01-01 | #196 parked after round-3 NO-GO; 4th round needs operator decision; NOT merged, V74 cut proceeds on b28c3ff1b | 4th round vs park | Round cap of 3 reached | operator decision needed |

## 2027-01-01 later events (after #193)
- OPEN operator decision: 4th review round for #196 PDF file-links (round-3 NO-GO R3-1, tested narrow fix ready). V74 cut inputs remain operator-only; not self-authorised.

## 2027-01-01 stretch 2 (retest triage and fix PRs)

- Remote main is b28c3ff1b. Final recent-work validation on b28c3ff1b finished PARTIAL-COVERED fail=0.
- Guarded retest pid 1549840 (clone /home/milosvasic/.cache/helix-work/const-v74-final, log /home/milosvasic/.cache/helix-work/retest_final.log) is still running, used as early signal.
- Retest failures triaged:
  1. checker_mutations.py misjudged by the judge -> PR #199 (head 57b2286, round-1 Opus NO-GO, round-2 fixer running). Register: CON-PENDING-V74-JUDGE-MUTANT-CAUGHT.
  2. scripts/custody/custody_sweep_mutation_test.sh: real custody ratchet defect, 36 new done-claims without a guard chain. Needs operator decision. Options: write real guards / re-baseline the ratchet via a recorded decision / provisional rule / waiver. Register: CON-PENDING-V74-CUSTODY-RATCHET.
  3. fastcycle shard 1/7: environment issue, helix-work was group-writable; fixed with chmod g-w (now 755). Hardening PR #198 (head 0bf614b, round-1 NO-GO, round-2 fixer finishing). Register: CON-PENDING-V74-TMPCHAIN-SKIP.
- PR #197 is docs-only (head 1b2670e), awaiting review.
- PR #196 parked after round-3 NO-GO (R3-1 false BLIND). Round-4 patch prepared at /home/milosvasic/.cache/helix-work/pdflinks4/round4.patch (not pushed). A 4th round needs an operator decision. Registers: CON-PENDING-V74-PDF-READER-HOSTILE-FORMS, -PDF-READER-MUTANTS, -PDF-LINT.
- Mutation harness: 63 of 211 rows of tests/test_run_full_suite_mutations.sh are dead; repair plan tracked post-tag unless the operator decides otherwise. Registers: CON-PENDING-V74-MUTATION-HARNESS-STALE-ANCHORS, CON-PENDING-V74-J14-INERT.
- Second API-key exposure in a subagent transcript (the #198 fixer ran export -n). User told; rotation suggested. No key value recorded anywhere.
- Open operator decisions: #196 4th round; custody option; mutation-harness timing; GENERATED_PATH_RE widening; DATA7TB move list.

## 2027-01-01 stretch 3 (13:00-14:30 CET: decisions, PR landings, custody batch)

Facts below come from agent hand-backs unless marked as operator decisions; agent claims are marked "agent".

Operator decisions:
- Custody: make both custody units and the mutation harness GREEN by real work before the tag. This supersedes the earlier "waiver now" idea.
- #196 is granted a 5th round.
- D1: install pinned gitleaks 8.30.1. Done: /home/milosvasic/.local/bin/gitleaks, checksum-verified (agent). PROVISIONAL: same-origin checksum.
- D2: CON-624 is closed evidence-only (counted separately as ledger-bookkeeping).
- D3: items with no observable RED move to In progress, case by case.

PR state:
- #198 MERGED: merge 501a795f9f9b3a47ba4c0e1743013c2f2991c380, parity OK on 8 upstreams (agent). Follow-ups: CON-PENDING-V74-TMPCHAIN-N1, -N2, -N3, -SKIP-F7, -SKIP-F8.
- #202: round-2 GO-with-follow-ups on 53da748f1; landing in progress (follow-ups N1-N3 + ROW44).
- #199: head 639d576af, round-2 NO-GO only for guide merge/revision; fixer merging main, guide rev 57, plus R2-2/R2-3.
- #200: round-1 NO-GO (tests only); fixer running. P1/P2 rename-detection defect split into a new PR task/v74-evidence-no-renames (code renamed into docs/ must not void evidence).
- #196: round-4 NO-GO (binary-stream skip lets crafted PDFs hide file: links/JS; 11 fixtures pass the gate, agent). Round-5 fixer running.
- #201 fallback draft: head e3c9b19fc. The waiver is honestly REFUSED by the gate (placeholder ids). The release seam refuses known-failures and waivers for a production tag.

Custody batch (guards written locally in clones /home/milosvasic/.cache/helix-work/custody-b{1..6}; NOT recorded, NOT pushed; recording is serial; agent):
- B1: all 7 ok (clone custody-b1, branch task/v74-custody-b1).
- B3: CON-008/271/399/496 ok; CON-252 BLOCKED (Bug, runtime floor; recorder cannot fingerprint an added image directory: needs operator decision, extend recorder for directory subjects or a floor decision); CON-624 evidence-only plan (SQL insert after schema apply).
- B4: CON-158/402/653 ok; CON-046/096/638 NO-RED (move to In progress via engine); CON-653 whole-tree census still FAILs on main (49 unscrubbed).
- B5: CON-446/516/517 ok. Env catch: CON-446 sandbox BLIND when TMPDIR is under /home; existing test_con446_516_517.sh fails at L1 here.
- B2 and B6 still running.
- Custody schema apply (adds evidence_closures, schema v2) is idempotent.
- Unit 1 (custody_sweep_mutation_test.sh) fails only in 2 REAL-TREE checks (report says pass=107 fail=2).

Retest: pid 1549840 on stale head b28c3ff1b is only an early signal. Final validation + retest must run on the FINAL head after the last non-docs PR lands.

Open operator decisions: test_check_deps.sh rm-guard shim question; CON-252 route; skipped ~125 GB clones and the 112 GB item; DATA7TB->DATA1TB move list; tag date.
Resume on "continue": check PR states (#199, #200, #202, #196 r5, #201, evidence-no-renames), finish serial custody recording, ask the CON-252 decision, then final validation+retest on the final head. Never self-authorise the cut.

## 2027-01-01 stretch 4 decisions/recommendations (~14:27-15:40 CET)
- Recommended landing order (read-only audit): #205, #200, #203, #199, #196, #201; speed PRs (#187,#188,#181,#184,#183,#186,#189,#182,#185, #185 last) only after the V74 tag; docs-only #179/#180 last.
- #200 (hard cap round 3): drop README.md/.html edits; register CON-PENDING-V74-ALLOWLIST-README-TWINS.
- CON-539 NO-RED -> In progress per D3. CON-443 stays partial until the ldc sandbox /home defect is fixed.
- #201 stays draft fallback only. Final validation + retest on the FINAL head only.
- Operator questions still to ask (not yet asked): CON-252 route, test_check_deps rm-guard shim, ~125 GB skipped clones, DATA7TB->DATA1TB move list, tag date.

## 2027-01-01 stretch 5 operator decisions (15:40-17:05 CET)
- CON-252: extend the recorder (PR #208).
- rm-wrapper test_check_deps: narrow test-only change (PR #207).
- Skipped ~125 GB clones: bundle, then delete (done; ~149 GB freed).
- Tag date: within 2027-01-15.
- #205: 4th and 5th review rounds approved.
- Handoff docs: "publish everything".
- CRITICAL: subscription ends 2027-01-05; preserve all work on upstreams; a clean clone + "continue" must resume.
- UNCONFIRMED: DATA7TB->DATA1TB move list still not asked.
