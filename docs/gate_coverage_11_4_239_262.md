# Gate coverage — §11.4.239 to §11.4.262 (54 mechanism gates)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-03 |
| Last modified | 2026-12-06T20:06:58Z |
| Status | active |

## Table of contents

- [Mechanism gates](#mechanism-gates)
- [Propagation gates in the same range](#propagation-gates-in-the-same-range)
- [Notes](#notes)

Derived mechanically, not from memory (§11.4.6). Sources, all read at generation time:

* the anchor bodies in `Constitution.md` — the gate tokens are extracted from each `### §11.4.NNN` block, so the list is the corpus, not a recall;
* `scripts/gates/` — a token is **IMPLEMENTED** only when the conventional file (`cm_<gate_name_snake_case>.sh`) exists, is **tracked** (`git ls-files`), and its own text contains the token;
* `scripts/gates/gate_ledger_deferrals.tsv` — field 1 is the gate name, field 2 the registered `OWED-GATE-NNN` / `OWED-NAMING-NNN` deferral id.

The range is the 24 anchors §11.4.239–§11.4.262 inclusive (255 and 256 included; §11.4.256 range note). Each anchor also names one `CM-COVENANT-114-NNN-PROPAGATION` gate; those are listed separately below because they are the §11.4.227(A) propagation family, not mechanism gates of the anchor's own mandate.

**Totals:** 54 mechanism gates — 44 IMPLEMENTED, 34 DEFERRED, 0 UNRESOLVED. Plus 1 propagation gates.

**2026-12-07:** the four §11.4.258 diagram-class gates (`CM-ARCHITECTURE-DIAGRAM-PRESENT-ACCURATE`,
`CM-DATAFLOW-DIAGRAM-PER-SERVICE`, `CM-SEQUENCE-DIAGRAM-PER-CRITICAL-WORKFLOW`,
`CM-STATEMACHINE-DIAGRAM-PER-STATEFUL-ENTITY`) moved DEFERRED → IMPLEMENTED. Each has a gate script, a §1.1
paired mutation test actually run (`pass=6/5/5/5`, `fail=0`), a `docs/scripts/` guide, and its deferral row
removed from `scripts/gates/gate_ledger_deferrals.tsv` (616 → 612 lines). Honest boundary (§11.4.6): they
prove each DECLARED class element is drawn in a real, grounded diagram of the right class; they do not prove
diagram-vs-runtime accuracy (that needs a topology/renderer oracle this repository does not have), which is
why the declarations are consumer DATA and an absent/empty inventory is BLIND rather than PASS.

## Mechanism gates

| # | Anchor | Gate | Status | Seam / deferral id |
| --- | --- | --- | --- | --- |
| 1 | §11.4.239 | `CM-CRITICAL-INVARIANT-FAILURE-PATH-DOD` | DEFERRED | `OWED-GATE-015` |
| 2 | §11.4.240 | `CM-INDEPENDENCE-TIER-HONESTLY-RECORDED` | DEFERRED | `OWED-GATE-094` |
| 3 | §11.4.240 | `CM-LEAST-PRIVILEGE-CAPABILITY-NOT-INSTRUCTION` | DEFERRED | `OWED-GATE-034` |
| 4 | §11.4.240 | `CM-PRODUCER-NOT-VERIFIER-SCOPE-SPLIT` | DEFERRED | `OWED-GATE-041` |
| 5 | §11.4.241 | `CM-ILLEGAL-STATE-LADDER-PREFERENCE` | DEFERRED | `OWED-GATE-032` |
| 6 | §11.4.242 | `CM-BISECTION-BEFORE-BLAME` | DEFERRED | `OWED-GATE-005` |
| 7 | §11.4.242 | `CM-DELTA-DEBUG-MINIMAL-CASE` | DEFERRED | `OWED-GATE-068` |
| 8 | §11.4.243 | `CM-CHARACTERIZATION-BEFORE-LEGACY-MODIFICATION` | DEFERRED | `OWED-GATE-011` |
| 9 | §11.4.244 | `CM-CAN-I-DEPLOY-GATE-WIRED` | DEFERRED | `OWED-GATE-009` |
| 10 | §11.4.244 | `CM-CONTRACT-TESTS-BOTH-SIDES` | DEFERRED | `OWED-GATE-014` |
| 11 | §11.4.245 | `CM-ORACLE-STRATEGY-NAMED-AND-INDEPENDENT` | IMPLEMENTED | `scripts/gates/cm_oracle_strategy_named_and_independent.sh` |
| 12 | §11.4.246 | `CM-BUILD-HERMETICITY` | DEFERRED | `OWED-GATE-007` |
| 13 | §11.4.246 | `CM-BUILD-REPRODUCIBILITY` | DEFERRED | `OWED-GATE-008` |
| 14 | §11.4.246 | `CM-SLSA-L2-PROVENANCE-VERIFIED` | DEFERRED | `OWED-GATE-050` |
| 15 | §11.4.246 | `CM-SUPPLY-CHAIN-DEPS-PROVENANCE-ATTESTED` | DEFERRED | `OWED-GATE-052` |
| 16 | §11.4.247 | `CM-LAYER-MOVE-COMPLETENESS-CHECK` | DEFERRED | `OWED-GATE-033` |
| 17 | §11.4.248 | `CM-FLAKY-TEST-QUARANTINE-WIRED` | DEFERRED | `OWED-GATE-025` |
| 18 | §11.4.248 | `CM-PROTECTED-REGRESSION-SPEC-GATE` | DEFERRED | `OWED-GATE-044` |
| 19 | §11.4.249 | `CM-FLIGHT-RECORDER-CAPTURED` | DEFERRED | `OWED-GATE-026` |
| 20 | §11.4.249 | `CM-ROLE-SEPARATION-DECLARED` | DEFERRED | `OWED-GATE-048` |
| 21 | §11.4.250 | `CM-HEURISTIC-TOWER-TRIGGERS-PRIMITIVE-DEBUG` | DEFERRED | `OWED-GATE-028` |
| 22 | §11.4.251 | `CM-NO-BYTE-IDENTICAL-FORK` | DEFERRED | `OWED-GATE-037` |
| 23 | §11.4.252 | `CM-DANGEROUS-COMBINATION-FAIL-CLOSED` | IMPLEMENTED | `scripts/gates/cm_dangerous_combination_fail_closed.sh` |
| 24 | §11.4.253 | `CM-IDEMPOTENCY-CHAOS-VERIFIED` | DEFERRED | `OWED-GATE-030` |
| 25 | §11.4.253 | `CM-IDEMPOTENCY-DB-LEVEL-UNIQUE-GUARD` | DEFERRED | `OWED-GATE-031` |
| 26 | §11.4.254 | `CM-BOOT-TIME-INVARIANT-ASSERTED` | DEFERRED | `OWED-GATE-006` |
| 27 | §11.4.254 | `CM-CAPABILITY-MATRIX-PRESENT-AND-IN-SYNC` | DEFERRED | `OWED-GATE-010` |
| 28 | §11.4.255 | `CM-MANDATORY-HELIXTRANSLATE-PIPELINE` | DEFERRED | `OWED-GATE-189` |
| 29 | §11.4.256 | `CM-MANDATORY-TRANSLATION-REVIEW` | DEFERRED | `OWED-GATE-190` |
| 30 | §11.4.257 | `CM-FAQ-FROM-REAL-QUESTIONS` | IMPLEMENTED | `scripts/gates/cm_faq_from_real_questions.sh` |
| 31 | §11.4.257 | `CM-GUIDE-PER-USER-WORKFLOW` | IMPLEMENTED | `scripts/gates/cm_guide_per_user_workflow.sh` |
| 32 | §11.4.257 | `CM-USER-MANUAL-PER-COMPONENT` | IMPLEMENTED | `scripts/gates/cm_user_manual_per_component.sh` |
| 33 | §11.4.258 | `CM-ARCHITECTURE-DIAGRAM-PRESENT-ACCURATE` | IMPLEMENTED | `scripts/gates/cm_architecture_diagram_present_accurate.sh` |
| 34 | §11.4.258 | `CM-DATAFLOW-DIAGRAM-PER-SERVICE` | IMPLEMENTED | `scripts/gates/cm_dataflow_diagram_per_service.sh` |
| 35 | §11.4.258 | `CM-DIAGRAM-EMBEDDED-NOT-ORPHAN` | IMPLEMENTED | `scripts/gates/cm_diagram_embedded_not_orphan.sh` |
| 36 | §11.4.258 | `CM-SEQUENCE-DIAGRAM-PER-CRITICAL-WORKFLOW` | IMPLEMENTED | `scripts/gates/cm_sequence_diagram_per_critical_workflow.sh` |
| 37 | §11.4.258 | `CM-STATEMACHINE-DIAGRAM-PER-STATEFUL-ENTITY` | IMPLEMENTED | `scripts/gates/cm_statemachine_diagram_per_stateful_entity.sh` |
| 38 | §11.4.259 | `CM-BADGE-CLOSED-COLOR-VOCABULARY` | IMPLEMENTED | `scripts/gates/cm_badge_closed_color_vocabulary.sh` |
| 39 | §11.4.259 | `CM-BADGE-MACHINE-DERIVED-SOURCE` | IMPLEMENTED | `scripts/gates/cm_badge_machine_derived_source.sh` |
| 40 | §11.4.259 | `CM-BADGE-SELF-VALIDATED` | IMPLEMENTED | `scripts/gates/cm_badge_self_validated.sh` |
| 41 | §11.4.259 | `CM-PRODUCTION-READINESS-GAUGE` | DEFERRED | `OWED-GATE-042` |
| 42 | §11.4.259 | `CM-README-BADGE-ROW-AT-TOP` | IMPLEMENTED | `scripts/gates/cm_readme_badge_row_at_top.sh` |
| 43 | §11.4.260 | `CM-CORRELATION-ID-THREADED-ACROSS-BOUNDARIES` | DEFERRED | `OWED-GATE-066` |
| 44 | §11.4.260 | `CM-CRASH-FREE-RELEASE-GATE` | DEFERRED | `OWED-GATE-067` |
| 45 | §11.4.260 | `CM-CUTTING-EDGE-POSTURE-ALWAYS-ON` | DEFERRED | `OWED-GATE-016` |
| 46 | §11.4.260 | `CM-PRODUCTION-READINESS-TRACKER-PRESENT` | DEFERRED | `OWED-GATE-043` |
| 47 | §11.4.260 | `CM-ZERO-NASTY-SURPRISES-AUDIT` | DEFERRED | `OWED-GATE-058` |
| 48 | §11.4.261 | `CM-EVERY-FINDING-CLOSED-OR-TRACKED` | IMPLEMENTED | `scripts/gates/cm_every_finding_closed_or_tracked.sh` |
| 49 | §11.4.261 | `CM-ZERO-FINDINGS-AUDIT-SWEEP` | IMPLEMENTED | `scripts/gates/cm_zero_findings_audit_sweep.sh` |
| 50 | §11.4.261 | `CM-ZERO-FINDINGS-MONOTONE-RATCHET` | IMPLEMENTED | `scripts/gates/cm_zero_findings_monotone_ratchet.sh` |
| 51 | §11.4.262 | `CM-EVIDENCE-ANALYZER-SELF-VALIDATED` | IMPLEMENTED | `scripts/gates/cm_evidence_analyzer_self_validated.sh` |
| 52 | §11.4.262 | `CM-EVIDENCE-LAYER-MATCH-108` | DEFERRED | `OWED-GATE-023` |
| 53 | §11.4.262 | `CM-MACHINE-EVIDENCE-AT-EVERY-GATE` | IMPLEMENTED | `scripts/gates/cm_machine_evidence_at_every_gate.sh` |
| 54 | §11.4.262 | `CM-NO-NARRATIVE-ONLY-PASS` | IMPLEMENTED | `scripts/gates/cm_no_narrative_only_pass.sh` |

## Propagation gates in the same range

| # | Anchor | Gate | Status | Seam |
| --- | --- | --- | --- | --- |
| 1 | §11.4.239 | `CM-COVENANT-114-239-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_239_propagation.sh` |
| 2 | §11.4.240 | `CM-COVENANT-114-240-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_240_propagation.sh` |
| 3 | §11.4.241 | `CM-COVENANT-114-241-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_241_propagation.sh` |
| 4 | §11.4.242 | `CM-COVENANT-114-242-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_242_propagation.sh` |
| 5 | §11.4.243 | `CM-COVENANT-114-243-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_243_propagation.sh` |
| 6 | §11.4.244 | `CM-COVENANT-114-244-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_244_propagation.sh` |
| 7 | §11.4.245 | `CM-COVENANT-114-245-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_245_propagation.sh` |
| 8 | §11.4.246 | `CM-COVENANT-114-246-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_246_propagation.sh` |
| 9 | §11.4.247 | `CM-COVENANT-114-247-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_247_propagation.sh` |
| 10 | §11.4.248 | `CM-COVENANT-114-248-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_248_propagation.sh` |
| 11 | §11.4.249 | `CM-COVENANT-114-249-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_249_propagation.sh` |
| 12 | §11.4.250 | `CM-COVENANT-114-250-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_250_propagation.sh` |
| 13 | §11.4.251 | `CM-COVENANT-114-251-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_251_propagation.sh` |
| 14 | §11.4.252 | `CM-COVENANT-114-252-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_252_propagation.sh` |
| 15 | §11.4.253 | `CM-COVENANT-114-253-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_253_propagation.sh` |
| 16 | §11.4.254 | `CM-COVENANT-114-254-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_254_propagation.sh` |
| 17 | §11.4.255 | `CM-COVENANT-114-255-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_255_propagation.sh` |
| 18 | §11.4.256 | `CM-COVENANT-114-256-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_256_propagation.sh` |
| 19 | §11.4.257 | `CM-COVENANT-114-257-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_257_propagation.sh` |
| 20 | §11.4.258 | `CM-COVENANT-114-258-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_258_propagation.sh` |
| 21 | §11.4.259 | `CM-COVENANT-114-259-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_259_propagation.sh` |
| 22 | §11.4.260 | `CM-COVENANT-114-260-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_260_propagation.sh` |
| 23 | §11.4.261 | `CM-COVENANT-114-261-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_261_propagation.sh` |
| 24 | §11.4.262 | `CM-COVENANT-114-262-PROPAGATION` | IMPLEMENTED | `scripts/gates/cm_covenant_114_262_propagation.sh` |

## Notes

* `CM-MANDATORY-HELIXTRANSLATE-PIPELINE` (§11.4.255) and `CM-MANDATORY-TRANSLATION-REVIEW` (§11.4.256) were the two UNRESOLVED rows before CON-627; they are now registered as `OWED-GATE-189` and `OWED-GATE-190` in `scripts/gates/gate_ledger_deferrals.tsv` and are therefore DEFERRED, not implemented.
* Every IMPLEMENTED row was verified by reading the named file and finding the gate token inside it; a matching filename alone is not accepted (§11.4.201(7)(a) — structure, not a filename guess).
* A DEFERRED row is honest debt under §11.4.227(A): it names the tracked deferral, never a fabricated seam.
