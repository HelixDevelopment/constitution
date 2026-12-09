# Research notes — index

**Revision:** 3
**Last modified:** 2026-12-09T14:28:16Z

Index of every Markdown document under `docs/research/`. This file exists so that no document below is
an orphan: `README.md` links a directory, and a directory link resolves to its `README.md`
(§11.4.212 — no document may be unreachable from the README). Titles are each document's own
H1, read from the file itself; nothing here is invented.

Research and design notes: findings, source corpora, benchmarks and investigation write-ups.

**59 documents.** (counting rule: every `.md` under `docs/research/`, including the three per-directory
index files; measured `find docs/research -name '*.md' | wc -l` on 2026-12-07 — the 50 previously stated
here was stale at that measurement.)

- [Git hosting providers — release and artifact API support matrix](git_providers_support_matrix.md)

## Top-level notes

Investigation write-ups that live directly under `docs/research/` rather than in a subdirectory.

- [P2 — why the ast-grep rule cannot scope function-body try/except](P2_astgrep_rule_scope.md)
- [pi-lens — verified false positives (do not "fix" these in code)](lens_known_false_positives.md)
- [Pi TUI slowdown / glitching — measured root cause and remedy](pi_tui_slowdown_root_cause.md)
- [Why we made so many mistakes — root-cause analysis (§11.4.102)](root_cause_mistake_pattern.md)
- [TUI glitching / sticking — systematic root-cause investigation (§11.4.102)](tui_glitch_root_cause.md)

## `improvements/constitution-production-readiness/`

- [Helix Constitution Production-Readiness Design and Success Contract](improvements/constitution-production-readiness/00-programme/design-and-success-contract.md)
- [Reviewer Claim Adjudication](improvements/constitution-production-readiness/01-current-state/reviewer-claim-adjudication.md)

## `action_prefix_system/`

- [Action-Prefix System — Universal Architecture Design](action_prefix_system/DESIGN.md)
- [Grammar Addendum — slash form + namespace prefix + arrow form (operator mandate, 2026-06-09; arrow form 2026-07-02)](action_prefix_system/GRAMMAR_ADDENDUM.md)
- [Action-Prefix System — Implementation Report (§11.4.140)](action_prefix_system/IMPLEMENTATION_REPORT.md)
- [Action-Prefix System — Deep Web Research](action_prefix_system/RESEARCH.md)
- [§11.4.140 — Draft anchor text + consumer mirror](action_prefix_system/RULE_DRAFT.md)
- [Action-Prefix System — Test Plan (all supported test types)](action_prefix_system/TEST_PLAN.md)

## `extensions/speckit_superpowers/`

- [Main research request and all gathered research materials](extensions/speckit_superpowers/request_with_materials.md)

## `extensions/speckit_superpowers/implementation/`

- [Appendix: Manifests, Schemas, Templates & Full Source Code](extensions/speckit_superpowers/implementation/APPENDIX.md)
- [Constitution Submodule Integration & Amendment Specification](extensions/speckit_superpowers/implementation/CONSTITUTION_INTEGRATION.md)
- [SpecKit Extension, Superpowers Skill & MCP Server Development Specification](extensions/speckit_superpowers/implementation/EXTENSION_DEVELOPMENT.md)
- [Phased Implementation Plan & Roadmap](extensions/speckit_superpowers/implementation/IMPLEMENTATION_PLAN.md)
- [Nano-Task Decomposition & Execution Engine](extensions/speckit_superpowers/implementation/NANO_TASK_ENGINE.md)
- [**`extensions/speckit_superpowers/implementation/`** — Helix Constitution–Powered SpecKit–Superpowers Bridge: Implementation Documentation](extensions/speckit_superpowers/implementation/README.md)
- [Security Architecture & Threat Model](extensions/speckit_superpowers/implementation/SECURITY.md)
- [Test-Driven Development Integration & Anti-Bluff Verification](extensions/speckit_superpowers/implementation/TDD_INTEGRATION.md)

## `quality/`

