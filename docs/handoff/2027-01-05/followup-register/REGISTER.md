# Consolidated follow-up register — constitution PRs #179–#189

**Revision:** 3
**Last modified:** 2027-01-01T20:15:15Z

Source: PR bodies only (gh read-only). No CON ids minted; placeholders as written in the bodies. Effort level: not readable by the author.
Severity / finding_layer are NOT recorded in the bodies except where noted; "n/r" = not recorded (UNCONFIRMED, not guessed).

## Register

| # | Placeholder / ref | Owning PR | Follow-up / finding | Severity / layer | Fix hint | Must precede | Pre-existing or introduced |
|---|---|---|---|---|---|---|---|
| 1 | CON-PENDING-V74-CHANGELOG-FILL1-F3 | #180 | BAR_RECONCILE_PROPOSAL.md still says D5 OPEN though decided (A3) | n/r (doc, likely process-doc) | Edit D5 row/status to decided per A3 in BAR_RECONCILE_PROPOSAL.md | none stated | pre-existing (stale doc) |
| 2 | CON-PENDING-SPEED-S7-F1 | #185 | Narrow drop case: bullet continuing after blank line matches one-line fragment equal to its first paragraph when earlier release promoted but not consumed | n/r (source-defect, data-loss class, narrow) | Skip blank lines before the indented-continuation test in changelog_assemble.py; add test | before landing #185 | introduced |
| 3 | CON-PENDING-SPEED-S7-F2 | #185 | Duplicates: fragment equal to hand bullet skipped and republished next release; crash between rewrite and unlink + retry can double a bullet; docstring/docs claim "never duplicates" is too strong | n/r (visible duplicates, not loss; docs part = process-doc) | Correct docstring + docs/scripts/changelog_assemble.md wording; optionally dedupe on retry | before landing #185 | introduced |
| 4 | CON-PENDING-SPEED-S7-F3 | #185 | Four reviewer mutants survive (RV2, RV3, RV6, RV7; RV7 most important) | n/r (test-instrumentation) | Add tests killing RV2/3/6/7 in the changelog assemble suites | before landing #185 | introduced |
| 5 | CON-PENDING-SPEED-S7-F4 | #185 | PR body refresh | n/r (process-doc) | Done by the body edit itself | none | introduced (closed) |
| 6 | CON-PENDING-SPEED-S7-F5 | #185 | Author's "unlink before rewrite (N4)" mutant misnamed; it actually removes the rewrite | n/r (test-instrumentation, naming) | Rename mutant in mutation suite | before landing #185 | introduced |
| 7 | CON-PENDING-SPEED-S12-INPUTMAP | #187 | Traced input map owed; shipped map is empty so shadow replay is vacuous for would-skip | n/r (gap; speedup unproven) | Produce traced input map for full-suite units | must precede any real affected-set skipping / S12 value claim; gate for S12 landing value | introduced |
| 8 | (none; "UNCONFIRMED") | #187 | Speedup none, overhead 80.4s vs 82.2s noise | n/r | Re-measure after input map lands | after #7 | introduced |
| 9 | CON-PENDING-MUTSUITE-MKFIX | #188 | Placeholder tracking item for this fix needs a real id | n/r (process) | Obtain real tracked item via normal intake | before landing #188 | pre-existing defect (found in #182 review P1) |
| 10 | #188 F2 (optional) | #188 | `$T/` containment check on clone capture | n/r, optional | Assert clone path under $T before use | none | pre-existing |
| 11 | #188 shared helper | #188 | ~20 other scripts share the same unguarded gitc/commit pattern | n/r (data-safety class, source-defect) | Extract one guarded gitc/commit helper, migrate scripts in batches | independent; do after #188 lands | pre-existing |
| 12 | n/r (from #182 review) | #182 | Review P1 = mutation-suite mkfix issue, fixed in #188; #182 mentions `--sync-guide` now idempotent no-op in release_all.sh | n/r | none new; note #182 depends on #188 fix for suite health | #188 before #182 retest | pre-existing |
| 13 | S0..S11 plan placeholders CON-PENDING-SPEED-S11 / S2 / S7 / S9 / S12 / S8 | #181,#183,#185,#189,#187,#186 | Roadmap-Item placeholders must be replaced by real items before landing | process | Replace via normal intake at landing | before each landing | introduced |
| 14 | #181 UNCONFIRMED | #181 | Wait-reduction value of next_action printer unconfirmed until S14 | n/r | Measure in S14 | none | introduced |
| 15 | #183 UNCONFIRMED list | #183 | Golden labels first by implementer; depth-1 hook-dependency scan misses runtime-built/deeper paths; other label-sync/skill_activation files stay T2 (reachability by computed path unconfirmed); judgement-call T3 set | n/r (test-instrumentation / design) | Independent re-label; extend dependency derivation beyond depth 1 | before wiring S2 (currently unwired) | introduced |
| 16 | #184 not-run | #184 | Never run against a real upstream; real-network gain unconfirmed | n/r | One real dry run after scheduling | before landing | introduced |
| 17 | #184 `gen_scripts_docs_index.py --check` 257 gaps / 1731 | #184 (also #189,#182 note same) | Pre-existing on main, not from PRs | n/r (process-doc) | Regenerate scripts docs index in its own PR | none | pre-existing |
| 18 | #186 readers NOT switched | #186 | gate_ledger.sh, seven *_anchor_wired gates, cm_anchor_seam_coverage, cm_pr_delivery_account_name_free, zero_findings_sweep.sh, plan_struct_check.py, gate_audit.py, test_289_clause_d_not_overbroad.sh, p2_anchor_enforcement_audit.py, owed_accounted.sh callers read baseline directly; nobody may add a fragment until switched | n/r (source-defect risk if fragments added early) | S8 part 2: switch each reader to deferrals_load.sh | must precede first deferrals.d fragment | introduced (scoped) |
| 19 | #186 T6 | #186 | cm_gate_ledger_ratchet mutation test: 1 sub-case (T6 setup) fails; "known base issue", not re-identified | n/r (test-instrumentation) | Re-identify T6 on base; fix setup | before claiming ratchet mutation suite green | pre-existing (per body) |
| 20 | #186 unreferenced rc 2, 68/742 UNBOUND | #186 | Same at base | n/r | Bind or retire the 68 gates | none | pre-existing |
| 21 | #186 full-suite impact unmeasured | #186 | — | n/r | Measure | none | introduced |
| 22 | #189 not verified | #189 | No independent review of round 2; no timing; smoke/long split rests on raised-timer table; mutant-level sharding unimplemented; some mutants observably equivalent via main() catch-all; 107/487 entry units reach only by changing the unit | n/r | Opus review round; add sharding; narrow catch-all | before landing | introduced |
| 23 | #179 / #180 | — | #180 "Not to be merged by the author"; #179 docs-only; twins stale listed OWED in changelog (render-governance-twins.sh must not be run) | n/r (process-doc) | Regenerate twins via export_docs_formats.sh at release | at release | pre-existing |

## Shared files (from bodies; paths not fully stated are UNKNOWN)
- scripts/release/changelog_assemble.py + docs/scripts/changelog_assemble.md + tests/release/test_changelog_assemble.sh + test_changelog_fragments_engine.sh: #185 items 2,3,4,6 (one fix PR).
- scripts/full_suite/run_full_suite.py + config/full_suite_manifest.tsv: #182, #187 (S12 flags), #185/#189 manifest rows (each adds rows -> manifest merge conflicts; docs full_suite_runner_guide.md).
- scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh: #188 (and affects #182 retest).
- scripts/gates/lib/deferrals_load.sh + gate_ledger_deferrals.tsv readers: #186 item 18 only.
- scripts/review/*: #181, #183, #189 (new files each; shared dir, docs index / script-docs ratchet ceiling 142 and dir-index gates contested by all three).
- CHANGELOG.md: #180 (V74 entry) vs #185 (Unreleased assembly, content untouched).
- scripts/release/release_all.sh + lib/evidence.sh: #185 (and #182 --sync-guide step).
- docs/CONTINUATION.md: #179 only.

## Proposed batching (small, load-gated, one per owning PR; run one heavy test at a time, nice, load <45)
1. Fix-PR-185: items 2,3,4,6 (+ placeholder swap). Prerequisite for landing #185.
2. Fix-PR-188-followup (after #188): item 11 guarded gitc/commit helper — migrate in chunks of ~5 scripts; item 10 optional with it.
3. Fix-PR-187: item 7 INPUTMAP (traced input map) then item 8 re-measure. Shares run_full_suite.py/manifest with #182 -> land #182 first.
4. Fix-PR-186 part 2: item 18 switch remaining readers (one PR per 3–4 readers), item 19 T6 setup, item 20 optional.
5. Fix-PR-183: item 15 independent relabel + deeper hook-dependency derivation (before any wiring).
6. Fix-PR-189: item 22 review round + equivalent-mutant notes.
7. Fix-PR-184: item 16 real dry run (no code unless findings).
8. Fix-PR-180: item 1 (one-line doc) — tiny, independent.
9. Standalone: item 17 scripts docs index regen (pre-existing, 257 gaps) — separate PR, affects #184/#189 doc-gate wording.

Ordering constraints: #188 before #182 retest; S12-INPUTMAP before any S12 speedup claim/skip use (and S12-R3-F1 + S12-R3-F2 MUST be closed before config/gate_inputs_map.json gets its first entry); #186 reader switch before any deferrals.d fragment; #185 F1–F3,F5 before #185 landing.
Cannot read own effort level.

## PR #187 (S12 shadow wiring) — round 3 verdict GO-with-follow-ups

Head 68d2452fa78886a43e4c9c656a17d9f5a42b6298; reviewed range af0c4ffb2..68d2452fa. Placeholders only (no hand-minted CON ids). Evidence: /home/milosvasic/.cache/helix-work/rev3-s12/ (probe.py, probe2.py, mut/RM1..RM5 patches).

| Placeholder | Severity / layer | Finding | Fix |
| --- | --- | --- | --- |
| CON-PENDING-SPEED-S12-R3-F1 | minor / source-defect | `_touch_set` in scripts/full_suite/verdict_cache_adapter.py (~551-590) still gives a false would-skip for: (a) a symlink inside a declared directory (32 tracked symlinks exist, e.g. .pi/skills/*); (b) link text crossing a symlinked dir with `..`; (c) declared path `symlinkdir/../q.txt`; (d) absolute link target when root is reached through a symlink; (e) link leaving root and coming back | Also add relpath(realpath(input)); walk declared dirs for symlinks like digest() does; return None if any hop leaves root |
| CON-PENDING-SPEED-S12-R3-F2 | minor / source-defect | affected_prediction runs in after_unit, so the absent-input check sees the tree after the unit | Compute in before_unit and store in _pending |
| CON-PENDING-SPEED-S12-R3-F3 | process-doc | Guide limits: (3) false; (2) false for leave-and-return and misses F1(a); (4) looks wrong (safe direction); missing note that submodule status.showUntrackedFiles=no and assume-unchanged hide edits | Correct the guide limits and add the note |
| CON-PENDING-SPEED-S12-R3-F4 | minor / test-instrumentation | Absolute-target branch untested (reviewer mutant RM1 survives) | Add tests per F1 shape and for F2 |
| CON-PENDING-SPEED-S12-R3-F5 | nit | Changelog/commit say 11 mutants, diff has 13 | Correct the count |
| CON-PENDING-SPEED-S12-R3-F6 | nit | Deleted comment above _guard | Restore it |
| CON-PENDING-SPEED-S12-R3-F7 | nit | docs/scripts/verdict_cache_adapter.md still revision 3 | Bump the revision header |

Ordering: F1 and F2 MUST be closed before config/gate_inputs_map.json gets its first entry (CON-PENDING-SPEED-S12-INPUTMAP).

## PR #181 (S11) delta review, GO-with-follow-ups, head dcfe0dd4e0355534a91abba508a1f4862de620e1 (range 5f428c1b3..dcfe0dd4e)
Evidence: /home/milosvasic/.cache/helix-work/rev6-s11/

| Placeholder id | Severity / layer | Follow-up |
| --- | --- | --- |
| CON-PENDING-SPEED-S11-R6-1 | minor, test-instrumentation | Mutants RN2 (has_git_entry checks only the nearest dir; add a broken gitdir two levels up), RN3 (the "not a git repository" condition removed; add a mode-000 / bare-repo fixture) and RN4 (LC_ALL=C removed; use a git shim recording LC_ALL) survive. |
| CON-PENDING-SPEED-S11-R6-2 | minor, test-instrumentation | Owner sanitising is untested (mutant RN5); add an owner fixture. |
| CON-PENDING-SPEED-S11-R6-3 | nit, process-doc | docs/guides/next_action_guide.md still shows Revision 2 and the old date although it changed. |
| CON-PENDING-SPEED-S11-R6-4 | nit, source-defect | next_action.py:127 `rstrip('\n')` should be `removesuffix('\n')` (a work tree name ending in a newline is accepted). |
| CON-PENDING-SPEED-S11-R6-5 | nit, source-defect | Owner `a claimed=yes` prints `owner=a_claimed=yes`, so the substring match `claimed=yes` is fooled; replace '=' in field() or document whole-field matching. |
| CON-PENDING-SPEED-S11-R6-6 | nit, process-doc | Bare repositories are now refused (BLIND); name this in the guide. |
| CON-PENDING-SPEED-S11-R6-7 | nit | Mutant count is 47 distinct, not 48 (duplicate "unknown older event ignored"; replace with RN1). docs/scripts/test_next_action_mutation.md says the ten new mutants are for R4-1/2/3/11/12, but two belong to R4-5. |

Owed at landing: precheck on the final head, real Roadmap-Item id, README twins F7-F9, refresh the PR body.

## PR #185 (S7) delta review, GO-with-follow-ups, head ed8bd908474ea58b89dc709a789ac4df8d8e5ef3
Evidence: /home/milosvasic/.cache/helix-work/rev5-s7/

| Placeholder id | Severity / layer | Follow-up |
| --- | --- | --- |
| CON-PENDING-SPEED-S7-R5-1 | nit, test-instrumentation | Add a tab-only gap case `- older\n\n\t\n- other`; it kills mutants `strip(" ")` and `in ("", "  ")`. |
| CON-PENDING-SPEED-S7-R5-2 | nit, doc readability | docs/scripts/changelog_assemble.md lines 90-91. |
| CON-PENDING-SPEED-S7-R5-3 | nit, process-doc | changelog.d/con-pending-speed-s7-r4.md: last sentence is missing a verb. |
| CON-PENDING-SPEED-S7-O-1 | observation | No test pins that a one-space-indented line is not a continuation. |
| CON-PENDING-SPEED-S7-O-2 | observation | No test pins that consume unlinks a fragment with no markers. |

Owed before landing: refresh the PR body status line (it says round-3).

## PR #189 (S9) status
- Heads: 0325b8618 -> 64e3b4f95 (round 5, NO-GO, minor regression R5-1) -> d465c6098 (round 6 fix, delta check running).
- Owed: CHANGELOG pdf/html twins not regenerated.
- Mutants Y3, Y4, R41 killed on 64e3b4f95 per the reviewer.

## PR #189 (S9) round 6 — delta 64e3b4f95..d465c6098: NO-GO (narrow)
- R6-1 (source-defect, minor, regression of the start_new_session fix, blocks via H.4(a)): scripts/review/mutation_plan.py git() (~line 114). git now runs in its own session, so it never sees a group INT/TERM/HUP during `git status`; a stale .git/index.lock remains (git 2.53.0: INT 3/3, TERM 2/2, HUP 1/1, vs 0 before). The user's next git commit then fails rc 128 until the lock is deleted by hand. Tested scratch fix: in git() pass env=dict(git_env(), GIT_OPTIONAL_LOCKS="0"), keeping start_new_session=True (suite 195/195; nohup+HUP still exits 0). Put it in git() only, not the shared git_env(). Needs a test (interrupt group during git status, assert no index.lock, or shim records GIT_OPTIONAL_LOCKS=0) plus a paired mutant.
- R6-2 (nit, test-instrumentation): the R5-1 test slows only the first re-check git call; mutant W1 (all git calls in own session except status) survives. The shim should sleep on status.
- R6-3 (nit, doc): docs/scripts/test_mutation_plan.md and test_mutation_plan_mutation.md had their revision bumped without content; the test header lacks a round-6 line.
- R6-4 (nit): git children (submodule status, fsmonitor) briefly outlive the runner after a group signal; add one doc sentence.
- R6-5 (nit): shim hard-codes exec /usr/bin/git; use `command -v git`.
- Evidence: /home/milosvasic/.cache/helix-work/rev6-s9/ev/ (cand6.patch, probe3.txt).
- Disposition: parked, see DECISIONS.md 2026-12-31 23:50; fix as ONE follow-up PR after the V74 tag.

## CON-PENDING-V74-SHARD-SUMMARY-N1 (minor, test-instrumentation)
- PR: HelixDevelopment/constitution#192, head 1f3b454b17d39593a70f3b71f8cc9c5eae2c3d37 (round 2 review GO-with-follow-ups).
- Finding: SUMMARY patterns in tests/test_detect_mutation_shard_summary.sh are unanchored, so a commented-out or dead-branch console.log still counts.
- Fix: anchor to `^ *console\.log(`, add companion mutants R1-R3 and a stubbed `--shard 2/8` run.
- Owner: conductor backlog. Deadline: before V75 or with the judge-class PR task/v74-judge-success-forms, whichever first.

## CON-PENDING-V74-JUDGE-TAIL-GRAMMAR (minor, source-defect/test-instrumentation)
- PR: HelixDevelopment/constitution#193 round 2, head 359649a07e7d03d137aa9bd0afa562f35f12a91d (GO-with-follow-ups). Finding R2-1 (+R2-4).
- Finding: free-text tails outside the refusal list still PASS on rc 0, e.g. `13 of 14 mutants killed`, `(13/14)`, `1 mutant missed`, `SKIPPED`, `nothing ran`, `PAIR VALID: NO`. R2-4: zero-padded `00 directions` passes.
- Fix: positive whole-line grammar per family; restore int(...)>0 for the directions count.
- Owner: conductor backlog. Deadline: before V75 or with the next judge-class PR.

## CON-PENDING-V74-JUDGE-SUMMARY-FIRST-ROW (minor, test-instrumentation)
- PR: #193 round 2, head 359649a07e7d03d137aa9bd0afa562f35f12a91d. Finding R2-2.
- Fix: add J rows for "recognised summary decides first": `3 passed, 1 failed` then `=== MUTATION PAIR VALID ===` => FAIL; then `MUTATION-TEST: PASS — ok` => ERROR conflicting_summary. Add mutants N13 (two-word zero filler), N21 (bad ratio after good), N25 (mutated_rc 100..119), N34 (`oracle-test: PASS — every row` without `agrees`).
- Owner: conductor backlog. Deadline: before V75 or with the next judge-class PR.

## CON-PENDING-V74-JUDGE-CRASH-SPELLINGS (nit/minor, source-defect)
- PR: #193 round 2, head 359649a07e7d03d137aa9bd0afa562f35f12a91d. Finding R2-3.
- Finding: `fatal:`, `Fatal error`, `FATAL x`, `syntax error near unexpected token` above a success line now pass.
- Fix: extend _CRASH_T and replay.
- Also owed (PR #193): full tests/test_run_full_suite_mutations.sh not run by anyone (off-path); html/pdf guide exports not regenerated.
- Owner: conductor backlog. Deadline: before V75 or with the next judge-class PR.

## CON-PENDING-V74-SHARD-SUMMARY-N2 (minor, test-instrumentation)
- PR: #195 round 1, head d8433286abdbe59fdfc8f5259ee088af127d4a18. Finding F1 (+ nit F3).
- Finding: T4b2b looks only at the single previous code line, so 7 dead-code mutants survive (M02,M03,M08,M11,M16,M17,M19); its comment over-claims. F3 (nit): the mutations-file comment says R1-R3 are mutants the old unanchored match could not see; true only for R1 and R2b.
- Fix: a stubbed real `--shard` run checking stdout; correct the F3 comment. Also owed: real shards 1-7 and a full run of detect_mutation.test.mjs.
- Owner: conductor backlog. Deadline: before V75 or with the next shard-summary PR.

## CON-PENDING-V74-SHARD-SUMMARY-N3 (minor, test-instrumentation)
- PR: #195 round 1, head d8433286abdbe59fdfc8f5259ee088af127d4a18. Finding F2.
- Finding: T4b2b treats any block opener as dead, so it false-rejects a layout where the N/N killed line moves above the live `if (!FIRST) {`.
- Fix: allow that opener or cover with N2's behavioural test.
- Owner: conductor backlog. Deadline: before V75 or with the next shard-summary PR.

## CON-PENDING-V74-GUIDE-FOUR-UNITS-STALE (minor, process-doc)
- PR: #194 round 1, head 8453cf9d95867f281a60c37d90f291e249f2cc53. Findings F1 (+ nit F4).
- Finding: docs/guides/full_suite_runner_guide.md line ~148 still says "Four units stay ERROR on their own reasons (...)", no longer true after this PR. F4 (nit): PR body says 211 judge-table rows, reviewer counts 210.
- Fix: update the guide sentence; correct the row count wording.
- Owner: conductor backlog. Deadline: before V75 or with the next judge-class PR.

## CON-PENDING-V74-JUDGE-ROWS-REAL-OUTPUT (minor, test-instrumentation)
- PR: #194 round 1, head 8453cf9d95867f281a60c37d90f291e249f2cc53. Finding F2.
- Finding: the 7 new judge rows use hand-copied strings, so reverting a script wording does not turn a row red.
- Fix: run the three light units and feed their real output to judge(); add an msub row. Test-file change: land before the final retest or after the tag.
- Owner: conductor backlog. Deadline: before V75 or with the next judge-class PR.

## CON-PENDING-V74-TMP-RUN-DIR-DOC-REVISION (minor, process-doc)
- PR: #194 round 1, head 8453cf9d95867f281a60c37d90f291e249f2cc53. Finding F3.
- Finding: docs/scripts/test_tmp_run_dir.md was edited but still shows Revision 1 / Last modified 2026-12-05 (§11.4.44).
- Fix: bump revision header and Last modified.
- Owner: conductor backlog. Deadline: before V75 or with the next judge-class PR.
- PR: #196 round 3 NO-GO (parked). Placeholders: CON-PENDING-PDF-READER-HOSTILE-FORMS, CON-PENDING-PDF-READER-MUTANTS, CON-PENDING-PDF-LINT.
- Finding R3-1: pdf_link_targets.py _check_blob scans compressed bytes -> random false BLIND.
- Fix: `_check_blob(re.sub(_STREAM, b">> stream endstream", data))` + unfiltered-stream danger check + regression fixture with raw `/JS ` in a Flate body.
- Effect: V74 PDFs still carry file: targets unless regenerated. Owner: conductor backlog. Deadline: after V74 tag.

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
- Credential rotation: see the operator's private list.
- Open operator decisions: #196 4th round; custody option; mutation-harness timing; GENERATED_PATH_RE widening; DATA7TB move list.
- PR #197 follow-ups (round-1 GO-with-follow-ups at head 1b2670e):
  - CON-PENDING-V74-GUIDE-REV55-WORDING (N1): guide line 7 says four units reworded in PR 194; only three were (msub_mutation_test.sh earlier).
  - CON-PENDING-V74-TMP-RUN-DIR-LAST-VERIFIED (N2): stale 'is caught: <n> assertion(s) fail' in Last verified section of docs/scripts/test_tmp_run_dir.md.
  - CON-PENDING-V74-TMP-RUN-DIR-MODE-DOC (N3): doc says rw-rw-r--, git has 100755.
  - CON-PENDING-V74-PR197-TRAILER (P1): commit trailer names only GUIDE-FOUR-UNITS-STALE, missing TMP-RUN-DIR-DOC-REVISION.
  - Note: PR #199 also uses guide revision 55; whichever lands second takes revision 56, keeps both history entries, must not restore the stale 'Four units stay ERROR' text.

## PR #198 (task/v74-tmpchain-skip) — round-2 Opus delta review GO-with-follow-ups on 89c7542c5
  - CON-PENDING-V74-TMPCHAIN-N1 (test-instrumentation, minor): test_review_record_store_tier_all_entries_regression.sh (~line 131) tests `[ "$CHAIN_OK" != 1 ]`, so a crashed/empty checker is reported as skip exit 77; needs the 'exactly 0 or 1 else FAIL' rule; then regenerate the kill ledger.
  - CON-PENDING-V74-TMPCHAIN-N2 (test-instrumentation, minor): K8 in test_review_record_skip_status_red.sh prints 'NOTE: K8 not run' and exits 0 on a non-owner-only host (§11.4.3 violation); exit 77 with a named SKIP or add a case on the self-built 0775 chain.
  - CON-PENDING-V74-TMPCHAIN-N3 (process-doc, nit): K6-K8 python3 stand-in also catches the m4-inj ledger writer; comment wrong.
  - CON-PENDING-V74-TMPCHAIN-SKIP-F7 (follow-up from round 1; layer/severity per round-1 review record, not restated here).
  - CON-PENDING-V74-TMPCHAIN-SKIP-F8 (follow-up from round 1; layer/severity per round-1 review record, not restated here).

## 2027-01-01 stretch 3 additions
- PR #198 merged (501a795f9f9b3a47ba4c0e1743013c2f2991c380); follow-ups N1/N2/N3 above remain open.
- CON-PENDING-V74-TMPCHAIN-SKIP-F7: layer/severity per round-1 review record, not available to the note-taker: UNCONFIRMED.
- CON-PENDING-V74-TMPCHAIN-SKIP-F8: layer/severity per round-1 review record, not available to the note-taker: UNCONFIRMED.
- PR #202 round-2 GO-with-follow-ups on 53da748f1: follow-ups N1-N3 + ROW44 (landing in progress).
- New PR task/v74-evidence-no-renames: rename-detection P1/P2 split from #200.
- CON-252: blocked, operator decision needed (recorder cannot fingerprint directory subjects).
- CON-046/096/638: no observable RED, move to In progress. CON-653: census FAILs on main (49 unscrubbed).
- CON-624: evidence-only closure (ledger-bookkeeping).
- CON-PENDING-V74-FASTCYCLE-TIMEOUTS-N1 (process-doc, nit): header of test_review_record_gate_authority_mutations_control_rc_red.sh still says the runner is never executed / 'Outputs CR1..CR5' and its doc Overview (~line 28) says 'this test never runs it', but CR8/CR9 execute a copy of the runner and there are nine cases. PR 202.
- CON-PENDING-V74-FASTCYCLE-TIMEOUTS-N2 (process-doc, nit): manifest row note for run_all.sh says 'invokes 23 heavy member(s)', now 24. PR 202.
- CON-PENDING-V74-FASTCYCLE-TIMEOUTS-N3 (process-doc, nit): CR6 failure text prints 'not refused (rc 2...)' when the refusal came from the wrong check. PR 202.
- CON-PENDING-V74-FASTCYCLE-TIMEOUTS-ROW44 (process-doc, minor): shard planning figures in config/full_suite_unit_timeouts.tsv row 44 predate the 914 s measurement. PR 202 round-1 follow-up.
- CON-PENDING-V74-CUSTODY-UNIT2-F1 (test-instrumentation, minor, MUST-FIX BEFORE the CON-624 evidence-only closure lands: that closure turns this unit red): sandbox has no git and does not copy evidence_closures evidence files, so the first legitimate evidence-only closure turns the unit red. PR 204.
- CON-PENDING-V74-CUSTODY-UNIT2-F2 (test-instrumentation, minor, MUST-FIX BEFORE the CON-624 evidence-only closure lands): D1/D2 fail on legitimate data states (zero backlog with empty ratchet; rows in custody_ratchet_exited.tsv). PR 204.
- CON-PENDING-V74-CUSTODY-UNIT2-F3 (test-instrumentation, minor, MUST-FIX BEFORE the CON-624 evidence-only closure lands): no case asserts exit code vs verdict (mutant P4: engine exit 0 with VERDICT FAIL survived); fix: assert RC=1 in D1 and CTL_RC=REAL_RC in the control. PR 204.
- CON-PENDING-V74-CUSTODY-UNIT2-F4 (process-doc, nit): CUSTODY_MUT_ROOT silently redirects the unit, undocumented. PR 204.
- CON-PENDING-V74-CUSTODY-UNIT2-F5 (process-doc, nit): D2 claim and LIMITATION text broader than proven (anti-widening and evidence-only paths not exercised). PR 204.
- CON-PENDING-V74-CUSTODY-UNIT2-F6 (test-instrumentation, nit): unused C_VERDICT (SC2034) and stale comment about applied_once. PR 204.
- CON-PENDING-V74-CUSTODY-UNIT2-F7 (process-doc, nit): guide Related scripts names untracked scripts/gates/cm_status_custody_sweep.py. PR 204.
- CON-PENDING-V74-ALLOWLIST-README-TWINS (process-doc, important): README.md, README.html and README.pdf must be updated together (the README now names the CHANGELOG twins allow-list) by the governance exporter at a serial step; PR 200 dropped its README.md/.html edits because editing them without regenerating README.pdf turns cm_readme_badges_match_computed RED (Twins 5/7 vs 6/7). Do not hand-edit or overwrite the committed PDF.

## 2027-01-01 stretch 4 additions
- CON-PENDING-V74-PDF-FILE-LINKS-N5-1 (minor source-defect): image-filter path ObjStm (PR 196 round 5).
- CON-PENDING-V74-PDF-FILE-LINKS-N5-1b (process-doc): doc wording for N5-1.
- CON-PENDING-V74-PDF-FILE-LINKS-N5-2 (minor): tokenizer gaps.
- CON-PENDING-V74-PDF-FILE-LINKS-N5-3 (minor): /GoToE and Rendition actions.
- CON-PENDING-V74-PDF-FILE-LINKS-N5-4 (nit): comment nit.
- FACT: scripts/release/lib/ldc_sandbox.sh probe (~l.326) fails when bound paths live under /home; fixer on branch task/v74-ldc-sandbox-home; blocks CON-443.
- CON-PENDING-V74-ALLOWLIST-README-TWINS already listed above (PR 200 round 3).
- CON-PENDING-V74-CUSTODY-UNIT2-R3-2 (minor; CLOSED: covered by the committed 14-case test sandbox_refs_test, PR 205 round 6): no committed test for the sandbox ref retry logic (PR 205 round 4); ship the git shim cases (partial fetch, failing for-each-ref, show-ref rc 128, race add/delete) as a committed test.
- CON-PENDING-V74-CUSTODY-UNIT2-R3-3 (minor): PR 205 round-3 finding R3-3 left as follow-up; also `comm: input is not in sorted order` noise when the sandbox ref list is partial (locale sort mismatch).
- CON-PENDING-V74-JUDGE-MUTANT-CAUGHT-N2 (minor, test-instrumentation): PR 199 round-3 N2: 3 missing self-test rows + 3 mutation rows (W6 strip on final line, W7 `>=` vs `==`, W4 CAUGHT-family scope).
- CON-PENDING-V74-JUDGE-MUTANT-CAUGHT-N3 (minor, process-doc): PR 199 N3: guide bullet 'Checker-mutation final line' in docs/guides/full_suite_runner_guide.md is incomplete.
- CON-PENDING-V74-JUDGE-MUTANT-CAUGHT-N4 (minor, process-doc): PR 199 N4: commits ac2812d55 and 0dfadb823 lack the Roadmap-Item/Co-Authored-By trailers (disclosed in the landing merge message).
- CON-PENDING-V74-JUDGE-MUTANT-CAUGHT-N5 (minor, process-doc): PR 199 N5: guide history rev-57 timestamp 13:38:51Z is listed above rev-56 (14:00Z).
- CON-PENDING-V74-ALLOWLIST-README-TWINS (minor, process-doc; owner=conductor; deadline=before V74 tag): PR 200 F1: main README.md R35 summary still says CHANGELOG.html/pdf are outside the docs-only allow-list, false once #200 landed (merge 967f05131); needs a real tracked item and a README.md+html+pdf edit together.
- CON-PENDING-V74-ALLOWLIST-CITATIONS (nit, process-doc; owner=conductor; deadline=before V74 tag): PR 200 F2: release_pipeline.md function range :443-448 should be :443-447; cite by function name. (F3: no action.)
- CON-PENDING-V74-README-CONTINUATION-ROW-STALE (minor, process-doc; owner=conductor; deadline=before V74 tag): cm_readme_doc_link_freshness fails on main, pre-existing: README CONTINUATION row says rev 25, CONTINUATION is rev 30.
- CON-PENDING-V74-GATE-ENV-ALLOWLIST-DRIFT (minor, test-instrumentation; owner=conductor; deadline=before V74 tag): cm_gate_env_reads_allowlisted fails on main for cm_context_delivery.sh / cm_context_router.sh lines 21-22; fix PR in progress (2027-01-01 stretch 5).
- CON-PENDING-V74-CHECKDEPS-RMWRAPPER-N1 (minor; owner=conductor; deadline=before V74 tag): PR 207 round-1: same defect in sibling scripts/fastcycle/tests/fixtures/triple_harness/f5_check.sh:7-13 (leaks 9 scratch dirs under wrapper-first PATH); fix = same skip or a shared builder.
- CON-PENDING-V74-CHECKDEPS-RMWRAPPER-N2 (minor; owner=conductor; deadline=before V74 tag): PR 207 round-1: false failure when the only `rm` on PATH is a script; fall back to the first script rm.
- CON-PENDING-V74-CHECKDEPS-RMWRAPPER-N3 (nit; owner=conductor; deadline=before V74 tag): PR 207 round-1: template check at line 41 should include rm.
- CON-PENDING-V74-CHECKDEPS-RMWRAPPER-N4 (nit, process-doc; owner=conductor; deadline=before V74 tag): PR 207 round-1: placeholder id needs a real id at intake.
- CON-PENDING-V74-EVIDENCE-SH-COMMIT-CHECKS-WEAKER (important; owner=conductor; deadline=before V74 tag): PR 203 round-2 R2-3: `_ev_commit_checks` in scripts/release/lib/evidence.sh is weaker than the engine (release_all.sh non_generated_changes): a gitlink bump under ignoreSubmodules=all, a symlink add/retarget in docs/, a regular docs file turned into a symlink and chmod +x on README.md are reported VALID; quote/backslash/tab/newline docs paths give a false stale. No production script sources it today; fix before wiring it, with one shared function used by both.
- CON-PENDING-V74-RELEASE-ALL-TEST-RELATIVE-PATH (nit; owner=conductor; deadline=before V74 tag): PR 203 round-2 R2-4: seven GitFlic/GitVerse assertions in tests/release/test_release_all.sh grep the relative path scripts/release/release_all.sh and fail when the suite starts outside the repo root; use an absolute path derived from the test's own location.
- CON-PENDING-V74-CUSTODY-UNIT2-R6-F1 (test-instrumentation, minor; owner=conductor; deadline=before V74 tag): PR 205 round-6: double silent fault (for-each-ref truncates rc0 AND fetch drops the same refs rc0) is accepted with symbolic HEAD; the guide Honest limit must name it.
- CON-PENDING-V74-CUSTODY-UNIT2-R6-F2 (process-doc, minor; owner=conductor; deadline=before V74 tag): PR 205 round-6: cm_status_custody_sweep_sandbox_refs_test.md rev 2 only bumps the number; Overview omits the two HEAD-switch cases and the detached-HEAD rc128 case; Last modified unchanged in both guides.
- CON-PENDING-V74-CUSTODY-UNIT2-R6-F3 (test-instrumentation, nit; owner=conductor; deadline=before V74 tag): PR 205 round-6: retry bound 2 vs 3 not pinned; no case leaves the HEAD ref unlisted after the last try.
- CON-PENDING-V74-CUSTODY-UNIT2-R6-F4 (process-doc, nit; owner=conductor; deadline=before V74 tag): PR 205 round-6: "retried" wording wrong when the switch happens right after enumeration and counts match.
- CON-PENDING-V74-CUSTODY-UNIT2-R6-F5 (nit, pre-existing; owner=conductor; deadline=before V74 tag): PR 205 round-6: zero-ref detached repo with checkout -b right after enumeration is still refused.

## PR 210 (task/v74-tmpchain-n1, head 27574ed2) — Opus round-1 GO-with-follow-ups (registered at landing; owner=conductor; deadline=before V74 tag)
- CON-PENDING-V74-TMPCHAIN-N1-SUBCLAUSE (F1, test-instrumentation, minor; DO FIRST; owner=conductor; deadline=before V74 tag): scripts/fastcycle/tests/test_review_record_subclause_cases.sh lines ~505 and ~663 still `elif [ "$CHAIN_OK" != 1 ]; then skip` for tier-internals and G-T-DOTDOT#1: a crashed chain checker is still read as SKIP, ten checks vanish with rc=77. Fix: exact 0/1 rule at both sites, crash/junk case in the status suite, ledger re-sweep (~3.5 h).
- CON-PENDING-V74-TMPCHAIN-N1-RC (F2, test-instrumentation, minor; owner=conductor; deadline=before V74 tag): checker exit status ignored; `echo 0; exit 1` still SKIP; require rc=0 in all three suites.
- CON-PENDING-V74-TMPCHAIN-N1-TIERCRASH (F3, test-instrumentation, minor; owner=conductor; deadline=before V74 tag): a crash of the 4-argument tier() call on a non-owner-only chain still SKIPs; skip only when tier is really `instance` because of the chain, as r2 case K5 does.
- CON-PENDING-V74-TMPCHAIN-N1-S4 (F4, test-instrumentation, minor; owner=conductor; deadline=before V74 tag): S1-S3 do not cover the `1` branch; mutant turning "checker says 1, wrong tier" FAIL into exit 77 survives; add always-1 case using existing pyshim_one.
- CON-PENDING-V74-TMPCHAIN-N1-HEADER (F5, process-doc, nit; owner=conductor; deadline=before V74 tag): store-tier suite header stale (says not hashed by the kill ledger and 'never skips silently', omits exit 77); changes the suite hash, so batch with SUBCLAUSE/RC/TIERCRASH/S4 with ONE ledger re-sweep.
- CON-PENDING-V74-TMPCHAIN-N1-PRMETA (F6, process-doc, nit; owner=conductor; deadline=before V74 tag): PR 210 had no reviewer request/assignee/self-review per §11.4.297 config; the author's '2 listed EQUIVALENT' claim is wrong: ledger has 321 KILLED and 24 SURVIVED, review_record_equivalent_subclauses.tsv has 24 non-comment lines.
- CON-PENDING-V74-EVIDENCE-NO-RENAMES-R3-2 (nit, process-doc; owner=conductor; deadline=before V74 tag): PR 203 round-3 R3-2: the evidence text of the tests/release/test_release_all.sh row in config/full_suite_unit_timeouts.tsv says the reviewer's 2427 s run was "of the same tree"; it was the round-2 head f3c732734. Reword the row evidence (value 3700 s stays).
- CON-PENDING-V74-FOLLOWUP-REGISTER-NOT-TRACKED (nit, process-doc; owner=conductor; deadline=before V74 tag): follow-up ids live only in the host-local REGISTER.md; `git grep` finds none of them. Import into the tracked store so they survive loss of the host. The handoff docs PR copies this register into docs/handoff/2027-01-05/.

## PR 208 (task/v74-con252-recorder-dirs, head 73c5a27f) — Opus round-4 GO-with-follow-ups (registered at landing; owner=conductor; deadline=before V74 tag)
- CON-PENDING-V74-CON252-R4-F1 (process-doc, minor; owner=conductor; deadline=before V74 tag): docstring/comment say "nothing above it is touched/created" but os.makedirs(real_root) creates missing parents of the root; fix the wording.
- CON-PENDING-V74-CON252-R4-F2 (test-instrumentation, minor; owner=conductor; deadline=before V74 tag): no test for a symlink-to-regular-file in a mirror source (mutant os.stat->os.lstat survives); add the case and adopt the mutant.
- CON-PENDING-V74-CON252-R4-F3 (source-defect, nit; owner=conductor; deadline=before V74 tag): mirror dest `./` on a MISSING root is refused with EEXIST and the root is left created; normpath the dest.
- CON-PENDING-V74-CON252-R4-F4 (test-instrumentation, nit; owner=conductor; deadline=before V74 tag): nothing pins `_make_real_dirs` itself refusing outside paths (mutant D widening the root branch survives).
- B7 MERGE NOTE (PR 208, already in PR body): when B7 lands, task/v74-custody-b3 (d6e208fa2) gives add/add conflicts in the CON-252 guard header, docs_lane_item.md and con252_mermaid_assets_complete_live.md; resolve by keeping PR 208's versions.

## PR 206 (task/v74-ldc-sandbox-home, head ee487079b) — Opus round-4 GO (nits only) (registered at landing; owner=conductor; deadline=before V74 tag)
- CON-PENDING-V74-LDC-SANDBOX-R4-N1 (process-doc, nit; owner=conductor; deadline=before V74 tag): the pack/loose-<hash> allow-list accepts 7 extensions, but only pack/idx/rev were observed from real git; document or narrow the list.
- CON-PENDING-V74-LDC-SANDBOX-R4-N2 (process-doc, nit; owner=conductor; deadline=before V74 tag): the check validates names and types, not file content; documented behaviour, keep the wording explicit.

## PR 213 (task/v74-gate-env-allowlist-drift) — Opus round-1 NO-GO (registered by the round-2 fix; owner=conductor; deadline=before V74 tag)
- CON-PENDING-V74-GATE-ENV-GUARDED-TEST-5FAIL (test-instrumentation; owner=conductor; deadline=before V74 tag): tests/gates/test_gate_env_overrides_guarded.sh reports 112 passed / 5 failed on main and on the merged tree: 4 cases "lib: ... honoured" got the default, plus "library mutant L2 equivalent". The symptom resembles PR 213 finding F1 (CM_GATE_SELF unresolved outside */scripts/gates/). NOT root-caused at registration; see the round-2 report for any root-cause finding.
- ROOT CAUSE (found by the round-2 fix, measured): the library unit cases in tests/gates/test_gate_env_overrides_guarded.sh source scripts/lib/gate_env_override.sh from a bare bash -c with no gate identity, so CM_GATE_SELF is empty and the default-deny CM_GATE_TM_SEAMS allowlist denies every test-mode honour ("_ has no CM_GATE_TM_SEAMS row for V"); the 112-case test predates the allowlist. Fix direction (not done): run those cases through a fake gate under */scripts/gates/ with a seam row, or set CM_GATE_SELF and CM_GATE_TM_SEAMS in the harness. Distinct from F1 (mutant layout), same family (gate identity unresolved).

