# Findings — index

**Revision:** 9
**Last modified:** 2026-12-18T00:00:00Z

Index of every Markdown document under `docs/findings/`. This file exists so that no document below is
an orphan: `docs/README.md` links this index by path, and every measured finding under `docs/findings/`
is linked from here (§11.4.212 — no document may be unreachable from the README). Link text and the
purpose column are each document's own H1 and its own opening finding, read from the file itself;
nothing here is invented (§11.4.6).

**17 documents.**

| Document | What it holds |
| --- | --- |
| [`cm_agent_type_label.sh` hangs on a pipe read, blocking its own mutation test](agent_type_label_gate_hang.md) | The gate blocks on an orphaned pipe read: not slow, CANNOT finish. |
| [CM-COVENANT-114-N-PROPAGATION — the ONE root cause](covenant_propagation_divergence_2026-12-03.md) | Every wrapper executed: 116 covenant propagation gates exist, 115 PASS, 1 FAIL — the single divergence and its root cause. |
| [GitHub release blocker — the 366-day fine-grained-PAT policy, and why it does not block the release](github_release_blocker.md) | The fine-grained-PAT expiry policy constrains *creating* a credential, not *using* the credentials this host already holds. |
| [Efficiency and quality audit — measured, v77](efficiency_audit_v77.md) | 85 commits produced zero closures and zero pushed history — root causes and 4 decidable acceptance conditions. |
| [Generated-artefact churn — causal chains and the single-writer gate](generated_artifacts_churn_2026-12-08.md) | Which of the audit's "generated" files really have a writer, the export-twin churn the audit missed, and the decidable gate that enforces cause-in-the-same-commit. |
| [GitVerse HTTP 415 — root cause, measured 13 ways](gitverse_415_root_cause.md) | The measured root cause of the GitVerse HTTP 415 response, established by 13 independent probes. |
| [HelixQA incorporation gap — 6 of 8 `replace` targets missing, and no QA bank runs](helixqa_gap.md) | The `HelixQA` test type (§11.4.27(B)) as incorporated at `submodules/helixqa`: the incorporation gap and the absent bank runs. |
| [Pay-as-you-go default-tier remediation — `CM-PAYG-DEFAULT-CHEAP-TIER` (§11.4.301)](payg_remediation.md) | `scripts/gates/cm_payg_default_cheap_tier.sh` reports 32 of the 70 provider aliases defaulting to a forbidden expensive tier and 6 more untierable, after 7 aliases were cleared by endpoint evidence; every remaining alias has an operator command. |
| [Queue T005 — CON-574 and CON-624: both verdicts, and whether the §11.4.301 collision is real](queue_t005_con_574_con_624.md) | CON-624's anchor-collision premise is false on `main` — §11.4.301 heads one mandate and the two tied rules landed as §11.4.302 and §11.4.303; CON-574's report never leaked a value, and its per-file report is lost. |
| [`release_all.sh --record-retest-evidence` — owed items not yet filed (UNFILED - owed), 2026-12-15](s1_retest_evidence_unfiled_2026-12-15.md) | Two pre-existing record-mode defects from the CON-2022 review round 4 (a failing `git status` read as clean; the log path written into the JSON unescaped) and one index gap, each with no tracker row, held here until the id allocator lands on `main`. |
| [Phantom clause citations — 6 measured, not 17, not 0](phantom_clause_citations_2026-12-03.md) | The measured count of clause citations that resolve to no defined clause: 6, with the measurement that establishes it. |
| [Phantom clause citations — per-citation analysis and mechanical repair plan](phantom_clause_citations_analysis.md) | Per-citation analysis of the six phantom citations measured on 2026-12-03, with the mechanical repair plan. |
| [v74 wrap-up — owed items not yet filed (UNFILED - owed), 2026-12-09](v74_wrapup_unfiled_items_2026-12-09.md) | Twelve owed items with no tracker row, held here until the id allocator lands on `main`; deduplicated against the main DB. |
| [Wave-36 gate audit — 18 named, 18 REAL, but the class claim covered only 2 of them](wave_gate_audit_2026-12-03.md) | The wave-36 gate audit: 18 gates named, 18 real, and the class claim that covered only 2 of them. |
| [Verification of four agent-reported findings — v76](verification_v76.md) | Verification of four agent-reported findings in v76: what each claim was measured to be. |
| [Scheduler policy: unreadable PSI / loadavg input (operator decision 2026-12-16)](jev_scheduler_unreadable_psi_policy.md) | When the memory pressure input is unreadable the Jev calibration scheduler fails closed (exit 2); CPU PSI and loadavg stay log-and-continue. |
| [Jev calibration: owed items found in review round 1 (fresh budget) of `vehicle/jev-calib-adaptive`](jev_calibration_owed_2026-12-16.md) | Owed items with no tracker id (UNFILED - owed), held here until the id allocator lands. |

## Machine-readable companions

The `docs/findings/` directory also carries the ratchet and ledger data these findings were measured
from (`.tsv` / `.jsonl`, not documents, so they are listed here rather than indexed as orphans):
`gate_triage_522.tsv`, `md_db_sync_ratchet.tsv`, `python_lint_ratchet.tsv`, `reopens_docs_ratchet.tsv`,
`script_docs_ratchet.tsv`, `unchecked_throwing_call_ratchet.tsv`, `zero_findings_class_kinds.tsv`,
`zero_findings_ledger.jsonl` and `zero_findings_ratchet.tsv`.