- [Cross-project quality forensics — second corpus (claude_toolkit)](quality/CROSS_PROJECT_CLAUDE_TOOLKIT.md)
- [Cross-Project Forensics — Corpus 3: `helix_code` (+ 224 recursive submodules)](quality/CROSS_PROJECT_HELIX_CODE.md)
- [External Research — Why Quality Systems Fail Despite Green Signals](quality/EXTERNAL_RESEARCH.md)
- [Game-Changers Analysis — Operator Material #2 ("5 game changers"), verified + adapted to bash/Go](quality/GAMECHANGERS_ANALYSIS.md)
- [Operator Complaint Mining — Corpus 4 (Claude Code session transcripts)](quality/OPERATOR_COMPLAINT_MINING.md)
- [Root-Cause Analysis — Why Reopens Stayed High and Releases Broke on First Touch](quality/ROOT_CAUSE_ANALYSIS.md)
- [Sources Ledger — External Quality Research](quality/SOURCES.md)
- [Tooling-Stack Verification — Operator-Supplied Third-Party AI Transcript](quality/TOOLING_STACK_VERIFICATION.md)

## `quality/inputs/`

- [Operator-supplied material #2 — "5 game changers" (2026-07-22)](quality/inputs/OPERATOR_SUPPLIED_GAMECHANGERS_20260722.md)

## `quality/remediation/`

- [PHASE 5B — DB-only remediation APPLIED (BG-QUALITY-ROOTCAUSE, doable-now slice)](quality/remediation/PHASE5B_DB_REMEDIATION_APPLIED.md)
- [PROJECT GAP AUDIT — ATMOSphere, measured 2026-07-23 (Phase 5a of BG-QUALITY-ROOTCAUSE)](quality/remediation/PROJECT_GAP_AUDIT.md)

## `quality/solutions/`

- [PHASE 4 — anti_bluff Submodule: Incorporation Record](quality/solutions/PHASE4_ANTIBLUFF_APPLIED.md)
- [PHASE 4 — anti_bluff Submodule: Independent Review (§11.4.142 / §11.4.194 / §11.4.209)](quality/solutions/PHASE4_REVIEW.md)
- [PHASE4_REVIEW_R2 — Independent §11.4.134 re-review of the `anti_bluff` remediation](quality/solutions/PHASE4_REVIEW_R2.md)
- [**`quality/solutions/`** — Solutions — Mechanical Seams, Instruments, and Closable Gaps](quality/solutions/README.md)
- [SOL-01 — Status Custody at the Database Layer](quality/solutions/SOL-01_status_custody.md)
- [SOL-02 — Coverage-Aware Verdict Semantics at the Release Seam](quality/solutions/SOL-02_verdict_coverage.md)
- [SOL-03 — The Needled Measurement Primitive](quality/solutions/SOL-03_needled_measurement.md)
- [SOL-04 — Evidence-Class-at-Closure Enforcement (the Discriminator as a Seam)](quality/solutions/SOL-04_evidence_class.md)
- [SOL-05 — Gate Ledger + Implementation Ratchet](quality/solutions/SOL-05_gate_ledger.md)
- [SOL-06 — Anchor-Block Integrity Gate (the Propagation-Gate Shape Fix)](quality/solutions/SOL-06_anchor_integrity.md)
- [SOL-07 — Recurrence Intake: Dedup Verdict + Writer-Repair Classification](quality/solutions/SOL-07_intake_dedup_writer.md)
- [SOL-08 — Tracker Scope-Coverage Gate](quality/solutions/SOL-08_scope_coverage.md)
- [SOL-09 — Detection-Pressure Scheduler](quality/solutions/SOL-09_detection_pressure.md)
- [SOL-10 — Misunderstanding-Layer Mechanics](quality/solutions/SOL-10_mu_layer.md)

## `reactive_submodule_sync/`

- [Reactive Recursive Submodule Auto-Sync — Risk Research + Design + Phased Plan](reactive_submodule_sync/DESIGN.md)

## `reporting_actions/`

- [Reporting directives (ISSUE / BUG / TASK) — deep research + design record](reporting_actions/RESEARCH.md)

## `speckit_lifecycle/`

- [DRAFT — Speckit → Superpowers Development-Lifecycle Anchor](speckit_lifecycle/SPECKIT_SUPERPOWERS_LIFECYCLE_ANCHOR_DRAFT.md)

## `token_efficiency/`

- [§11.4.141 Token-Efficiency Baseline — Always-Loaded Governance Cost](token_efficiency/BASELINE.md)
- [Token-Efficiency Design — the composed §11.4.141 solution](token_efficiency/DESIGN.md)
- [Token-Efficiency Measurement — rock-solid anti-bluff proof methodology](token_efficiency/MEASUREMENT.md)
- [Token-Efficiency Research — §11.4.141 (UNCONFIRMED slot, verified free)](token_efficiency/RESEARCH.md)
- [§11.4.141 Anchor Draft — Token-efficiency mandate](token_efficiency/RULE_DRAFT.md)
- [Token-Efficiency Test Plan — all supported test types](token_efficiency/TEST_PLAN.md)

- [Token-efficiency stack plan](token_efficiency/PLAN.md)