## PR 215 (task/v74-readme-continuation-row) — Opus round-1 (registered by the round-2 fix; owner=conductor; deadline=before V74 tag)
- CON-PENDING-V74-README-ROW-F5 (process-doc/minor): doc_revision_bump.sh refreshes the README row only when a real bump wrote a docs/ document of THIS clone; a no-op-window retry (no write) never refreshes a row that an earlier failed refresh left stale, and a bump run from another clone (different gen_root) leaves that clone's README row stale. Workaround: run scripts/testing/update_readme_doc_links.sh, then `DOCS=README bash scripts/render/render-governance-twins.sh`.

## PR 216 (task/v74-evidence-sh-commit-checks) — Opus round-1 GO-with-follow-ups at head 2141db695f85 (registered at landing; owner=conductor; deadline=before V74 tag unless stated)
- CON-PENDING-V74-EVIDENCE-MUTANTS-SEPARATOR (important-for-wiring): the evidence mutants file splits rows on '|' but rows contain '||', so stale-symlink-mode-ignored and stale-gitlink-mode-ignored are false kills (the mutated script fails bash -n, rc 2). Five older rows share the defect: inherited-RUN_START_HEAD-kept-at-source, rsh-readonly-check-reads-declare-p-value-glob, preset-RUN_START_HEAD-kept-by-ev_init, rsh-source-site-unguarded-under-set-u, rsh-ev_init-site-unguarded-under-set-u. Fix: use a separator that cannot occur in a row, and count a bash -n failure as NOT-APPLIED, never as a kill.
- CON-PENDING-V74-EVIDENCE-ANCESTOR-UNTESTED (minor, F2): disabling the `merge-base --is-ancestor` check leaves the suite at 268/0. Add a case with a non-ancestor commit that has the same tree.
- CON-PENDING-V74-EVIDENCE-QA-STALE-UNTESTED (minor, F3): the stc cases probe only the retest record, not qa-record-latest. Add a stale-QA-record case.
- CON-PENDING-V74-EVIDENCE-MKTEMP-FAILOPEN-UNTESTED (nit, F4): the mktemp failure path fails open and is not tested.
- CON-PENDING-V74-EVIDENCE-SHORTSHA-ENGINE (must be tracked before wiring): the engine accepts a stale short sha that has a same-named branch, a 41-hex string, and `<sha>~0`. Closes when evidence.sh is wired into release_all.sh; this item must be tracked before that wiring lands.
- CON-PENDING-V74-README-ROW-F5 (restated, round 3; see above): no-op-window retry never refreshes the row; cross-clone run leaves that clone's row stale.
- CON-PENDING-V74-README-ROW-D5 (minor, pre-existing): update_readme_doc_links.sh does not preserve CRLF line endings of README (awk print normalises); README is LF today.
- CON-PENDING-V74-README-ROW-D6 (process-doc, minor): F5 follow-up registered in REGISTER.md and the PR body (this line).
- CON-PENDING-V74-README-ROW-R4-EQUIV (SUPERSEDED by CON-PENDING-V74-README-ROW-R4-1; the equivalence claim is wrong) (test-instrumentation, nit): the generator mutant "section-write status ignored" is not separately killable: a dying command in the && chain always drops the END marker, so the marker-count and line-count checks catch the same case (defence in depth). Documented, not a gap.
- CON-PENDING-V74-README-ROW-R4-1 (test-instrumentation, minor; Opus round-4 GO-with-follow-ups at head 1e2f96f064ce; owner=conductor; deadline=before V74 tag): the generator mutant "section-write status ignored" is NOT equivalent. Counterexample: a README with a whole-line END marker and no BEGIN marker makes `cat rows` die; the mutant exits rc=0 and writes a table with no rows, while the shipped code exits rc=1. Add that fixture to tests/testing/test_update_readme_doc_links_concurrency.sh (RED against the mutant, GREEN on shipped code) and correct the PR #215 body sentence that claimed equivalence.
