# Mandated-artefact audit — 2026-12-05 (CON-671)

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:24:07Z |
| Status | active |

## Table of contents

- [Scope](#scope)
- [Why this audit exists](#why-this-audit-exists)
- [Summary](#summary)
- [F1 — silent gaps (a rule claimed in force, nothing enforcing or recording it)](#f1-silent-gaps-a-rule-claimed-in-force-nothing-enforcing-or-recording-it)
  - [F1 evidence](#f1-evidence)
- [F2 — present but unwired (the file exists; nothing invokes it)](#f2-present-but-unwired-the-file-exists-nothing-invokes-it)
  - [F2 evidence](#f2-evidence)
- [F3 — full ledger (all 35 rows)](#f3-full-ledger-all-35-rows)
- [Evidence appendix](#evidence-appendix)
- [Method and control needles](#method-and-control-needles)
- [What would close each gap](#what-would-close-each-gap)
- [Honest boundary (§11.4.6)](#honest-boundary-1146)

**Roadmap-Item:** CON-671  
**Status:** read-only audit — no fixes applied

## Scope

Every anchor in `Constitution.md` that names a concrete artefact — a document, a script, a gate, a data file, a registry — checked for **existence**, **wiring** (a live invocation site, never a prose mention) and **freshness**.

## Why this audit exists

`§11.4.227` records that an anchor's done state is its SEAM landing, not its TEXT landing. A rule that mandates a file which does not exist, or exists and nothing reads, is in the worse-than-nothing state: the corpus reports the rule in force while nothing enforces or records it. This audit applies exactly that test.

## Summary

| Measure                                                    | Count |
|------------------------------------------------------------|-------|
| Mandates audited                                           | 35    |
| Artefact exists at the mandated path                       | 11    |
| Exists only in part, or under another path                 | 5     |
| Absent entirely                                            | 19    |
| Wired — a live invocation site exists                      | 10    |
| Not wired — absent, or present with no caller              | 25    |
| Present but stale                                          | 2     |
| Silent gap — absent AND no deferral row names it           | 5     |
| Registered debt — absent, deferral row names the owed gate | 15    |
| Present but unwired                                        | 4     |

The distinction that carries this audit is **silent gap vs registered debt**. `§11.4.227(A)` makes it legal for a named gate to be unimplemented only while a registered deferral row in `scripts/gates/gate_ledger_deferrals.tsv` names its tracked item. An artefact absent with **zero** deferral rows is a state the registry does not know about — the constitution-fiction class.

## F1 — silent gaps (a rule claimed in force, nothing enforcing or recording it)

| Anchor    | What is mandated                                                                          | Exists | Wired | Fresh | Status     |
|-----------|-------------------------------------------------------------------------------------------|--------|-------|-------|------------|
| §11.4.22  | Docs-only commit wrapper `scripts/commit_docs.sh` (staged doc-set list, own flock)        | no     | no    | n/a   | silent-gap |
| §11.4.32  | `scripts/verify-all-constitution-rules.sh` invoked after every constitution pull          | no     | no    | n/a   | silent-gap |
| §11.4.46  | `scripts/testing/recent_work_validate.sh` (writes /data/local/tmp/.recent_work_validated) | no     | no    | n/a   | silent-gap |
| §11.4.56  | `scripts/testing/generate_status_summary.sh` two-audience generator                       | no     | no    | n/a   | silent-gap |
| §11.4.234 | Dedicated commit/push script `scripts/commit-push-all.sh` as the single entrypoint        | no     | no    | n/a   | silent-gap |

### F1 evidence

- **§11.4.22** — Docs-only commit wrapper `scripts/commit_docs.sh` (staged doc-set list, own flock)  
  ``ls scripts/commit_docs.sh` -> No such file; `git ls-files | grep -iE 'commit_all|commit-push-all|commit_docs'` -> 0 rows; `grep -icE 'commit.?wrapper|commit_all|commit-push-all|commit_docs' scripts/gates/gate_ledger_deferrals.tsv` -> 0`

- **§11.4.32** — `scripts/verify-all-constitution-rules.sh` invoked after every constitution pull  
  ``ls scripts/verify-all-constitution-rules.sh` -> absent; repo-wide basename find -> 0; yet `git grep -l verify-all-constitution-rules` -> 12 tracked files incl. AGENTS.md and Constitution.md; deferral rows -> 0`

- **§11.4.46** — `scripts/testing/recent_work_validate.sh` (writes /data/local/tmp/.recent_work_validated)  
  ``ls scripts/testing/recent_work_validate.sh` -> absent; basename find repo-wide -> 0; deferral rows -> 0`

- **§11.4.56** — `scripts/testing/generate_status_summary.sh` two-audience generator  
  ``ls scripts/testing/generate_status_summary.sh` -> absent; `git ls-files | grep generate_status_summary` -> 0; deferral rows -> 0; one hand-made pair exists (docs/codegraph/Status_Summary.md|html|pdf)`

- **§11.4.234** — Dedicated commit/push script `scripts/commit-push-all.sh` as the single entrypoint  
  `basename find -> 0; `git ls-files | grep -iE 'commit'` -> hooks fixtures + one guide only; deferral rows -> 0`

## F2 — present but unwired (the file exists; nothing invokes it)

| Anchor       | What is mandated                                                                  | Exists  | Wired | Fresh | Status          |
|--------------|-----------------------------------------------------------------------------------|---------|-------|-------|-----------------|
| §11.4.227(B) | Anchor-block-integrity instrument (exactly-one block per anchor, lockstep hashes) | partial | no    | n/a   | present-unwired |
| §11.4.255    | Canonical translation pipeline `scripts/translation/translate-pipeline.sh`        | yes     | no    | n/a   | present-unwired |
| §11.4.256    | `scripts/translation/review-translations.sh` + verdict store                      | yes     | no    | n/a   | present-unwired |
| §11.4.271    | Waiver register: rostered authoriser + unelapsed expiry + tracked item            | partial | no    | n/a   | present-unwired |

### F2 evidence

- **§11.4.227(B)** — Anchor-block-integrity instrument (exactly-one block per anchor, lockstep hashes)  
  `only docs/research/quality/solutions/poc/sol06_anchor_integrity/anchor_integrity.sh (a PoC) + SOL-06 doc; no scripts/gates/cm_anchor_block_integrity*.sh; 1 deferral row`

- **§11.4.255** — Canonical translation pipeline `scripts/translation/translate-pipeline.sh`  
  `script tracked, but `git grep -l 'translate-pipeline' -- '*.sh' '*.py'` returns ONLY the script itself: no gate, hook, wrapper or suite member invokes it`

- **§11.4.256** — `scripts/translation/review-translations.sh` + verdict store  
  `script tracked; no executable caller (deferral OWED-GATE-054: 'blocked: requires a translation-review verdict store and a reviewer substrate')`

- **§11.4.271** — Waiver register: rostered authoriser + unelapsed expiry + tracked item  
  `only docs/operator_decisions/2026-11-18_waiver_v73.4.md (a one-off decision doc); no scripts/lib/critical_blocker_gate.sh (absent) and no waiver-register store`

## F3 — full ledger (all 35 rows)

| Anchor        | What is mandated                                                                                                                   | Exists  | Wired | Fresh | Status            |
|---------------|------------------------------------------------------------------------------------------------------------------------------------|---------|-------|-------|-------------------|
| §11.4.18      | Per-script guide `docs/scripts/<name>.md` for every shell script                                                                   | yes     | yes   | yes   | ok                |
| §11.4.22      | Docs-only commit wrapper `scripts/commit_docs.sh` (staged doc-set list, own flock)                                                 | no      | no    | n/a   | silent-gap        |
| §11.4.25      | Project coverage ledger (feature x platform x invariant x status)                                                                  | no      | no    | n/a   | registered-debt   |
| §11.4.32      | `scripts/verify-all-constitution-rules.sh` invoked after every constitution pull                                                   | no      | no    | n/a   | silent-gap        |
| §11.4.45      | `scripts/testing/sync_integration_status.sh` wrapper + per-domain Status.md                                                        | no      | no    | n/a   | registered-debt   |
| §11.4.46      | `scripts/testing/recent_work_validate.sh` (writes /data/local/tmp/.recent_work_validated)                                          | no      | no    | n/a   | silent-gap        |
| §11.4.47      | `scripts/firebase/review_round.sh` 5-trigger cadence                                                                               | no      | no    | n/a   | registered-debt   |
| §11.4.49      | `tests/lib/dual_approach_test_base.sh` shared assertion base                                                                       | no      | no    | n/a   | registered-debt   |
| §11.4.50      | Feature-coverage matrix audit `scripts/testing/feature_coverage_audit.sh`                                                          | no      | no    | n/a   | registered-debt   |
| §11.4.55      | `docs/issues/<ATM-NNN>/Reopens.md` (+html+pdf) when reopens_count>0                                                                | no      | no    | n/a   | registered-debt   |
| §11.4.56      | `scripts/testing/generate_status_summary.sh` two-audience generator                                                                | no      | no    | n/a   | silent-gap        |
| §11.4.57      | `scripts/testing/update_readme_doc_links.sh` + README doc-link section                                                             | yes     | yes   | yes   | ok                |
| §11.4.135     | Declared target-pool topology map exempting topology-absent guards                                                                 | no      | no    | n/a   | registered-debt   |
| §11.4.208     | Project-local operator-request-history ledger `docs/requests/history.md`                                                           | no      | no    | n/a   | registered-debt   |
| §11.4.227(A)  | Deferral registry `scripts/gates/gate_ledger_deferrals.tsv` + `gate_ledger.sh`                                                     | yes     | yes   | yes   | ok                |
| §11.4.227(B)  | Anchor-block-integrity instrument (exactly-one block per anchor, lockstep hashes)                                                  | partial | no    | n/a   | present-unwired   |
| §11.4.234     | Dedicated commit/push script `scripts/commit-push-all.sh` as the single entrypoint                                                 | no      | no    | n/a   | silent-gap        |
| §11.4.238     | Discovery-channel ledger with channel + should_have_been_caught_by                                                                 | yes     | yes   | stale | ok-stale          |
| §11.4.246     | `docs/security/SLSA_LEVEL.md` recording current + target SLSA level                                                                | no      | no    | n/a   | registered-debt   |
| §11.4.247     | `scripts/audit/layer_move_completeness.sh`                                                                                         | no      | no    | n/a   | registered-debt   |
| §11.4.254     | `docs/services/CAPABILITY_MATRIX.md`                                                                                               | partial | no    | n/a   | registered-debt   |
| §11.4.255     | Canonical translation pipeline `scripts/translation/translate-pipeline.sh`                                                         | yes     | no    | n/a   | present-unwired   |
| §11.4.256     | `scripts/translation/review-translations.sh` + verdict store                                                                       | yes     | no    | n/a   | present-unwired   |
| §11.4.258     | Architecture/data-flow/state-machine/sequence diagrams + embed check                                                               | yes     | yes   | yes   | ok                |
| §11.4.259     | README top badge row + `docs/BADGES.md` provenance, machine-derived                                                                | yes     | yes   | yes   | ok                |
| §11.4.260     | `docs/PRODUCTION_READINESS.md` per-component x invariant x evidence                                                                | no      | no    | n/a   | registered-debt   |
| §11.4.261     | Zero-findings sweep + monotone ledger                                                                                              | yes     | yes   | stale | ok-stale          |
| §11.4.266     | Claim-vs-reality ledger, one row per advertised capability                                                                         | yes     | yes   | yes   | ok                |
| §11.4.267     | Shared durable attempt record consulted before the next attempt                                                                    | no      | no    | n/a   | registered-debt   |
| §11.4.268     | Tamper-evident evidence chain + periodic anchor record store                                                                       | no      | no    | n/a   | registered-debt   |
| §11.4.270     | Dependency-existence-verdict register                                                                                              | yes     | yes   | yes   | ok                |
| §11.4.271     | Waiver register: rostered authoriser + unelapsed expiry + tracked item                                                             | partial | no    | n/a   | present-unwired   |
| §11.4.276     | Round-budget gates CM-REVIEW-ROUND-BUDGET / ROUND3 / GROUND-TRUTH                                                                  | no      | no    | n/a   | registered-debt   |
| §11.4.279-286 | Jev decision-layer scripts (`scripts/jev/bootstrap.sh`, `jev-gate.sh`, `jev_mcp.py`, `jev-stats.sh`, `scripts/providers/jev.json`) | partial | yes   | n/a   | present-elsewhere |
| §11.4.300     | `.workable-items-sync.yaml` consumer declaration (default OFF)                                                                     | partial | no    | n/a   | ok-default-off    |

## Evidence appendix

1. **§11.4.18** — Per-script guide `docs/scripts/<name>.md` for every shell script  
   `1228 guides tracked vs 1132 tracked *.sh; gate scripts/gates/cm_script_docs_ratchet.sh (paired mutation test is an `entry` row in config/full_suite_manifest.tsv)`

2. **§11.4.22** — Docs-only commit wrapper `scripts/commit_docs.sh` (staged doc-set list, own flock)  
   ``ls scripts/commit_docs.sh` -> No such file; `git ls-files | grep -iE 'commit_all|commit-push-all|commit_docs'` -> 0 rows; `grep -icE 'commit.?wrapper|commit_all|commit-push-all|commit_docs' scripts/gates/gate_ledger_deferrals.tsv` -> 0`

3. **§11.4.25** — Project coverage ledger (feature x platform x invariant x status)  
   ``git ls-files | grep -iE 'feature_coverage|coverage_matrix|coverage_ledger'` -> 0; deferral rows naming the owed gates exist (e.g. OWED-GATE-132 'blocked: no coverage-ledger harness exists in-repo')`

4. **§11.4.32** — `scripts/verify-all-constitution-rules.sh` invoked after every constitution pull  
   ``ls scripts/verify-all-constitution-rules.sh` -> absent; repo-wide basename find -> 0; yet `git grep -l verify-all-constitution-rules` -> 12 tracked files incl. AGENTS.md and Constitution.md; deferral rows -> 0`

5. **§11.4.45** — `scripts/testing/sync_integration_status.sh` wrapper + per-domain Status.md  
   ``git ls-files | grep 'sync_integration_status'` -> 0; deferral tsv has 1 row for the sync gate; only 1 Status/Status_Summary pair exists in-repo (docs/codegraph/)`

6. **§11.4.46** — `scripts/testing/recent_work_validate.sh` (writes /data/local/tmp/.recent_work_validated)  
   ``ls scripts/testing/recent_work_validate.sh` -> absent; basename find repo-wide -> 0; deferral rows -> 0`

7. **§11.4.47** — `scripts/firebase/review_round.sh` 5-trigger cadence  
   ``ls scripts/firebase/review_round.sh` -> absent (no scripts/firebase/ dir); deferral rows naming firebase -> 2`

8. **§11.4.49** — `tests/lib/dual_approach_test_base.sh` shared assertion base  
   ``git ls-files | grep -iE 'dual.?approach'` -> gate scripts only, no tests/lib base; 1 deferral row`

9. **§11.4.50** — Feature-coverage matrix audit `scripts/testing/feature_coverage_audit.sh`  
   `basename find -> 0; deferral rows for the coverage gates exist`

10. **§11.4.55** — `docs/issues/<ATM-NNN>/Reopens.md` (+html+pdf) when reopens_count>0  
   ``git ls-files | grep -i reopens` -> 0 tracked files; docs/issues/ dir absent; 4 deferral rows name the reopens gates`

11. **§11.4.56** — `scripts/testing/generate_status_summary.sh` two-audience generator  
   ``ls scripts/testing/generate_status_summary.sh` -> absent; `git ls-files | grep generate_status_summary` -> 0; deferral rows -> 0; one hand-made pair exists (docs/codegraph/Status_Summary.md|html|pdf)`

12. **§11.4.57** — `scripts/testing/update_readme_doc_links.sh` + README doc-link section  
   `script tracked; tests/testing/test_update_readme_doc_links.sh tracked; docs/scripts/update_readme_doc_links.md guide present`

13. **§11.4.135** — Declared target-pool topology map exempting topology-absent guards  
   ``ls config/target_pool_topology.tsv` -> absent; `git ls-files | grep -i topology` -> only a gate + qa evidence; 3 deferral rows`

14. **§11.4.208** — Project-local operator-request-history ledger `docs/requests/history.md`  
   ``git ls-files docs/requests` -> only constitution_requests.md + discovery_channel.jsonl; 1 deferral row; note docs/requests/constitution_requests.md line 6 states the consumer's ledger is `docs/requests/history.md` THERE, i.e. not here`

15. **§11.4.227(A)** — Deferral registry `scripts/gates/gate_ledger_deferrals.tsv` + `gate_ledger.sh`  
   `580 deferral rows; gate_ledger.sh invoked by scripts/gates/cm_gate_ledger_ratchet.sh and cm_rule_binds_to_seam.sh; cm_gate_ledger_ratchet_mutation_test.sh is an `entry` row`

16. **§11.4.227(B)** — Anchor-block-integrity instrument (exactly-one block per anchor, lockstep hashes)  
   `only docs/research/quality/solutions/poc/sol06_anchor_integrity/anchor_integrity.sh (a PoC) + SOL-06 doc; no scripts/gates/cm_anchor_block_integrity*.sh; 1 deferral row`

17. **§11.4.234** — Dedicated commit/push script `scripts/commit-push-all.sh` as the single entrypoint  
   `basename find -> 0; `git ls-files | grep -iE 'commit'` -> hooks fixtures + one guide only; deferral rows -> 0`

18. **§11.4.238** — Discovery-channel ledger with channel + should_have_been_caught_by  
   `docs/requests/discovery_channel.jsonl (8 rows, schema complete incl. authored_by verifier seam); read by scripts/gates/cm_escape_ratchet.sh; all 8 rows dated 2026-12-03, none since`

19. **§11.4.246** — `docs/security/SLSA_LEVEL.md` recording current + target SLSA level  
   ``git ls-files | grep -i slsa` -> 0 repo-wide; docs/security/ absent; 1 deferral row`

20. **§11.4.247** — `scripts/audit/layer_move_completeness.sh`  
   ``ls scripts/audit/layer_move_completeness.sh` -> absent (scripts/audit/ holds only zero_findings_sweep.sh); 1 deferral row`

21. **§11.4.254** — `docs/services/CAPABILITY_MATRIX.md`  
   `docs/services/ absent; mechanism exists as scripts/net/capability_matrix.sh + tests/net/test_capability_matrix.sh; doc present is only the script GUIDE docs/scripts/capability_matrix.md; 1 deferral row`

22. **§11.4.255** — Canonical translation pipeline `scripts/translation/translate-pipeline.sh`  
   `script tracked, but `git grep -l 'translate-pipeline' -- '*.sh' '*.py'` returns ONLY the script itself: no gate, hook, wrapper or suite member invokes it`

23. **§11.4.256** — `scripts/translation/review-translations.sh` + verdict store  
   `script tracked; no executable caller (deferral OWED-GATE-054: 'blocked: requires a translation-review verdict store and a reviewer substrate')`

24. **§11.4.258** — Architecture/data-flow/state-machine/sequence diagrams + embed check  
   `docs/diagrams/ 12+ docs incl. architecture.md, data_flow.md, lifecycles.md, agent_selection_sequence.md + MANIFEST.tsv; gate cm_diagram_embedded_not_orphan.sh reads MANIFEST.tsv`

25. **§11.4.259** — README top badge row + `docs/BADGES.md` provenance, machine-derived  
   `docs/BADGES.md (Rev 1, 2026-12-04) names scripts/badges/compute_badges.sh with --check/--selftest; cm_badge_* gates + mutation tests registered`

26. **§11.4.260** — `docs/PRODUCTION_READINESS.md` per-component x invariant x evidence  
   ``git ls-files | grep -iE 'production_read|prodread'` -> 0 repo-wide; 2 deferral rows`

27. **§11.4.261** — Zero-findings sweep + monotone ledger  
   `scripts/audit/zero_findings_sweep.sh + docs/findings/zero_findings_ledger.jsonl + zero_findings_ratchet.tsv; read by cm_every_finding_closed_or_tracked, cm_zero_findings_monotone_ratchet, tests/audit/test_zero_findings_sweep.sh; ledger last written 2026-12-03`

28. **§11.4.266** — Claim-vs-reality ledger, one row per advertised capability  
   `docs/qa/claim_reality_ledger.md (Rev 1, 2026-12-04, measured at commit 7b259dd38c04); read by cm_unchallenged_capability_blocks_release + cm_ledger_row_typed_from_closed_vocabulary`

29. **§11.4.267** — Shared durable attempt record consulted before the next attempt  
   ``git ls-files | grep -iE 'attempt_record|attempt-record|convergence'` -> 0; 2 deferral rows`

30. **§11.4.268** — Tamper-evident evidence chain + periodic anchor record store  
   ``git ls-files | grep -iE 'evidence_chain|chain.jsonl|anchor.json'` -> 0; the two gates (cm_chain_integrity_detects_alteration, cm_anchor_record_complete) exist and are wired, but no in-repo store instance exists`

31. **§11.4.270** — Dependency-existence-verdict register  
   `scripts/gates/cm_dependency_register_verdicts.sh + lib/dependency_register.sh + docs/scripts/dependency_register.md; mutation test is an entry row`

32. **§11.4.271** — Waiver register: rostered authoriser + unelapsed expiry + tracked item  
   `only docs/operator_decisions/2026-11-18_waiver_v73.4.md (a one-off decision doc); no scripts/lib/critical_blocker_gate.sh (absent) and no waiver-register store`

33. **§11.4.276** — Round-budget gates CM-REVIEW-ROUND-BUDGET / ROUND3 / GROUND-TRUTH  
   ``ls scripts/gates | grep -i 'round_budget\|round3'` -> NONE; OWED-GATE-111..113 rows present in the deferral registry`

34. **§11.4.279-286** — Jev decision-layer scripts (`scripts/jev/bootstrap.sh`, `jev-gate.sh`, `jev_mcp.py`, `jev-stats.sh`, `scripts/providers/jev.json`)  
   `mandated script paths absent (`git ls-files | grep 'jev'` -> no scripts/jev/*.sh, no scripts/providers/jev.json), but the seam is delivered elsewhere: .pi/extensions/pi-jev-gate.ts, .pi/skills/jev-decision-layer, 11 jev rows in actions/registry.yaml, docs/jev/bootstrap-reference.md`

35. **§11.4.300** — `.workable-items-sync.yaml` consumer declaration (default OFF)  
   `templates/workable-items-sync.yaml.template exists; no .workable-items-sync.yaml at root, which is COMPLIANT because the mandate's default is OFF. Recorded so the absence is not misread as a gap`

## Method and control needles

Every "does not exist" conclusion was control-needled (`§11.4.201(7)`, `§11.4.273`) — a blind instrument and a genuinely absent file both return nothing, so an un-needled zero is not evidence.

| Instrument                               | Positive needle                                 | Negative needle (fabricated)               | Result                                                     |
|------------------------------------------|-------------------------------------------------|--------------------------------------------|------------------------------------------------------------|
| `os.path.exists` on a repo path          | `docs/qa/README.md` found                       | `docs/zz_fab_9x/NOPE_QQQ_ZZZ.md` not found | sees present vs absent                                     |
| `find . -name <basename>`                | `Constitution.md` 1 hit                         | `NOPE_QQQ_ZZZ_FABRICATED.md` 0 hits        | whole-repo basename search not silently empty              |
| `git ls-files \| grep -iE`                | `capabilit` 9, `zero_findings` 12, `diagram` 12 | `zzz9_fab_needle` 0 hits                   | absent means absent under every near-name                  |
| `git grep -l --fixed-strings` (exe-only) | `cm_gate_ledger_ratchet.sh` real callers        | `cm_zzz_fabricated_needle_9x.sh` 0         | a gate with no caller is distinguishable from a blind grep |

Two needle-driven corrections were made to this audit's own first draft, recorded because they are the failure this method exists to catch:

1. A first pass wired gates by counting **any** file mentioning the gate name and reported 0 unwired gates. That counted `docs/scripts/<gate>.md` prose as an invocation site — precisely the prose-carrier error `§11.4.227(A)` forbids. Re-run with executable-only files (`*.sh`, `*.py`, `*.bats`) plus the manifest `entry` column.
2. A first pass reported `docs/architecture/` and `docs/qa/zero_findings_ledger.json` absent. The fuzzy needle found `docs/diagrams/` (12 files + `MANIFEST.tsv`) and `docs/findings/zero_findings_ledger.jsonl`, both present **and wired**. Those rows are recorded `ok`, not as gaps: the mandate's path differs from the path on disk, which is a naming observation, not an absence.

## What would close each gap

| Anchor                    | Closing action                                                                                                                    |
|---------------------------|-----------------------------------------------------------------------------------------------------------------------------------|
| §11.4.32                  | Land `scripts/verify-all-constitution-rules.sh`, or a deferral row plus an edit to the 12 files citing it as the pull-time engine |
| §2 / §11.4.22 / §11.4.234 | Land the commit wrapper family (`commit_docs.sh`, `commit-push-all.sh`) or register the debt                                      |
| §11.4.46                  | Land `scripts/testing/recent_work_validate.sh` + the artifact-file gate it writes                                                 |
| §11.4.56                  | Land `scripts/testing/generate_status_summary.sh` and generate the missing Status_Summary pairs                                   |
| §11.4.255 / §11.4.256     | Wire the translation pipeline to at least one invocation site (gate, hook or suite member)                                        |
| §11.4.227(B)              | Promote the SOL-06 PoC to `scripts/gates/cm_anchor_block_integrity.sh` + paired mutation test as a manifest `entry`               |
| §11.4.271                 | Land the waiver register store + `scripts/lib/critical_blocker_gate.sh`                                                           |
| registered-debt rows      | No action beyond §11.4.227(A): the debt is named and the registry is working as designed                                          |

## Honest boundary (§11.4.6)

This audit proves, per row, what exists at a named path, whether an executable invocation site for it exists, and whether a deferral row names it. It does **not** prove a wired artefact is correct, that a wired gate can fail (`§11.4.115(F)`), or that an artefact is fresh in the sense of matching current reality — only the two rows marked `stale` carry a recency measurement. A wired artefact can still be a bluff gate; that question belongs to `§11.4.201` and `§11.4.226`, not here. The row count (35) is the curated set of mandates that name something concrete and were actually verified; the raw backticked-path census over `Constitution.md` yields 822 anchor-token pairs across 209 anchors, most of which are prose references to consumer-side paths that a consumer, not this repository, supplies.
