# Findings — index

**Revision:** 30
**Last modified:** 2026-12-23T21:45:00Z

Index of every Markdown document under `docs/findings/`. This file exists so that no document below is
an orphan: `docs/README.md` links this index by path, and every measured finding under `docs/findings/`
is linked from here (§11.4.212 — no document may be unreachable from the README). Link text and the
purpose column are each document's own H1 and its own opening finding, read from the file itself;
nothing here is invented (§11.4.6).

**50 documents** (measured 2026-12-22: 51 `.md` files minus this index; the earlier "46" and the first-draft "48" were low; the two long-unlisted CON-446/516/517 documents are now linked). (2026-12-22, `task/v74-docsync-2026-12-22`: +1 unfiled follow-up register.) (2026-12-21, `task/con537-s1`: +2 CON-537 documents on the merge of `main` 497dc7bd.) (2026-12-21, `task/v74-scanner-cluster`: +1 for the scanner structural owed-items note.) (2026-12-21, `task/v74-cycle-time`: +1 for the parked base-sweep cache note.) (2026-12-21, `task/v74-git-env-class`: +1 for the git-env review follow-ups; 40 `.md` files before this branch, 41 after, minus this index.) (2026-12-21, `task/main-spotted-fixes`: +1 for the mainfix review follow-ups; the 39 stated below are the count before this branch.) (Counted 2026-12-21 on the merge of `main` e3362778 into `task/v74-con654-oracle`: 40 `.md` files minus this index, including the CON-654 review follow-ups finding; each is linked below. Before this branch's document: 38.)

| Document | What it holds |
| --- | --- |
| [Unfiled follow-up register — PRs #94 to #102 (2026-12-22)](unfiled_followups_prs_94_102_2026-12-22.md) | Every `CON-PENDING-*` placeholder named in PRs #94 to #129 plus retest-risk findings, one line each with its source; no id minted. |
| [CON-446/516/517 round-3 follow-ups](con446_516_517_round3_followups_2026-12-20.md) | Items left open by round 3 of the landing-check judge branch, after reviews `con446_r2b` and `con446_r1b`; nothing claimed fixed. |
| [CON-446/516/517 structural landing-check judge](con446_516_517_structural_2026-12-21.md) | Findings, break-glass and post-landing steps of the structural landing-check judge. |
| [CON-537 sync-engine forward fix](con537_sync_engine_forward_fix_2026-12-18.md) | Review findings, fixes and owed items of the failed-write work-tree compare. |
| [CON-537 settle-decision inventory](con537_settle_decision_inventory.md) | Every member of the "is this path provably not the write's" decision, with its test and breaking mutant. |
| [Base-sweep verdict cache — parked (CON-PENDING-CYCLE-TIME-CACHE)](cycle_time_cache_parked_2026-12-21.md) | Review findings F2/F3/F4/F5/F9/F10 that a safe redo of the base-sweep cache must satisfy; the code is in commit 67aa66cd. |
| [Two heavy mutation tests red on base (CON-PENDING-CYCLE-TIME-REDBASE)](covenant_suite_mutation_tests_red_on_base_2026-12-21.md) | Measured red on base d15431ca, also in the ambient env; placeholder, not fixed in the cycle-time PR. |
| [Git-env class (CON-402) — owed follow-ups from review round 2 (2026-12-21)](git_env_class_review_followups_2026-12-21.md) | Placeholders CON-PENDING-GIT-ENV-SOURCED-DATA, -R2-4, -R2-5, -STRAY-NORM, -TS-FORM, -CENSUS-SEAM and B4 TMPDIR fragility; the R2-5 landing condition (full host_limits mutation rc UNCONFIRMED). |
| [Main-spotted-fixes — owed follow-ups from review round 3 (2026-12-21)](mainfix_review_followups_2026-12-21.md) | Placeholders CON-PENDING-MAINFIX-R3-1, -R3-2 and -R3-6: the DAA-A7 mutation pair, the stale-leftover and produce-fingerprint mutants, the interrupted-TG3 cleanup. |
| [README badge row — owed follow-ups from review round 1 (2026-12-21)](readme_badges_followups_2026-12-21.md) | Placeholders for the Version-badge regex, count-drift design, stale root twins, the gate-counter fix (N2), the Twins content-identity gap (N3) and missing open-defects/readiness badges. |
| [`cm_agent_type_label.sh` hangs on a pipe read, blocking its own mutation test](agent_type_label_gate_hang.md) | The gate blocks on an orphaned pipe read: not slow, CANNOT finish. |
| [CM-COVENANT-114-N-PROPAGATION — the ONE root cause](covenant_propagation_divergence_2026-12-03.md) | Every wrapper executed: 116 covenant propagation gates exist, 115 PASS, 1 FAIL — the single divergence and its root cause. |
| [GitHub release blocker — the 366-day fine-grained-PAT policy, and why it does not block the release](github_release_blocker.md) | The fine-grained-PAT expiry policy constrains *creating* a credential, not *using* the credentials this host already holds. |
| [Efficiency and quality audit — measured, v77](efficiency_audit_v77.md) | 85 commits produced zero closures and zero pushed history — root causes and 4 decidable acceptance conditions. |
| [Header and manifest gates: follow-ups and open items (2026-12-18)](header_manifest_gates_followups_2026-12-18.md) | CON-678 link, the `doc_revision_bump.sh` trailing-text defect, owed load failures and review observations O1 to O5. |
| [CON-446/516/517 round 2: follow-ups (2026-12-20)](con446_516_517_round2_followups_2026-12-20.md) | CON-PENDING-README-BADGE-DRIFT (main badge check red) and the stated limits of the trusted-runner check. |
| [Generated-artefact churn — causal chains and the single-writer gate](generated_artifacts_churn_2026-12-08.md) | Which of the audit's "generated" files really have a writer, the export-twin churn the audit missed, and the decidable gate that enforces cause-in-the-same-commit. |
| [GitVerse HTTP 415 — root cause, measured 13 ways](gitverse_415_root_cause.md) | The measured root cause of the GitVerse HTTP 415 response, established by 13 independent probes. |
| [HelixQA incorporation gap — 6 of 8 `replace` targets missing, and no QA bank runs](helixqa_gap.md) | The `HelixQA` test type (§11.4.27(B)) as incorporated at `submodules/helixqa`: the incorporation gap and the absent bank runs. |
| [Pay-as-you-go default-tier remediation — `CM-PAYG-DEFAULT-CHEAP-TIER` (§11.4.301)](payg_remediation.md) | `scripts/gates/cm_payg_default_cheap_tier.sh` reports 32 of the 70 provider aliases defaulting to a forbidden expensive tier and 6 more untierable, after 7 aliases were cleared by endpoint evidence; every remaining alias has an operator command. |
| [Queue T005 — CON-574 and CON-624: both verdicts, and whether the §11.4.301 collision is real](queue_t005_con_574_con_624.md) | CON-624's anchor-collision premise is false on `main` — §11.4.301 heads one mandate and the two tied rules landed as §11.4.302 and §11.4.303; CON-574's report never leaked a value, and its per-file report is lost. |
| [`release_all.sh --record-retest-evidence` — owed items not yet filed (UNFILED - owed), 2026-12-15](s1_retest_evidence_unfiled_2026-12-15.md) | Two pre-existing record-mode defects from the CON-2022 review round 4 (a failing `git status` read as clean; the log path written into the JSON unescaped) and one index gap, each with no tracker row, held here until the id allocator lands on `main`. |
| [Phantom clause citations — 6 measured, not 17, not 0](phantom_clause_citations_2026-12-03.md) | The measured count of clause citations that resolve to no defined clause: 6, with the measurement that establishes it. |
| [Phantom clause citations — per-citation analysis and mechanical repair plan](phantom_clause_citations_analysis.md) | Per-citation analysis of the six phantom citations measured on 2026-12-03, with the mechanical repair plan. |
| [CON-654 oracle annotation — review round 1 follow-ups (UNFILED - owed), 2026-12-21](con654_oracle_review_followups_2026-12-21.md) | Seven minor-class review findings (F1-F7) and five author proposals of the CON-654 oracle-annotation change, each with a `CON-PENDING-CON654-*` placeholder and no tracker row. |
| [Release-tag readers — owed items not yet filed (UNFILED - owed), 2026-12-15](release_tag_readers_unfiled_2026-12-15.md) | Owed work from rounds 4 and 5 of the `-pre-N` grammar item: four round-4 items, two tag readers the round-4 inventory missed, the twelve round-5 findings, three surviving reviewer mutants, an id collision, two stale tracker rows and a gap in this index, plus the placeholders for the two operator decisions and the canon amendment, each with no tracker row, held here until the id allocator lands on `main`. |
| [Dynamic host limits, review r2 — owed items not yet filed (UNFILED - owed), 2026-12-15](dynamic_limits_r2_unfiled_2026-12-15.md) | Three owed items found while fixing review r2 of `vehicle/dynamic-limits`: an unimplemented documented override, cgroup v1 not read, and one preflight branch no fixture can reach. |
| [v74 wrap-up — owed items not yet filed (UNFILED - owed), 2026-12-09](v74_wrapup_unfiled_items_2026-12-09.md) | Twelve owed items with no tracker row, held here until the id allocator lands on `main`; deduplicated against the main DB. |
| [Wave-36 gate audit — 18 named, 18 REAL, but the class claim covered only 2 of them](wave_gate_audit_2026-12-03.md) | The wave-36 gate audit: 18 gates named, 18 real, and the class claim that covered only 2 of them. |
| [Triage group 3b: owed items (UNFILED - owed (triage group 3b))](triage_group_3b_owed.md) | Owed items found while fixing the CON-655 symlink writers: pre-existing test, gate and instrument defects not caused by that change, held here until they are filed. |
| [Verification of four agent-reported findings — v76](verification_v76.md) | Verification of four agent-reported findings in v76: what each claim was measured to be. |
| [Agent brief sizing — an entire wave was lost to over-scoped briefs](agent-brief-sizing.md) | A wave of 10 parallel agents was lost to over-scoped briefs; the document records what happened and the sizing lesson. |
| [Anthropic subscriptions cannot be distinguished by credential — the guarantee must be honest](anthropic-identity-impossible.md) | The stored `anthropic` credential carries exactly four fields, none identifying the account, so the distinct-subscription guarantee must be stated honestly (a design constraint, not a bug). |
| [Claude API failure — root cause: no slot is published, so every route returns 401](claude-api-failure-root-cause.md) | First diagnosis of the operator's Claude API failure (no slot published, every route 401); corrected by `live-model-verification.md`. |
| [CON-653 — git-env class scrub, `scripts/gates/` slice (attempt 3)](con653_git_env_scrub_scripts_gates.md) | Census of 324 unscrubbed git-env files, the `scripts/gates/` slice scrubbed (104 files), 220 remaining after. |
| [Triage group 6 — review round 2 follow-ups](g6_review_round2.md) | Options for the duplicate §11.4.212 checks (undecided), census-ratchet follow-up, BLIND-vs-FAIL note for the exported-doc gate. |
| [Triage group 6 — review round 3 findings, structural round 4 and pending questions](g6_review_round3.md) | The verdict rule that replaced BLIND-over-FAIL in the exported-doc gate, the verdict matrix that replaced point-fixing after the round-5 NO-GO, the pending STEP 5e poppler question, the recorded decision on the two §11.4.212 gates, pre-existing items (UNFILED - owed). |
| [Triage group 6 — review round 4 findings and round 5 (structural) fix](g6_review_round4.md) | Per-finding dispositions R4-1..R4-15 for the exported-doc gate, the axes added to its mutation test, and the trailer restatement list. |
| [Triage group 6 — review round 5 findings and the review-protocol-v2 fix round](g6_review_round5.md) | Dispositions G6S-R5-1..18 for the exported-doc gate, the classes closed, the unfiled follow-ups and the trailer restatement. |
| [TUI sluggishness — host oversubscription, measured, self-inflicted](host_saturation_from_oversubscription.md) | The measured cause of the sluggish TUI: the host was oversubscribed by the session's own load. |
| [Kimi: the region was never the problem — the subscription has hit its weekly limit](kimi-quota-exhausted-not-region.md) | Decisive: the Kimi login worked and the subscription is at its weekly quota; replaces the region hypothesis. |
| [Kimi region is HARDCODED to the mainland endpoint — the operator's subscriptions are global](kimi-region-hardcoded-wrong.md) | Upstream defect: the region is hardcoded to the mainland endpoint while the subscriptions are on kimi.ai; a workaround was applied. |
| [Kimi is unusable because its stored token EXPIRED 50 days ago](kimi-token-expired.md) | Measured blocker: the stored Kimi token expired 50 days before the measurement. |
| [LIVE model verification — Claude works, Kimi does not, and my earlier diagnosis was wrong](live-model-verification.md) | Live calls show Claude works and Kimi does not; corrects `claude-api-failure-root-cause.md`. |
| [LIVE model availability matrix — Opus is rate-limited, not broken](model-availability-live-matrix.md) | One live call per model: which models answer today and why the others do not. |
| [`pi-msub` identity hash is secret-derived — false PASS on Kimi re-login](msub-identity-defect.md) | Defect: the identity hash was derived from a secret and gave a false PASS on re-login; FIXED 2026-12-07, identity now from a stable account claim. |
| [TUI glitchiness — measured cause and the only real fix](tui_glitch_root_cause_measured.md) | The measured cause of the glitchy TUI when active-agent counts change, and the only real fix. |
| [Warning triage — every warning emitted this cycle, classified](warning-triage.md) | Every warning emitted during the cycle, each classified (real and misdirecting, real and informational, cosmetic, false, or pre-existing advisory). |
| [Scratch-root library: decision inventory](scratch_root_decision_inventory_2026-12-18.md) | The decisions, mutant count and mutation-run evidence behind `scratch_root.sh` / `scratch_root.py` and the signal-guarded mutation runner. |
| [Scanner structural replacement — owed items not yet filed (UNFILED - owed), 2026-12-21](scanner_structural_owed_2026-12-21.md) | Acceptance-run triage (1558 findings, no bulk allow list) and the owed needles, fixtures, reasons, mutants and custody items. |


## Machine-readable companions

The `docs/findings/` directory also carries the ratchet and ledger data these findings were measured
from (`.tsv` / `.jsonl`, not documents, so they are listed here rather than indexed as orphans):
`gate_triage_522.tsv`, `md_db_sync_ratchet.tsv`, `python_lint_ratchet.tsv`, `reopens_docs_ratchet.tsv`,
`script_docs_ratchet.tsv`, `unchecked_throwing_call_ratchet.tsv`, `zero_findings_class_kinds.tsv`,
`zero_findings_ledger.jsonl` and `zero_findings_ratchet.tsv`.
