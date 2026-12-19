# Findings — index

**Revision:** 20
**Last modified:** 2026-12-19

Index of every Markdown document under `docs/findings/`. This file exists so that no document below is
an orphan: `docs/README.md` links this index by path, and every measured finding under `docs/findings/`
is linked from here (§11.4.212 — no document may be unreachable from the README). Link text and the
purpose column are each document's own H1 and its own opening finding, read from the file itself;
nothing here is invented (§11.4.6).

**42 documents.** (Counted 2026-12-18 with `ls docs/findings/*.md | wc -l` = 43, minus this index: every document
below is linked once.)

| Document | What it holds |
| --- | --- |
| [`cm_agent_type_label.sh` hangs on a pipe read, blocking its own mutation test](agent_type_label_gate_hang.md) | The gate blocks on an orphaned pipe read: not slow, CANNOT finish. |
| [CM-COVENANT-114-N-PROPAGATION — the ONE root cause](covenant_propagation_divergence_2026-12-03.md) | Every wrapper executed: 116 covenant propagation gates exist, 115 PASS, 1 FAIL — the single divergence and its root cause. |
| [GitHub release blocker — the 366-day fine-grained-PAT policy, and why it does not block the release](github_release_blocker.md) | The fine-grained-PAT expiry policy constrains *creating* a credential, not *using* the credentials this host already holds. |
| [Efficiency and quality audit — measured, v77](efficiency_audit_v77.md) | 85 commits produced zero closures and zero pushed history — root causes and 4 decidable acceptance conditions. |
| [Generated-artefact churn — causal chains and the single-writer gate](generated_artifacts_churn_2026-12-08.md) | Which of the audit's "generated" files really have a writer, the export-twin churn the audit missed, and the decidable gate that enforces cause-in-the-same-commit. |
| [GitVerse HTTP 415 — root cause, measured 13 ways](gitverse_415_root_cause.md) | The measured root cause of the GitVerse HTTP 415 response, established by 13 independent probes. |
| [HelixQA incorporation gap — 6 of 8 `replace` targets missing, and no QA bank runs](helixqa_gap.md) | The `HelixQA` test type (§11.4.27(B)) as incorporated at `submodules/helixqa`: the incorporation gap and the absent bank runs. |
| [Id allocator: structural replacement after review r5 of revision 9 (revision 10)](id_allocator_convergence_round10.md) | Review r5 returned NO-GO at the last round of the budget; revision 10 replaces the database read: a private snapshot read twice, tables listed from the catalogue, a virtual table read only when proven to be a full-text table with stored text, ASCII-only folding, and the reviewer's eight mutants adopted. |
| [Id allocator: fix round after review r6 of revision 10 (revision 11)](id_allocator_convergence_round11.md) | Review r6 (round 1 of the new budget) returned NO-GO: revision 10 trusted a table's NAME (`<name>_content` listed as `shadow`) and named a contentless table's ids free; revision 11 reads every full-text table through the table, counts a NULL only when a rolled-back sentinel write proves it stored, reads a symlinked copy's parts at the target, opens parts without waiting, caps their size and makes a super-journal BLIND. |
| [Id allocator: structural round after review r7 of revision 11 (revision 12)](id_allocator_convergence_round12.md) | Review r7 (round 2 of the budget) returned NO-GO: the stored-NULL proof's own write fired a trigger the database defines and named a contentless table's id free; revision 12 runs the proof on a connection with triggers and foreign keys off (read back), refuses a shadow table that has any trigger, cross-checks that the rows did not change, adds sqlite's whole-file b-tree check, and enumerates the class member by member. |
| [Id allocator: fix round after review r8 of revision 12 (revision 13)](id_allocator_convergence_round13.md) | The record of revision 13: never resolve a name or read SQL the database supplies. |
| [Id allocator: answer to review s3 of the structural replacement v2 (reflogs read)](id_allocator_review_s3_fixes.md) | Review s3 returned NO-GO; the operator decided to read the reflogs: what each finding S3-1 to S3-14 became, the reflog expiry facts, the git floor 2.45 and the list of earlier commits without a parseable trailer. |
| [Id allocator review convergence: round 3 (structural round)](id_allocator_convergence_round3.md) | Round-1 E8 and round-2 S2 are one class (membership of the database-copy source set) and F5 reappeared; revision 3 closes both class-wide. |
| [Id allocator review convergence: round 4 (structural round)](id_allocator_convergence_round4.md) | Classes (a) membership and (b) the int64 id domain reappeared for the third time; revision 4 replaces them with a three-outcome membership predicate, one bounded digit parser and NUL- or length-framed git output. |
| [Id allocator review convergence: round 5 (last round of the budget)](id_allocator_convergence_round5.md) | N1 is the first member of the class "content a source skips"; revision 5 reads every blob in every view it can decode, an unexpandable container is CANNOT READ, and the class is enumerated member by member. |
| [Id allocator: structural replacement after review round 5 (revision 6)](id_allocator_convergence_round6.md) | Round 5 returned NO-GO at R_max 5; revision 6 replaces the text-extraction structure under a fresh budget; its independent review returned GO-with-follow-ups. |
| [Id allocator: structural round after review r2 of revision 7 (revision 8)](id_allocator_convergence_round8.md) | Review r2 returned NO-GO; revision 8 proves the database read and the advisory decision with one case table each, adopts the reviewer mutants verbatim, reads TEXT as bytes and prints each pair once. |
| [Id allocator: fix round after review r4 of revision 8 (revision 9)](id_allocator_convergence_round9.md) | Review r4 returned NO-GO; revision 9 generates the database-read contract as a cross product of copy sources and read rules, adopts eight reviewer mutants verbatim, keeps non-UTF-8 titles apart and reports a contentless FTS table as CANNOT READ. |
| [id_allocator, structural replacement v2, round 1](id_allocator_convergence_v2_round1.md) | A reader that returns nothing, or less than the truth, was read as "nothing there". |
| [id_allocator, decision-point inventory: every place that can hand out an id something else holds (CON-2001)](id_allocator_decision_points.md) | Every decision point of the allocator that can give out a held id, with the test that proves it and the registered mutant that makes it wrong (round 5 of v2). |
| [id_allocator, follow-ups of review rounds 2 to 5 of v2 (CON-2001)](id_allocator_followups.md) | Non-blocking findings N1 to N10 not fixed in the vehicle; each is UNFILED - owed and must become a tracked item after the allocator lands. |
| [Id collisions CON-2021..CON-2026 and the stale "next free CON-2021" (UNFILED - owed)](id_collisions_con_2021_2026.md) | Six ids minted twice by two branches after the allocator was written, plus CON-047/381/624/652; to be linked, never renumbered, once the allocator lands. |
| [Pay-as-you-go default-tier remediation — `CM-PAYG-DEFAULT-CHEAP-TIER` (§11.4.301)](payg_remediation.md) | `scripts/gates/cm_payg_default_cheap_tier.sh` reports 32 of the 70 provider aliases defaulting to a forbidden expensive tier and 6 more untierable, after 7 aliases were cleared by endpoint evidence; every remaining alias has an operator command. |
| [Queue T005 — CON-574 and CON-624: both verdicts, and whether the §11.4.301 collision is real](queue_t005_con_574_con_624.md) | CON-624's anchor-collision premise is false on `main` — §11.4.301 heads one mandate and the two tied rules landed as §11.4.302 and §11.4.303; CON-574's report never leaked a value, and its per-file report is lost. |
| [`release_all.sh --record-retest-evidence` — owed items not yet filed (UNFILED - owed), 2026-12-15](s1_retest_evidence_unfiled_2026-12-15.md) | Two pre-existing record-mode defects from the CON-2022 review round 4 (a failing `git status` read as clean; the log path written into the JSON unescaped) and one index gap, each with no tracker row, held here until the id allocator lands on `main`. |
| [Phantom clause citations — 6 measured, not 17, not 0](phantom_clause_citations_2026-12-03.md) | The measured count of clause citations that resolve to no defined clause: 6, with the measurement that establishes it. |
| [Phantom clause citations — per-citation analysis and mechanical repair plan](phantom_clause_citations_analysis.md) | Per-citation analysis of the six phantom citations measured on 2026-12-03, with the mechanical repair plan. |
| [v74 wrap-up — owed items not yet filed (UNFILED - owed), 2026-12-09](v74_wrapup_unfiled_items_2026-12-09.md) | Twelve owed items with no tracker row, held here until the id allocator lands on `main`; deduplicated against the main DB. |
| [Wave-36 gate audit — 18 named, 18 REAL, but the class claim covered only 2 of them](wave_gate_audit_2026-12-03.md) | The wave-36 gate audit: 18 gates named, 18 real, and the class claim that covered only 2 of them. |
| [Verification of four agent-reported findings — v76](verification_v76.md) | Verification of four agent-reported findings in v76: what each claim was measured to be. |
| [Agent brief sizing — an entire wave was lost to over-scoped briefs](agent-brief-sizing.md) | A wave of 10 parallel agents was lost to over-scoped briefs; the document records what happened and the sizing lesson. |
| [Anthropic subscriptions cannot be distinguished by credential — the guarantee must be honest](anthropic-identity-impossible.md) | The stored `anthropic` credential carries exactly four fields, none identifying the account, so the distinct-subscription guarantee must be stated honestly (a design constraint, not a bug). |
| [Claude API failure — root cause: no slot is published, so every route returns 401](claude-api-failure-root-cause.md) | First diagnosis of the operator's Claude API failure (no slot published, every route 401); corrected by `live-model-verification.md`. |
| [CON-653 — git-env class scrub, `scripts/gates/` slice (attempt 3)](con653_git_env_scrub_scripts_gates.md) | Census of 324 unscrubbed git-env files, the `scripts/gates/` slice scrubbed (104 files), 220 remaining after. |
| [TUI sluggishness — host oversubscription, measured, self-inflicted](host_saturation_from_oversubscription.md) | The measured cause of the sluggish TUI: the host was oversubscribed by the session's own load. |
| [Kimi: the region was never the problem — the subscription has hit its weekly limit](kimi-quota-exhausted-not-region.md) | Decisive: the Kimi login worked and the subscription is at its weekly quota; replaces the region hypothesis. |
| [Kimi region is HARDCODED to the mainland endpoint — the operator's subscriptions are global](kimi-region-hardcoded-wrong.md) | Upstream defect: the region is hardcoded to the mainland endpoint while the subscriptions are on kimi.ai; a workaround was applied. |
| [Kimi is unusable because its stored token EXPIRED 50 days ago](kimi-token-expired.md) | Measured blocker: the stored Kimi token expired 50 days before the measurement. |
| [LIVE model verification — Claude works, Kimi does not, and my earlier diagnosis was wrong](live-model-verification.md) | Live calls show Claude works and Kimi does not; corrects `claude-api-failure-root-cause.md`. |
| [LIVE model availability matrix — Opus is rate-limited, not broken](model-availability-live-matrix.md) | One live call per model: which models answer today and why the others do not. |
| [`pi-msub` identity hash is secret-derived — false PASS on Kimi re-login](msub-identity-defect.md) | Defect: the identity hash was derived from a secret and gave a false PASS on re-login; FIXED 2026-12-07, identity now from a stable account claim. |
| [TUI glitchiness — measured cause and the only real fix](tui_glitch_root_cause_measured.md) | The measured cause of the glitchy TUI when active-agent counts change, and the only real fix. |
| [Warning triage — every warning emitted this cycle, classified](warning-triage.md) | Every warning emitted during the cycle, each classified (real and misdirecting, real and informational, cosmetic, false, or pre-existing advisory). |


## Machine-readable companions

The `docs/findings/` directory also carries the ratchet and ledger data these findings were measured
from (`.tsv` / `.jsonl`, not documents, so they are listed here rather than indexed as orphans):
`gate_triage_522.tsv`, `md_db_sync_ratchet.tsv`, `python_lint_ratchet.tsv`, `reopens_docs_ratchet.tsv`,
`script_docs_ratchet.tsv`, `unchecked_throwing_call_ratchet.tsv`, `zero_findings_class_kinds.tsv`,
`zero_findings_ledger.jsonl` and `zero_findings_ratchet.tsv`.
