# v77 Phase 1 — per-anchor enforcement inventory (which anchors lack implementation)

**Revision:** 1
**Last modified:** 2026-12-07T12:40:58Z

Companion machine-readable file: `docs/mission/v77/ANCHOR_GAPS.tsv` (one row per anchor).

## 0. Method, instruments and control needles

This inventory is read-only discovery. Nothing was fixed here.

1. **Anchor list** — `scripts/anchors/anchor_lib.py::extract_anchors` (the single anchor parser,
   §11.4.227) over the canonical `Constitution.md`. Result: **300** `11.4.*` anchor blocks
   (300 numbered anchors plus the sub-anchor ids `11.4.10.A`, `11.4.184(I)`, `11.4.184(J)` the
   parser emits when a sub-clause carries its own block-start; the last is the retired §11.4.100).
2. **Gate list and gate status** — `bash scripts/gates/cm_gate_ledger_ratchet.sh`, whose ledger dump
   is the authoritative IMPLEMENTED / DEFERRED / UNIMPLEMENTED verdict per `CM-*` token. No
   home-grown gate-name regex was used to derive the gate set or its status.
3. **Anchor → gate mapping** — the `CM-*` tokens that occur inside each anchor's own extracted
   BODY. `CM-COVENANT-*-PROPAGATION` tokens are counted separately, because they assert only that
   a literal occurs in the governance files — they do not enforce the anchor's mandate. Every other
   `CM-*` token is treated as a mechanism gate.
4. **Can-it-fail** — a paired test for the gate's OWN implementation file: `<stem>_mutation_test.sh`,
   `test_<stem>.sh`, `<stem>_test.sh` (dash and underscore spellings), else any test file in the same
   directory that names the implementation or the gate token. A missing pair is reported as
   `unproven-no-mutation-test`, never assumed to be a bluff; two gates were spot-run live (§3.2).
5. **Control needles (§11.4.273), so no null in this report is an instrument artefact:** the gate
   table yielded **742** rows (**309** IMPLEMENTED / **420** DEFERRED / **13** UNIMPLEMENTED); the corpus
   grep control returned **1** hit for the known-present needle `CM-GATE-LEDGER-RATCHET` and **0** for
   the fabricated needle `CM-ZZZ-FABRICATED-CONTROL`.

## 1. Headline counts

| anchor status | count | meaning |
| --- | --- | --- |
| ENFORCED | 119 | at least one NON-propagation gate for this anchor is IMPLEMENTED at a real seam |
| DEFERRED | 137 | the anchor names mechanism gate(s), but not one of them is implemented |
| PROPAGATION-ONLY | 16 | the only gates named are text-presence (propagation) gates — the mandate itself is unchecked |
| NO-GATE | 28 | the anchor names no `CM-*` token at all — invisible to the named-gate ledger |
| **total** | **300** | |

By can-it-fail verdict: `not-implemented` ×137, `proven-mutation-pair` ×116, `not-applicable` ×28, `no-enforcement-site` ×16, `mixed:invalid-mutation-pair+proven-mutation-pair` ×1, `unproven-no-mutation-test` ×1, `skip-when-unbound` ×1.

**Only 116 of 300 anchors (39%) stand on a gate whose paired mutation test exists.**

## 2. Ranked findings

### (a) Mandated, no gate at all — 28 anchors

These anchors carry a MUST and name no gate token. The §11.4.227(A) ledger binds named TOKENS, so an
anchor that names none is invisible to it; `scripts/gates/anchor_seam_coverage.tsv` was built for
this class but does not cover all of them — see §3.1.

| anchor | mandate (anchor title) | gate(s) named | can it fail |
| --- | --- | --- | --- |
| 11.4.1 | FAIL-bluffs are equally forbidden | none | not-applicable |
| 11.4.2 | Recorded-evidence requirement | none | not-applicable |
| 11.4.3 | Per-environment-topology test dispatch | none | not-applicable |
| 11.4.4 | Test-interrupt-on-discovery + retest-from-clean-baseline | none | not-applicable |
| 11.4.5 | Captured-evidence quality analysis | none | not-applicable |
| 11.4.6 | No-guessing mandate | none | not-applicable |
| 11.4.7 | Demotion-evidence rule | none | not-applicable |
| 11.4.8 | Deep-web-research-before-implementation | none | not-applicable |
| 11.4.9 | Batch-source-fixes-before-rebuild | none | not-applicable |
| 11.4.10 | Credentials-handling mandate | none | not-applicable |
| 11.4.11 | File-layout discipline | none | not-applicable |
| 11.4.12 | Auto-generated docs sync mandate | none | not-applicable |
| 11.4.13 | Out-of-band sink-side captured-evidence | none | not-applicable |
| 11.4.14 | Test playback cleanup mandate | none | not-applicable |
| 11.4.25 | Full-Automation-Coverage Mandate (User mandate, 2026-05-15) | none | not-applicable |
| 11.4.26 | Constitution-Submodule Update Workflow Mandate (User mandate, 2026-05-15) | none | not-applicable |
| 11.4.32 | Post-Constitution-Pull Validation Mandate (User mandate, 2026-05-15) | none | not-applicable |
| 11.4.29 | Lowercase-Snake_Case-Naming Mandate (User mandate, 2026-05-15) | none | not-applicable |
| 11.4.38 | Installable-Asset Evidence Mandate (User mandate, 2026-05-17) | none | not-applicable |
| 11.4.39 | Per-Feature On-Device End-User Validation Mandate (iter-76, 2026-05-17) | none | not-applicable |
| 11.4.72 | Audio Top-Priority Mandate (User mandate, 2026-05-20) | none | not-applicable |
| 11.4.79 | Own-org submodules MUST be included in the CodeGraph index (User mandate, 2026-05-21) | none | not-applicable |
| 11.4.80 | CodeGraph regular-update + sync automation mandate (User mandate, 2026-05-21) | none | not-applicable |
| 11.4.83 | docs/qa/ end-user evidence mandate (User mandate, 2026-05-22) | none | not-applicable |
| 11.4.84 | Working-tree quiescence rule for subagent commits (User mandate, 2026-05-22) | none | not-applicable |
| 11.4.85 | Stress + Chaos Test Mandate (User mandate, 2026-05-24) | none | not-applicable |
| 11.4.100 | RETIRED. | none | not-applicable |
| 11.4.184(J) | Registry authentication for image-pulling SonarQube scans: integral, documented, works out of the box (operator mandate, 2026-11-12; EXTENSION of §... | none | not-applicable |

### (a2) Propagation-only — 16 anchors

These name only `CM-COVENANT-*-PROPAGATION`-class gates. Those assert that the anchor literal is
present in `Constitution.md` / `CLAUDE.md` / `AGENTS.md`; they do not check that the mechanism the
anchor mandates exists. Operationally these anchors are as unenforced as (a).

| anchor | mandate (anchor title) | gate(s) named | can it fail |
| --- | --- | --- | --- |
| 11.4.42 | Iteration-discipline mandate (User mandate, 2026-05-18) | CM-COVENANT-114-40-PROPAGATION,CM-COVENANT-114-42-PROPAGATION | no-enforcement-site |
| 11.4.43 | TDD-Fix-Discipline Mandate (User mandate, 2026-05-18) | CM-COVENANT-114-43-PROPAGATION | no-enforcement-site |
| 11.4.66 | Blocker-resolution interactive-clarification mandate (User mandate, 2026-05-19) | CM-COVENANT-114-66-PROPAGATION | no-enforcement-site |
| 11.4.70 | Subagent-Driven Execution Is The Default (User mandate, 2026-05-20) | CM-COVENANT-114-70-SUBAGENT-DEFAULT-PROPAGATION | no-enforcement-site |
| 11.4.71 | Pre-Push Fetch + Investigate + Integrate Mandate (User mandate, 2026-05-20) | CM-COVENANT-114-71-PROPAGATION | no-enforcement-site |
| 11.4.87 | Endless-loop autonomous work + zero-idle agent dispatch + anti-bluff testing mandate (User mandate, 2026-05-26) | CM-COVENANT-114-87-PROPAGATION | no-enforcement-site |
| 11.4.98 | Full-Automation Anti-Bluff Mandate — Live tests MUST be re-runnable end-to-end without manual intervention (User mandate, 2026-05-28) | CM-COVENANT-114-98-PROPAGATION | no-enforcement-site |
| 11.4.99 | Latest-Source Documentation Cross-Reference Mandate — instructions, guides, and manuals MUST be verified against the latest official online sources... | CM-COVENANT-114-99-PROPAGATION | no-enforcement-site |
| 11.4.101 | Autonomous-decision-over-blocking mandate (User mandate, 2026-05-28) | CM-COVENANT-114-101-PROPAGATION | no-enforcement-site |
| 11.4.102 | Mandatory systematic-debugging activation + always-loaded skill-discovery + plugin-dependency availability (User mandate, 2026-05-29) | CM-COVENANT-114-102-PROPAGATION | no-enforcement-site |
| 11.4.103 | Continuous parallel-stream working routine (User mandate, 2026-05-29) | CM-COVENANT-114-103-PROPAGATION | no-enforcement-site |
| 11.4.104 | Participant identity, attribution & notification-tagging (User mandate, 2026-05-31) | CM-COVENANT-114-104-PROPAGATION | no-enforcement-site |
| 11.4.105 | Natural-language intent recognition & clarification (User mandate, 2026-05-31) | CM-COVENANT-114-105-PROPAGATION | no-enforcement-site |
| 11.4.106 | Docs Chain — mechanical documentation/DB sync engine (Operator mandate, 2026-05-31) | CM-COVENANT-114-106-PROPAGATION | no-enforcement-site |
| 11.4.126 | Default autonomous-loop working mode from first prompt (User mandate, 2026-06-04) | CM-COVENANT-114-126-PROPAGATION | no-enforcement-site |
| 11.4.172 | Mandatory production-readiness planning with realistic timeline projection (User mandate, 2026-06-29). | CM-COVENANT-114-172-PROPAGATION | no-enforcement-site |

### (b) Gate exists but cannot fail — 7 anchors touched

Two distinct sub-classes, both measured.

**(b1) Phantom `IMPLEMENTED` credits (11 gates).** The ledger credits each of these as IMPLEMENTED,
pointing at a file that merely MENTIONS the token — a comment, a test assertion string, or a line-wrap
artefact — with no enforcement seam behind it (§11.4.201(7)(a) carrier-vs-thing; the ledger's own
extractor matches token presence, so a comment satisfies it):

| gate | anchor it belongs to | why the credit is false | attributed site |
| --- | --- | --- | --- |
| `CM-AF-RELIABILITY-CHECK` | §11.4.50 | occurs 0x in Constitution.md; real gate CM-AF-RELIABILITY-CHECK-WIRED is DEFERRED | `scripts/gates/gate_ledger.sh (comment)` |
| `CM-AF-UI-DRIVEN` | §11.4.48 | occurs 0x in Constitution.md; real gate CM-AF-UI-DRIVEN-VIDEO-COVERAGE is DEFERRED | `scripts/gates/gate_ledger.sh (comment)` |
| `CM-COVENANT-114-50` | §11.4.50 | occurs 0x in Constitution.md (line-wrap artefact) | `scripts/gates/gate_ledger.sh (comment)` |
| `CM-UNIVERSAL-MARKDOWN-EXPORT` | §11.4.65 | occurs 0x in Constitution.md; real gate CM-UNIVERSAL-MARKDOWN-EXPORT-SYNC is IMPLEMENTED | `scripts/gates/gate_ledger.sh (comment)` |
| `CM-MAXRES-DYNAMIC-BUILD` | §12.11 | no wrapper exists; named only in a comment | `scripts/fastcycle/verify/plan_struct_check.py (comment)` |
| `CM-NPROC-HEADROOM-CHECK` | §12.12 | no wrapper exists; named only in a comment | `scripts/fastcycle/verify/plan_struct_check.py (comment)` |
| `CM-COVENANT-12-11-PROPAGATION` | §12.11 | no wrapper exists; named only in a comment | `scripts/fastcycle/verify/plan_struct_check.py (comment)` |
| `CM-COVENANT-12-12-PROPAGATION` | §12.12 | no wrapper exists; named only in a comment | `scripts/fastcycle/verify/plan_struct_check.py (comment)` |
| `CM-COVENANT-114-170-PROPAGATION` | §11.4.170 | no wrapper exists; named only in a test assertion | `scripts/fastcycle/tests/test_plan_struct_landing_rulediff_red.sh` |
| `CM-COVENANT-114-182-PROPAGATION` | §11.4.182 | no wrapper exists; named only in a test assertion | `scripts/fastcycle/tests/test_fc_timer_prebuild_red.sh` |
| `CM-COVENANT-114-109-PROPAGATION` | §11.4.109 | no wrapper exists; named only in a mention | `scripts/gates/cm_dependency_adoption_admitted.sh` |

Consequence, and it is the sharp one: for **§11.4.48 and §11.4.50** the phantom bare name is counted
IMPLEMENTED while the REAL gate for the same anchor (`CM-AF-UI-DRIVEN-VIDEO-COVERAGE`,
`CM-AF-RELIABILITY-CHECK-WIRED`) is DEFERRED. The phantom credit hides the deferral.

**(b2) Anchors whose phantom credit was discounted — their real status is the one shown (7):**

| anchor | mandate (anchor title) | gate(s) named | can it fail |
| --- | --- | --- | --- |
| 11.4.48 | UI-Driven Video Testing Mandate (User mandate, 2026-05-18) | CM-AF-UI-DRIVEN,CM-AF-UI-DRIVEN-VIDEO-COVERAGE,CM-COVENANT-114-48-PROPAGATION | not-implemented |
| 11.4.50 | Deterministic Consistency Mandate (User mandate, 2026-05-18) | CM-AF-FEATURE-COVERAGE-MATRIX,CM-AF-RELIABILITY-CHECK,CM-AF-RELIABILITY-CHECK-WIRED,CM-... | not-implemented |
| 11.4.65 | Universal Markdown export mandate (User mandate, 2026-05-19) | CM-COVENANT-114-65-PROPAGATION,CM-UNIVERSAL-MARKDOWN,CM-UNIVERSAL-MARKDOWN-EXPORT,CM-UN... | proven-mutation-pair |
| 11.4.109 | Mandatory Anti-Forgetting Enforcement: PreToolUse Guard Hook + Subagent Constitutional Preamble + Orchestrator Pre-Action Checklist (Operator mandate) | CM-ANTI-FORGETTING-ENFORCEMENT,CM-COVENANT-114-109-PROPAGATION | not-implemented |
| 11.4.170 | Device-independent host-side rendered-UI visual-proof mandate (User mandate, 2026-06-25). | CM-COVENANT-114-170-PROPAGATION,CM-HOST-RENDERED-UI-VISUAL-PROOF | not-implemented |
| 11.4.182 | Track+branch work-stream identity label `(T<N>/<branch>)` on every agent/subagent/work-stream label and every operator-facing work-stream reference... | CM-COVENANT-114-182-PROPAGATION,CM-TRACK-BRANCH-LABEL | proven-mutation-pair |
| 11.4.232 | Anti-mess long-op orchestration: every long-op is registered, single-owned-per-purpose, liveness-PROVEN, handed-off-on-stop, safely-reaped, consist... | CM-AGENT-TYPE-LABEL,CM-COVENANT-114-182-PROPAGATION,CM-COVENANT-114-232-PROPAGATION,CM-... | proven-mutation-pair |

**(b3) ENFORCED but can-it-fail unproven (1)** — the gate is implemented, its paired mutation test is
missing, so nothing proves it can return FAIL:

| anchor | mandate (anchor title) | gate(s) named | can it fail |
| --- | --- | --- | --- |
| 11.4.236 | QA-deploy-readiness gate: no manual-QA hand-off until the mandated validation produced a candidate-fingerprinted PASS verdict; a blocker MUST bind ... | CM-COVENANT-114-236-PROPAGATION,CM-QA-DEPLOY-READINESS-GATE | unproven-no-mutation-test |

**(b4) ENFORCED but the gate SKIPs on this tree (1)** — `CM-WAIVER-ROSTERED-EXPIRY-TRACKED` returns
exit 4 (`VERDICT: SKIP`) because this repo declares no authoriser roster. Honest, but §11.4.271 is
enforced in name only here until a consumer binds it.

### (c) Deferred — 137 anchors

Every mechanism gate these anchors name is registered as a deferral. The full per-anchor detail is in
the TSV; the distribution of the deferral TARGETS is the finding:

| deferral id | gates riding it | nature |
| --- | --- | --- |
| `OWED-GATE-192` | 175 | "named gates with no executable seam" — a bulk bucket, not a per-gate plan |
| `OWED-GATE-191` | 127 | "§11.4.* propagation gates with no generated wrapper" — a bulk bucket |
| every other id | 118 | individually planned deferrals |

**302 of the 420 deferred gates (72%) ride two bulk buckets.** A bucket entry is a registered deferral
as §11.4.227(A) requires, but it carries no per-gate implementation plan and no trigger.

Deferred anchors, with the mechanism gates they name:

| anchor | mandate (anchor title) | gate(s) named | can it fail |
| --- | --- | --- | --- |
| 11.4.10.A | Pre-store credential leak audit (User mandate, 2026-05-17) | CM-PRE-STORE-CREDENTIAL-AUDIT | not-implemented |
| 11.4.17 | Universal-vs-project classification of new rules (User mandate, 2026-05-14) | CM-UNIVERSAL-VS-PROJECT-CLASSIFICATION | not-implemented |
| 11.4.20 | Subagent-driven-by-default mandate (User mandate, 2026-05-14) | CM-SUBAGENT-DELEGATION-AUDIT | not-implemented |
| 11.4.18 | Script documentation mandate (User mandate, 2026-05-14) | CM-SCRIPT-DOCS-SYNC | not-implemented |
| 11.4.24 | Build-resource stats tracking mandate (User mandate, 2026-05-14) | CM-BUILD-RESOURCE-STATS-TRACKER | not-implemented |
| 11.4.27 | No-Fakes-Beyond-Unit-Tests + 100%-Test-Type-Coverage Mandate (User mandate, 2026-05-15) | CM-COVENANT-114-27-PROPAGATION,CM-NO-FAKES-BEYOND-UNIT-TESTS,CM-TEST-TYPE-BREADTH-SEVEN... | not-implemented |
| 11.4.37 | Fetch-before-edit mandate (User mandate, 2026-05-15) | CM-FETCH-BEFORE-EDIT-AUDIT | not-implemented |
| 11.4.40 | Full-suite retest before release tag mandate (User mandate, 2026-05-17) | CM-FULL-SUITE-RETEST-MANDATE | not-implemented |
| 11.4.41 | Pre-Force-Push Merge-First Mandate (User mandate, 2026-05-17) | CM-FORCE-PUSH-MERGE-FIRST | not-implemented |
| 11.4.46 | Validate-recent-work-before-post-flash-tests mandate (User mandate, 2026-05-18) | CM-AF-RECENT-WORK-VALIDATION-GATE,CM-AF-VALIDATION-ARTIFACT-FILE,CM-COVENANT-114-46-PRO... | not-implemented |
| 11.4.48 | UI-Driven Video Testing Mandate (User mandate, 2026-05-18) | CM-AF-UI-DRIVEN,CM-AF-UI-DRIVEN-VIDEO-COVERAGE,CM-COVENANT-114-48-PROPAGATION | not-implemented |
| 11.4.49 | Dual-Approach Testing Mandate (User mandate, 2026-05-18) | CM-AF-DUAL-APPROACH-COVERAGE,CM-AF-KINOPOISK-5-1-DUAL-COVERAGE,CM-COVENANT-114-49-PROPA... | not-implemented |
| 11.4.50 | Deterministic Consistency Mandate (User mandate, 2026-05-18) | CM-AF-FEATURE-COVERAGE-MATRIX,CM-AF-RELIABILITY-CHECK,CM-AF-RELIABILITY-CHECK-WIRED,CM-... | not-implemented |
| 11.4.51 | Live-ADB-First Maximization Mandate (User mandate, 2026-05-18) | CM-AF-CLASSIFY-FIX-HELPER-EXISTS,CM-AF-LIVE-ADB-FIRST-COMMIT-MARKER,CM-COVENANT-114-51-... | not-implemented |
| 11.4.52 | Autonomous-Validation Mandate (User mandate, 2026-05-18) | CM-AF-AUTONOMOUS-PATH-PER-FEATURE,CM-COVENANT-114-51-PROPAGATION,CM-COVENANT-114-52-PRO... | not-implemented |
| 11.4.54 | ATM-NNN ticket identifier mandate (User mandate, 2026-05-19) | CM-ATM-TICKET-IDS-COMPLETE,CM-ATM-TICKET-IDS-MONOTONIC,CM-ATM-TICKET-IDS-UNIQUE,CM-COVE... | not-implemented |
| 11.4.58 | Parallel-development methodology (User mandate, 2026-05-19) | CM-COVENANT-114-58-PROPAGATION,CM-PWU-ANTI-BLUFF-COVERAGE,CM-PWU-LOCK-HIERARCHY,CM-PWU-... | not-implemented |
| 11.4.68 | Positive sink-side / downstream evidence mandate (User mandate, 2026-05-20) | CM-COVENANT-114-68-PROPAGATION,CM-POSITIVE-SINK-EVIDENCE-PER-AUDIO-TEST | not-implemented |
| 11.4.69 | Universal Sink-Side Positive-Evidence Taxonomy + Mechanical Enforcement (User mandate, 2026-05-20) | CM-AB-PASS-WITH-EVIDENCE-EVERYWHERE,CM-COVENANT-114-69-PROPAGATION,CM-NO-FAIL-OPEN-SKIP... | not-implemented |
| 11.4.73 | Main-specification document versioning + revision discipline (User mandate, 2026-05-20) | CM-SPEC-VERSION-DISCIPLINE | not-implemented |
| 11.4.74 | Submodule-catalogue-first discovery + extend-don't-reimplement (User mandate, 2026-05-20) | CM-SUBMODULE-CATALOGUE-CHECK | not-implemented |
| 11.4.76 | Containers-submodule mandate (User mandate, 2026-05-20) | CM-CONTAINERS-USED | not-implemented |
| 11.4.77 | Regeneration-mechanism-required mandate (User mandate, 2026-05-20) | CM-GITIGNORE-REGEN-MECHANISM | not-implemented |
| 11.4.81 | Cross-platform-parity mandate (User mandate, 2026-05-21) | CM-CROSS-PLATFORM-PARITY | not-implemented |
| 11.4.82 | Iteration-speedup discipline mandate (User mandate, 2026-05-22) | CM-ITERATION-SPEEDUP-DISCIPLINE | not-implemented |
| 11.4.88 | Background-push mandate: commit-lock release immediately after commit, push runs detached (User mandate, 2026-05-26) | CM-BACKGROUND-PUSH-WIRED,CM-COVENANT-114-88-PROPAGATION | not-implemented |
| 11.4.89 | Background test execution mandate (User mandate, 2026-05-27) | CM-BACKGROUND-TEST-EXECUTION-WIRED,CM-COVENANT-114-89-PROPAGATION | not-implemented |
| 11.4.92 | Multi-pass change-evaluation discipline (User mandate, 2026-05-27) | CM-COVENANT-114-92-PROPAGATION,CM-MULTI-PASS-EVALUATION-EVIDENCE | not-implemented |
| 11.4.94 | Zero-idle priority-first parallel-by-default operating mode (User mandate, 2026-05-27) | CM-COVENANT-114-94-PROPAGATION,CM-PARALLEL-WORK-AUDIT | not-implemented |
| 11.4.96 | Safe-parallel-work-with-long-build catalogue + mandate (User mandate, 2026-05-27) | CM-COVENANT-114-96-PROPAGATION,CM-PARALLEL-WORK-DURING-BUILD-AUDIT | not-implemented |
| 11.4.97 | Maximum-use-of-idle-time mandate + progress-update cadence (User mandate, 2026-05-27) | CM-COVENANT-114-97-PROPAGATION,CM-IDLE-TIME-AUDIT | not-implemented |
| 11.4.107 | Anti-bluff AV/test-validation techniques mandate (User-driven research, 2026-06-02) | CM-AV-LIVENESS-NO-FROZEN-FRAME,CM-COVENANT-114-107-PROPAGATION | not-implemented |
| 11.4.108 | Four-layer fix-verification + runtime-signature-as-definition-of-done mandate (systematic-debugging Phase 4.5, 2026-06-03) | CM-COVENANT-114-108-PROPAGATION,CM-RUNTIME-SIGNATURE-REGISTRY | not-implemented |
| 11.4.109 | Mandatory Anti-Forgetting Enforcement: PreToolUse Guard Hook + Subagent Constitutional Preamble + Orchestrator Pre-Action Checklist (Operator mandate) | CM-ANTI-FORGETTING-ENFORCEMENT,CM-COVENANT-114-109-PROPAGATION | not-implemented |
| 11.4.110 | Pre-build build-readiness verdict + change-impact clash detection mandate (operator mandate, 2026-06-03) | CM-BUILDGRAPH-DRYRUN-WIRED,CM-CHANGE-IMPACT-CLASH-DETECTOR,CM-COVENANT-114-110-PROPAGAT... | not-implemented |
| 11.4.112 | Structural-impossibility won't-fix classification mandate (research-derived, 2026-06-03) | CM-COVENANT-114-112-PROPAGATION,CM-WONT-FIX-STRUCTURAL-IMPOSSIBILITY | not-implemented |
| 11.4.114 | Last-known-good-tag regression isolation mandate (1.1.8-dev remediation, 2026-06-03) | CM-COVENANT-114-114-PROPAGATION,CM-REGRESSION-ISOLATED-AGAINST-KNOWN-GOOD | not-implemented |
| 11.4.116 | Real-time conductor↔autonomous-test-framework sync channel mandate (1.1.8-dev remediation, 2026-06-03) | CM-AUTONOMOUS-FRAMEWORK-SYNC-CHANNEL,CM-COVENANT-114-116-PROPAGATION | not-implemented |
| 11.4.117 | Computer-vision / OCR pixel-oracle fallback for non-introspectable UIs mandate (1.1.8-dev remediation, 2026-06-03) | CM-COVENANT-114-117-PROPAGATION,CM-CV-OCR-PIXEL-ORACLE-FALLBACK | not-implemented |
| 11.4.118 | Discovery-pressure to confirm known-issue-set completeness mandate (1.1.8-dev remediation, 2026-06-03) | CM-COVENANT-114-118-PROPAGATION,CM-DISCOVERY-COVERAGE-ENUMERATED | not-implemented |
| 11.4.119 | Single-resource-owner partitioning for parallel hardware testing mandate (1.1.8-dev remediation, 2026-06-03) | CM-COVENANT-114-119-PROPAGATION,CM-SINGLE-RESOURCE-OWNER-PARTITION | not-implemented |
| 11.4.121 | No-commit-while-build-writes-tracked-artifacts mandate (1.1.8-dev remediation, 2026-06-03) | CM-COVENANT-114-121-PROPAGATION,CM-NO-COMMIT-DURING-ARTIFACT-WRITE | not-implemented |
| 11.4.122 | No-silent-removal-of-existing-components-without-operator-confirmation mandate (User mandate, 2026-06-03) | CM-COVENANT-114-122-PROPAGATION,CM-NO-SILENT-COMPONENT-REMOVAL | not-implemented |
| 11.4.123 | Rock-solid-proof-or-deep-research mandate (User mandate, 2026-06-03) | CM-COVENANT-114-123-PROPAGATION,CM-ROCK-SOLID-PROOF-OR-RESEARCH | not-implemented |
| 11.4.124 | Dead/unwired-code investigate-before-remove mandate (User mandate, 2026-06-04) | CM-COVENANT-114-124-PROPAGATION,CM-DEAD-CODE-INVESTIGATE-BEFORE-REMOVE | not-implemented |
| 11.4.125 | Code-review-agent gate before pre-build + main build (mandatory multi-layer review) (User mandate, 2026-06-04) | CM-CODE-REVIEW-GATE-BEFORE-BUILD,CM-COVENANT-114-125-PROPAGATION | not-implemented |
| 11.4.128 | Always-on device-recording mandate (User mandate, 2026-06-06) | CM-COVENANT-114-128-PROPAGATION,CM-DEVICE-RECORDING-ALWAYS-ON | not-implemented |
| 11.4.129 | Huge-blocker release protocol (User mandate, 2026-06-06) | CM-COVENANT-114-129-PROPAGATION,CM-HUGE-BLOCKER-FULL-RESTART | not-implemented |
| 11.4.130 | Post-remediation validate-the-fix-FIRST-after-redeploy (User mandate, 2026-06-06) | CM-COVENANT-114-130-PROPAGATION,CM-FIX-FIRST-AFTER-REDEPLOY | not-implemented |
| 11.4.132 | Risk-ordered validation priority mandate (User mandate, 2026-06-07) | CM-COVENANT-114-132-PROPAGATION,CM-RISK-ORDERED-VALIDATION-PRIORITY | not-implemented |
| 11.4.133 | Target-System + hardware safety mandate (User mandate, 2026-06-08) | CM-COVENANT-114-133-PROPAGATION,CM-TARGET-HARDWARE-SAFETY | not-implemented |
| 11.4.134 | Code-review iterate-until-GO + rock-solid-evidence mandate (User mandate, 2026-06-08) | CM-CODE-REVIEW-ITERATE-UNTIL-GO,CM-COVENANT-114-134-PROPAGATION | not-implemented |
| 11.4.136 | Real-content end-to-end playback-test mandate (User mandate, 2026-06-08) | CM-COVENANT-114-136-PROPAGATION,CM-REAL-CONTENT-PLAYBACK-TEST | not-implemented |
| 11.4.137 | Subtitle/caption content-correctness oracle + secure-display-proxy-honesty mandate (User mandate, 2026-06-08) | CM-COVENANT-114-137-PROPAGATION,CM-SUBTITLE-CONTENT-CORRECTNESS-ORACLE | not-implemented |
| 11.4.138 | Operator-escape => mandatory bluff-audit + permanent guard (User mandate, 2026-06-08) | CM-COVENANT-114-138-PROPAGATION,CM-OPERATOR-ESCAPE-BLUFF-AUDIT | not-implemented |
| 11.4.139 | Fresh-process clean-artifact runtime-signature mandate (User mandate, 2026-06-08) | CM-CLEAN-ARTIFACT-RUNTIME-SIGNATURE,CM-COVENANT-114-139-PROPAGATION | not-implemented |
| 11.4.141 | Token-efficiency mandate (research-derived + operator mandate, 2026-06-09) | CM-CONTEXT-FOOTPRINT-BUDGET,CM-COVENANT-114-141-PROPAGATION,CM-COVENANT-114-N-PROPAGATI... | not-implemented |
| 11.4.142 | Universal code-review mandate — every change reviewed, always, no exception (User mandate, 2026-06-09) | CM-CODE-REVIEW-GATE-BEFORE-BUILD,CM-COVENANT-114-142-PROPAGATION,CM-EVERY-CHANGE-REVIEWED | not-implemented |
| 11.4.143 | Real-user-journey mandate for video-streaming-app full-automation tests (User mandate, 2026-06-10) | CM-COVENANT-114-143-PROPAGATION,CM-VIDEO-REAL-JOURNEY-TEST | not-implemented |
| 11.4.144 | Tracked/recorded-device availability-following mandate (User mandate, 2026-06-10) | CM-COVENANT-114-144-PROPAGATION,CM-DEVICE-AVAILABILITY-FOLLOWED | not-implemented |
| 11.4.145 | Independent multi-angle impact-research per change (User mandate, 2026-06-10) | CM-COVENANT-114-145-PROPAGATION,CM-IMPACT-RESEARCH-PER-CHANGE | not-implemented |
| 11.4.146 | Reproduce-first test + same-test-confirms-fix + mandatory extend-to-all-cases workflow (User mandate, 2026-06-10) | CM-COVENANT-114-146-PROPAGATION,CM-REPRODUCE-FIRST-THEN-EXTEND,CM-STATUS-CUSTODY | not-implemented |
| 11.4.147 | Crashed-agent respawn-until-complete + no-work-loss registry mandate (User mandate, 2026-06-10) | CM-COVENANT-114-147-PROPAGATION,CM-CRASHED-AGENT-RESPAWN-TRACKED | not-implemented |
| 11.4.149 | Per-workable-item testing-diary mandate (User mandate, 2026-06-10) | CM-COVENANT-114-149-PROPAGATION,CM-DIARY-PASS-REQUIRES-EVIDENCE,CM-TEST-DIARY-SYNC | not-implemented |
| 11.4.150 | Mandatory deep multi-angle web research per change/issue, before declaring fixed or structural (User mandate, 2026-06-11) | CM-COVENANT-114-150-PROPAGATION,CM-DEEP-RESEARCH-PER-ISSUE | not-implemented |
| 11.4.152 | Crashlytics-recorded-data continuous monitoring + systematic-debug + regression-test-coverage mandate (User mandate, 2026-06-13) | CM-COVENANT-114-152-PROPAGATION,CM-CRASHLYTICS-ISSUE-FULLY-COVERED | not-implemented |
| 11.4.153 | Comprehensive per-feature Status + Status_Summary document set with mandatory video-recording confirmation (User mandate, 2026-06-15) | CM-COVENANT-114-153-PROPAGATION,CM-FEATURE-STATUS-COMPLETE,CM-FEATURE-STATUS-VIDEO-CONF... | not-implemented |
| 11.4.154 | Window-scoped capture + fresh-corpus rotation for feature/QA recordings (User mandate, 2026-06-15) | CM-COVENANT-114-154-PROPAGATION,CM-WINDOW-SCOPED-FRESH-CORPUS-RECORDING | not-implemented |
| 11.4.155 | Project-name-prefixed feature/QA recording filenames (User mandate, 2026-06-15) | CM-COVENANT-114-155-PROPAGATION,CM-RECORDING-PROJECT-NAME-PREFIX | not-implemented |
| 11.4.158 | Intensive all-feature/flow/edge-case video-recording + read-the-screen content-verification mandate (User mandate, 2026-06-16) | CM-COVENANT-114-158-PROPAGATION,CM-INTENSIVE-RECORDING-COVERAGE,CM-RECORDING-CONTENT-RE... | not-implemented |
| 11.4.159 | Mandatory window-specific video recording + vision validation mandate (User mandate, 2026-06-20) | CM-COVENANT-114-159-PROPAGATION,CM-WINDOW-VIDEO-VALIDATED | not-implemented |
| 11.4.160 | Vision-verified recording + HelixQA bridge mandate (User mandate, 2026-06-21) | CM-COVENANT-114-160-PROPAGATION,CM-VISION-VERIFIED-RECORDING-BRIDGE | not-implemented |
| 11.4.161 | Rootless container runtime mandate (User mandate, 2026-06-21) | CM-COVENANT-114-161-PROPAGATION,CM-ROOTLESS-CONTAINER-RUNTIME | not-implemented |
| 11.4.163 | Universal Media Validation & Verification Mandate (User mandate, 2026-06-21) | CM-COVENANT-114-163-PROPAGATION,CM-MEDIA-VALIDATION-PIPELINE | not-implemented |
| 11.4.165 | Universal Independent Verification Agent Mandate (User mandate, 2026-06-21) | CM-COVENANT-114-165-PROPAGATION,CM-INDEPENDENT-VERIFICATION-AGENT | not-implemented |
| 11.4.166 | REPEALED (operator decision, 2026-06-22). | CM-COVENANT-114-166-PROPAGATION,CM-SEMGREP-WIRED | not-implemented |
| 11.4.167 | Big-work-item feature work-stream lifecycle (own copy-on-write project copy + own branch/tags + per-feature builds, no-merge-until-approved, trunk-... | CM-COVENANT-114-167-PROPAGATION,CM-FEATURE-WORKSTREAM-COW-CLONE,CM-FEATURE-WORKSTREAM-N... | not-implemented |
| 11.4.169 | Mandatory comprehensive test-type coverage with anti-bluff captured evidence (User mandate, 2026-06-25) | CM-COVENANT-114-169-PROPAGATION,CM-MANDATORY-TEST-TYPES-COVERED,CM-SUITE-SHAPE-DECLARED... | not-implemented |
| 11.4.170 | Device-independent host-side rendered-UI visual-proof mandate (User mandate, 2026-06-25). | CM-COVENANT-114-170-PROPAGATION,CM-HOST-RENDERED-UI-VISUAL-PROOF | not-implemented |
| 11.4.173 | Containerized + distributed build mandate (User mandate, 2026-06-29). | CM-CONTAINERIZED-DISTRIBUTED-BUILD,CM-COVENANT-114-173-PROPAGATION | not-implemented |
| 11.4.177 | Developer-tooling project-decoupling + invocation-directory operation (User mandate, 2026-07-04). | CM-COVENANT-114-177-PROPAGATION,CM-TOOLING-PROJECT-DECOUPLED | not-implemented |
| 11.4.178 | Track-qualified identity for parallel work streams (session-name collision ban) (User mandate, 2026-07-04). | CM-COVENANT-114-178-PROPAGATION,CM-TRACK-QUALIFIED-IDENTITY | not-implemented |
| 11.4.179 | Corruption-isolated parallel git streams (own-.git independent clones, not shared-common-dir worktrees) (User mandate, 2026-07-04). | CM-COVENANT-114-179-PROPAGATION,CM-GIT-STREAMS-OWN-COMMON-DIR | not-implemented |
| 11.4.183 | Maximal multi-agent utilization per work-stream + full-constitution-application + zero-bluff mandate (User mandate, 2026-07-07). | CM-COVENANT-114-183-PROPAGATION,CM-MAX-AGENTS-PER-TRACK | not-implemented |
| 11.4.184 | Mandatory SonarQube static-analysis CLI + local tooling installed and PATH-discoverable (User mandate, 2026-07-06). | CM-COVENANT-114-184-PROPAGATION,CM-SONARQUBE-CLI-INSTALLED | not-implemented |
| 11.4.184(I) | HawkScan (DAST) + OWASP ZAP + gitleaks + Trivy: mandatory local security-tooling extension (operator mandate, 2026-09-18). | CM-COVENANT-114-184-PROPAGATION,CM-GITLEAKS-INSTALLED,CM-HAWKSCAN-SCAFFOLDED,CM-TRIVY-I... | not-implemented |
| 11.4.185 | Manual QA-team testing as the mandatory FINAL confirmation of done (User mandate, 2026-07-07). | CM-COVENANT-114-185-PROPAGATION,CM-MANUAL-QA-FINAL-CONFIRMATION | not-implemented |
| 11.4.188 | Regular main→feature merge cadence: every track / feature-branch MUST FREQUENTLY merge canonical `main` into itself DURING the work, never only at ... | CM-COVENANT-114-188-PROPAGATION,CM-REGULAR-MAIN-MERGE-INTO-FEATURE | not-implemented |
| 11.4.189 | Most-reopened cases get extra-depth live-testing scrutiny FIRST (User mandate, 2026-07-10). | CM-COVENANT-114-189-PROPAGATION,CM-MOST-REOPENED-EXTRA-DEPTH-LIVE-TEST | not-implemented |
| 11.4.190 | Website engineering-quality mandate: every project website MUST be fully responsive + completely SEO-optimized + uniquely OpenDesign-authored + ble... | CM-COVENANT-114-190-PROPAGATION,CM-WEBSITE-OPENDESIGN-UNIQUE,CM-WEBSITE-RESPONSIVE-PROV... | not-implemented |
| 11.4.192 | Continuous multi-track auto-backfill: a FREE track MUST be IMMEDIATELY re-assigned its next-highest-priority domain work-set, never left idle while... | CM-CONTINUOUS-MULTITRACK-BACKFILL,CM-COVENANT-114-192-PROPAGATION | not-implemented |
| 11.4.193 | Anti-blind-typing mandate: every UI interaction MUST be "seen" and "understood" via OCR/vision/screenshot proof, NEVER blind-typed (User mandate, 2... | CM-COVENANT-114-193-PROPAGATION,CM-NO-BLIND-TYPING | not-implemented |
| 11.4.194 | Exhaustive all-scenario, all-angle code-review + verify-against-captured-runtime-evidence mandate (User mandate, 2026-07-14) | CM-COVENANT-114-194-PROPAGATION,CM-EXHAUSTIVE-REVIEW-ALL-SCENARIOS | not-implemented |
| 11.4.195 | Branch-structure governance: taxonomy + merge-after-live-QA + flavor/product non-merge (User mandate, 2026-07-14) | CM-BRANCH-TAXONOMY-CLASS,CM-COVENANT-114-195-PROPAGATION | not-implemented |
| 11.4.196 | Native-alias-first priority + per-alias real-signal limit/subscription tracking + auto-rebind-on-recovery + resource-detection-by-real-identity-not... | CM-ALIAS-PRIORITY-LIMIT-TRACKING,CM-COVENANT-114-196-PROPAGATION | not-implemented |
| 11.4.197 | Research / kicked-off-work completion mandate: every research effort MUST be driven to full, wired, verified completion or explicitly closed — neve... | CM-COVENANT-114-197-PROPAGATION,CM-RESEARCH-COMPLETION-TRACKED | not-implemented |
| 11.4.198 | Default working mechanisms: multi-alias native-first orchestration AND heavy token-optimization are ALWAYS-ON defaults for single- and multi-track ... | CM-COVENANT-114-198-PROPAGATION,CM-DEFAULT-MECHANISMS-ALWAYS-ON | not-implemented |
| 11.4.199 | Exact-reproduction-sequence mandate: when a working reproduction exists, the investigation MUST use ITS exact sequence — a deviating repro proves N... | CM-COVENANT-114-199-PROPAGATION,CM-EXACT-REPRO-SEQUENCE | not-implemented |
| 11.4.200 | Non-targetable deploy/flash tooling MUST isolate exactly ONE eligible target and VERIFY-AFTER-WRITE on the INTENDED target (research-derived, 2026-... | CM-COVENANT-114-200-PROPAGATION,CM-DEPLOY-TARGET-ISOLATED-AND-VERIFIED | not-implemented |
| 11.4.201 | Every guard/gate MUST assert the REAL condition: a false-positive refusal is a FAIL-bluff, a false-negative pass is a PASS-bluff (research-derived,... | CM-COVENANT-114-201-PROPAGATION,CM-GUARD-ASSERTS-REAL-CONDITION,CM-METRIC-VALIDATED-AGA... | not-implemented |
| 11.4.209 | Code-review MUST run on the Opus model at xhigh effort as PRIMARY substrate, with a genuine-unavailability Sonnet fallback — no Fable, no escalatio... | CM-CODE-REVIEW-OPUS-XHIGH,CM-COVENANT-114-209-PROPAGATION | not-implemented |
| 11.4.211 | Merge-conflict resolution during main→feature/product/flavor merges MUST run on the Opus model at xhigh effort as PRIMARY substrate, with a genuine... | CM-COVENANT-114-211-PROPAGATION,CM-MERGE-CONFLICT-OPUS-XHIGH | not-implemented |
| 11.4.214 | Recurrence-links-not-mints: a defect that returns MUST reopen its existing item, never enter as a new id (research-derived, 2026-07-17) | CM-COVENANT-114-214-PROPAGATION,CM-RECURRENCE-LINKS-NOT-MINTS | not-implemented |
| 11.4.216 | Canonical machine-readable design-token source: one CSS custom-property file (`:root` + `[data-theme="dark"]`), generated bindings everywhere else ... | CM-COVENANT-114-216-PROPAGATION,CM-DESIGN-TOKEN-SINGLE-SOURCE | not-implemented |
| 11.4.217 | OpenDesign brand contract: every UI-shipping product carries a 9-section DESIGN.md + tokens.css twin with disjoint color roles, AA-pinned accents, ... | CM-COVENANT-114-217-PROPAGATION,CM-OPENDESIGN-BRAND-CONTRACT | not-implemented |
| 11.4.218 | Living design-library catalogue: every component × state × theme rendered self-contained + a cross-platform reusability matrix with per-cell proven... | CM-COVENANT-114-218-PROPAGATION,CM-DESIGN-LIBRARY-LIVING-CATALOGUE | not-implemented |
| 11.4.219 | Per-app screen catalogues: full-IA coverage per surface, per-platform chrome variants, honesty markers for unbuilt behavior (User mandate, 2026-07-22) | CM-COVENANT-114-219-PROPAGATION,CM-SCREEN-CATALOGUE-FULL-IA | not-implemented |
| 11.4.220 | Open-first design tooling: self-hosted open platforms are primary; proprietary tools are import/export targets only; design sources live in-repo in... | CM-COVENANT-114-220-PROPAGATION,CM-OPEN-DESIGN-TOOLING-PRIMARY | not-implemented |
| 11.4.221 | Motion discipline: token-bound durations/easings + machine-readable manifest + reduced-motion static fallbacks everywhere (User mandate, 2026-07-22) | CM-COVENANT-114-221-PROPAGATION,CM-MOTION-TOKEN-BOUND-REDUCED-FALLBACK | not-implemented |
| 11.4.222 | Design-completion export wave: a design is not done until token codegen, the honest-output raster matrix, both-theme renders, hand-off bundles, and... | CM-COVENANT-114-222-PROPAGATION,CM-DESIGN-EXPORT-WAVE-COMPLETE | not-implemented |
| 11.4.225 | Scheduler-quota burst-throttling telemetry + interactive-scope isolation from bursty fleets: progressive interactive degradation is diagnosed from ... | CM-COVENANT-114-225-PROPAGATION,CM-INTERACTIVE-SCOPE-NOT-QUOTA-STARVED,CM-QUOTA-THROTTL... | not-implemented |
| 11.4.226 | Evidence-class-at-closure + standing detection pressure: machinery presence does NOT predict whether a fix holds — the EVIDENCE CLASS at closure (r... | CM-COVENANT-114-226-PROPAGATION,CM-EVIDENCE-CLASS-AT-CLOSURE,CM-GUARD-FRESHNESS-SCHEDULER | not-implemented |
| 11.4.229 | Live in-session task/todo tracker MUST always be up to date and fully in sync with the real work state — never stale, never showing completed work ... | CM-COVENANT-114-229-PROPAGATION,CM-LIVE-TASK-TRACKER-IN-SYNC | not-implemented |
| 11.4.231 | Nano-precision model-tier selection: lightest-capable-model-first with dynamic mid-task escalation (User mandate, 2026-07-26, `CRITICAL`) | CM-COVENANT-114-231-PROPAGATION,CM-MODEL-TIER-LIGHTEST-CAPABLE | not-implemented |
| 11.4.237 | Mandatory exhaustive context-and-spirit-aware translation review: every localized artifact independently reviewed for CONTEXT (source) + SPIRIT (ta... | CM-COVENANT-114-237-PROPAGATION,CM-TRANSLATION-CONTEXT-SPIRIT-REVIEW | not-implemented |
| 11.4.239 | Critical-invariant work-class Definition of Done mandate — money/safety/availability/integrity code MUST include failure-path scenarios as gates, n... | CM-COVENANT-114-239-PROPAGATION,CM-CRITICAL-INVARIANT-FAILURE-PATH-DOD | not-implemented |
| 11.4.240 | Producer ≠ Verifier scope separation: the actor that produces a change/artifact/verdict cannot be the one that gates it — least privilege over clev... | CM-COVENANT-114-240-PROPAGATION,CM-INDEPENDENCE-TIER-HONESTLY-RECORDED,CM-LEAST-PRIVILE... | not-implemented |
| 11.4.241 | Illegal-state-unrepresentability preference: types before API-shape before lint before property-test before runtime-assertion (research-derived, 20... | CM-COVENANT-114-241-PROPAGATION,CM-ILLEGAL-STATE-LADDER-PREFERENCE | not-implemented |
| 11.4.242 | Bisection-not-blame regression cause-finding + failure modes (research-derived, 2026-08-15) | CM-BISECTION-BEFORE-BLAME,CM-COVENANT-114-242-PROPAGATION,CM-DELTA-DEBUG-MINIMAL-CASE | not-implemented |
| 11.4.243 | Characterization / golden-master safety net for legacy code before behaviour-changing modification (research-derived, 2026-08-15) | CM-CHARACTERIZATION-BEFORE-LEGACY-MODIFICATION,CM-COVENANT-114-243-PROPAGATION | not-implemented |
| 11.4.244 | Cross-boundary contract tests + can-i-deploy gate (research-derived, 2026-08-15) | CM-CAN-I-DEPLOY-GATE-WIRED,CM-CONTRACT-TESTS-BOTH-SIDES,CM-COVENANT-114-244-PROPAGATION | not-implemented |
| 11.4.246 | Reproducible + hermetic builds + supply-chain integrity at SLSA Build Level 2 (operator decision, 2026-08-15) | CM-BUILD-HERMETICITY,CM-BUILD-REPRODUCIBILITY,CM-COVENANT-114-246-PROPAGATION,CM-SLSA-L... | not-implemented |
| 11.4.247 | Composite-output layer-move must move every layer (research-derived, 2026-08-15) | CM-COVENANT-114-247-PROPAGATION,CM-LAYER-MOVE-COMPLETENESS-CHECK | not-implemented |
| 11.4.249 | Producer ≠ oracle ≠ gate ≠ verifier + flight recorder (research-derived, 2026-08-15) | CM-COVENANT-114-249-PROPAGATION,CM-FLIGHT-RECORDER-CAPTURED,CM-ROLE-SEPARATION-DECLARED | not-implemented |
| 11.4.250 | Heuristic-tower signals a primitive defect: when N heuristic layers stack to compensate, the primitive is broken (research-derived, 2026-08-15) | CM-COVENANT-114-250-PROPAGATION,CM-HEURISTIC-TOWER-TRIGGERS-PRIMITIVE-DEBUG | not-implemented |
| 11.4.264 | Build once, promote ONE immutable content-addressed artifact through every environment; never rebuild per stage (research-derived, 2026-08-20) | CM-BUILD-ONCE-PROMOTE-DIGEST,CM-COVENANT-114-264-PROPAGATION,CM-DEPLOY-CONFIG-INJECTED-... | not-implemented |
| 11.4.265 | Progressive delivery: traffic-shifted rollout gated by automated analysis on SLO **and business** metrics, with automatic abort to stable (research... | CM-CANARY-ANALYSIS-INCLUDES-BUSINESS-METRIC,CM-COVENANT-114-265-PROPAGATION,CM-PROGRESS... | not-implemented |
| 11.4.267 | Shared attempt record + converge-on-evidence / escalate-on-stall: a failed approach is never silently retried, and a non-converging loop is itself ... | CM-ATTEMPT-RECORD-SHARED-AND-CONSULTED,CM-COVENANT-114-267-PROPAGATION,CM-STALL-BOUNDED... | not-implemented |
| 11.4.268 | Tamper-evident evidence chain + periodic anchor record: deletion, reordering, and tail-truncation of an accepted evidence record are DETECTED, not ... | CM-COVENANT-114-268-PROPAGATION,CM-EVIDENCE-CHAIN-ANCHOR-CATCHES-RECOMPUTE-AND-TRUNCATI... | not-implemented |
| 11.4.269 | Critic/consensus advisory-only ban AT THE EVIDENCE-ACCEPTANCE SEAM: an ungoverned confidence/consensus signal MAY inform but MUST NEVER substitute ... | CM-COVENANT-114-269-PROPAGATION,CM-CRITIC-CONSENSUS-ADVISORY-ONLY | not-implemented |
| 11.4.270 | Dependency-existence-verdict register: every proposed dependency carries a closed-set existence verdict {VERIFIED, AMBIGUOUS, UNVERIFIED} with cita... | CM-COVENANT-114-270-PROPAGATION,CM-DEPENDENCY-EXISTENCE-VERDICT-REGISTER | not-implemented |
| 11.4.273 | Measuring-instrument verification: a census that INFORMS a decision must be control-needled before its result is believed (research-derived, 2026-0... | CM-CENSUS-CONTROL-NEEDLED,CM-COVENANT-114-273-PROPAGATION | not-implemented |
| 11.4.276 | Review-round budget: every independently-reviewed work item converges within a declared budget of at most 7 rounds (5–7, consumer-declared), by fro... | CM-COVENANT-114-276-PROPAGATION,CM-FIX-GROUND-TRUTH-AND-CLASS-INVENTORY,CM-REVIEW-EXTEN... | not-implemented |
| 11.4.278 | Mandatory HelixQA UI QA with Vision eyes: every project with a UI on ANY platform or OS passes HelixQA full suites over all screens, flows, use cas... | CM-COVENANT-114-278-PROPAGATION,CM-HELIXQA-UI-SUITE-PER-PLATFORM,CM-HELIXQA-VISION-VALI... | not-implemented |
| 11.4.299 | Merged is not delivered until pushed: after every merge into `main`, in the project root and in every own-org submodule touched, the merged `main` ... | CM-UPSTREAM-PARITY-AFTER-MERGE | not-implemented |
| 11.4.300 | Workable items are mirrored to the Issues of every declared upstream, recursively and always in sync, as a default-OFF mechanism a project turns on... | CM-GITHUB-ISSUES-SYNC-EVIDENCE | not-implemented |
| 11.4.302 | Every spotted issue is fixed, never left behind: any issue, bug, defect, gap or broken test that any agent, human, gate, review or audit spots, ins... | CM-EVERY-SPOTTED-ISSUE-FIXED | not-implemented |

### (d) Enforced — 119 anchors

At least one non-propagation gate is IMPLEMENTED at a real seam. 116 of these rest on a gate with a
paired mutation test; the remaining 2 are listed in (b3)/(b4).

| anchor | mandate (anchor title) | gate(s) named | can it fail |
| --- | --- | --- | --- |
| 11.4.15 | Item-status tracking mandate | CM-CLOSURE | proven-mutation-pair |
| 11.4.16 | Item-type tracking mandate | CM-COVENANT-114-16-PROPAGATION,CM-DOCS-EXPORT-SYNC,CM-ITEM-TYPE-TRACKING | proven-mutation-pair |
| 11.4.19 | Fixed-document column-alignment mandate (User mandate, 2026-05-14) | CM-COVENANT-114-19-PROPAGATION,CM-FIXED-COLUMN-ALIGNMENT | proven-mutation-pair |
| 11.4.21 | Operator-blocked status + self-resolution exhaustion mandate (User mandate, 2026-05-14) | CM-COVENANT-114-21-PROPAGATION,CM-ITEM-OPERATOR-BLOCKED-DETAILS,CM-OPERATOR-BLOCKED-SEL... | proven-mutation-pair |
| 11.4.22 | Document-sync commit discipline (User mandate, 2026-05-14) | CM-COMMIT-DOCS-EXISTS | proven-mutation-pair |
| 11.4.23 | Visual-cue & grouping mandate for Issues docs (User mandate, 2026-05-14) | CM-DOC-COLOR-GROUPING-DISCIPLINE | proven-mutation-pair |
| 11.4.31 | Submodule-Dependency-Manifest Mandate (User mandate, 2026-05-15) | CM-DEPENDENCY-POINTER-PREFLIGHT-FAIL-CLOSED,CM-HELIX-DEPS-MANIFEST-PRESENT,CM-HUB-ENGIN... | proven-mutation-pair |
| 11.4.30 | .gitignore + No-Versioned-Build-Artifacts Mandate (User mandate, 2026-05-15) | CM-GITIGNORE-PRECOMMIT-AUDIT | proven-mutation-pair |
| 11.4.28 | Submodules-As-Equal-Codebase + Decoupling + Dependency-Layout Mandate (User mandate, 2026-05-15) | CM-HUB-ENGINE-NO-OWNORG-NESTING,CM-LLMCTL-SUBMODULE-NONRECURSIVE,CM-OWNED-SUBMODULE-DEC... | proven-mutation-pair |
| 11.4.33 | Type-aware closure-status vocabulary (User mandate, 2026-05-15) | CM-CLOSURE | proven-mutation-pair |
| 11.4.34 | Reopened-source attribution mandate (User mandate, 2026-05-15) | CM-ITEM-OPERATOR-BLOCKED-DETAILS,CM-ITEM-REOPENED-DETAILS | proven-mutation-pair |
| 11.4.35 | Canonical-root inheritance clarity (User mandate, 2026-05-15) | CM-CANONICAL-ROOT-CLARITY,CM-COVENANT-114-N-PROPAGATION | proven-mutation-pair |
| 11.4.36 | Mandatory install_upstreams on clone/add Mandate (User mandate, 2026-05-15) | CM-INSTALL-UPSTREAMS-ON-CLONE | proven-mutation-pair |
| 11.4.44 | Document Revision Header Mandate (User mandate, 2026-05-18) | CM-COVENANT-114-44-PROPAGATION,CM-DOC-REVISION-HEADER-PRESENT | proven-mutation-pair |
| 11.4.45 | Integration-Status-Doc Maintenance Mandate (User mandate, 2026-05-18) | CM-AF-INTEGRATION-STATUS-DOCS,CM-COVENANT-114-45-PROPAGATION,CM-NO-GUESSING-MANDATE | proven-mutation-pair |
| 11.4.47 | Firebase Data Review Mandate (User mandate, 2026-05-18) | CM-AF-FIREBASE-ISSUE-XREF,CM-AF-FIREBASE-REVIEW-CADENCE,CM-COVENANT-114-47-PROPAGATION | proven-mutation-pair |
| 11.4.53 | Fixed_Summary parity mandate (User mandate, 2026-05-18) | CM-COVENANT-114-51-PROPAGATION,CM-COVENANT-114-52-PROPAGATION,CM-COVENANT-114-53-PROPAG... | proven-mutation-pair |
| 11.4.55 | Reopens-history tracking + per-item Reopens.md doc (User mandate, 2026-05-19) | CM-COVENANT-114-55-PROPAGATION,CM-REOPENS-COL-IN-SUMMARIES,CM-REOPENS-DOC-EXISTS-WHEN-C... | proven-mutation-pair |
| 11.4.56 | Status_Summary parity + two-audience format (User mandate, 2026-05-19) | CM-COVENANT-114-56-PROPAGATION,CM-STATUS-SUMMARY-EXISTS-FOR-EVERY-STATUS,CM-STATUS-SUMM... | proven-mutation-pair |
| 11.4.57 | README.md doc-link section + revision metadata (User mandate, 2026-05-19) | CM-COVENANT-114-57-PROPAGATION,CM-README-DOC-LINK-FRESHNESS,CM-README-DOC-LINK-ROWS-COM... | proven-mutation-pair |
| 11.4.59 | README always-sync mandate (User mandate, 2026-05-19) | CM-README-EXPORT-SYNC | proven-mutation-pair |
| 11.4.60 | Documentation always-sync composite covenant (User mandate, 2026-05-19) | CM-CONTINUATION-DOC-INSYNC,CM-COVENANT-114-60-PROPAGATION,CM-DOC-REVISION-HEADER-PRESEN... | proven-mutation-pair |
| 11.4.61 | Mandatory Markdown metadata table + structured-doc ToC (User mandate, 2026-05-19) | CM-MD-METADATA-PRESENT,CM-MD-TOC-PARITY,CM-UNIVERSAL-MARKDOWN-EXPORT-SYNC | proven-mutation-pair |
| 11.4.63 | Workable-items procedure docs as single source of truth (User mandate, 2026-05-19) | CM-COVENANT-114-63-PROPAGATION,CM-PROCEDURES-DOCS-PRESENT | proven-mutation-pair |
| 11.4.65 | Universal Markdown export mandate (User mandate, 2026-05-19) | CM-COVENANT-114-65-PROPAGATION,CM-UNIVERSAL-MARKDOWN,CM-UNIVERSAL-MARKDOWN-EXPORT,CM-UN... | proven-mutation-pair |
| 11.4.67 | Shell-script target-shell-parseability mandate (User mandate, 2026-05-19) | CM-COVENANT-114-67-PROPAGATION,CM-SCRIPT-TARGET-SHELL-PARSEABLE,CM-SHELL-EXEC-REDIRECTI... | proven-mutation-pair |
| 11.4.75 | Mechanical Enforcement Without Exception (User mandate, 2026-05-20) | CM-CI-WORKFLOW-PRESENT,CM-COMMIT-ALL-SIBLING-CHECK,CM-COVENANT-114-75-PROPAGATION,CM-GI... | proven-mutation-pair |
| 11.4.78 | CodeGraph code-intelligence mandate (User mandate, 2026-05-20) | CM-CODEGRAPH-WIRED | proven-mutation-pair |
| 11.4.86 | Roster/corpus-backed Status-doc auto-sync mandate (User mandate, 2026-05-25) | CM-ISSUES-SUMMARY-SYNC | proven-mutation-pair |
| 11.4.90 | Obsolete status + per-item obsolescence audit mandate (User mandate, 2026-05-27) | CM-COVENANT-114-90-PROPAGATION,CM-ITEM-OBSOLETE-DETAILS,CM-OBSOLETE-COLORIZER-WIRED | proven-mutation-pair |
| 11.4.91 | Summary-doc clarity mandate (User mandate, 2026-05-27) | CM-SUMMARY-CLARITY-DESCRIPTIONS | proven-mutation-pair |
| 11.4.93 | SQLite-backed single-source-of-truth for workable items (User mandate, 2026-05-27) | CM-COVENANT-114-93-PROPAGATION,CM-WORKABLE-ITEMS-DB-PRESENT,CM-WORKABLE-ITEMS-MD-DB-IN-... | proven-mutation-pair |
| 11.4.95 | Workable-items SQLite DB is TRACKED in git, NEVER gitignored (User mandate, 2026-05-27) | CM-COVENANT-114-95-PROPAGATION,CM-WORKABLE-ITEMS-DB-TRACKED | proven-mutation-pair |
| 11.4.111 | Resolve-by-stable-name-not-by-enumeration-index mandate (research-derived, 2026-06-03) | CM-COVENANT-114-111-PROPAGATION,CM-RESOLVE-BY-NAME-NOT-INDEX | proven-mutation-pair |
| 11.4.113 | Absolute no-force-push + merge-onto-latest-main mandate (User mandate, 2026-06-03) | CM-COVENANT-114-113-PROPAGATION,CM-NO-FORCE-PUSH-ABSOLUTE | proven-mutation-pair |
| 11.4.115 | RED-baseline-on-the-broken-artifact + polarity-switch mandate (1.1.8-dev remediation, 2026-06-03) | CM-COVENANT-114-115-PROPAGATION,CM-EVIDENCE-RECORD-FIELD-SET-COMPLETE,CM-EVIDENCE-RECOR... | proven-mutation-pair |
| 11.4.120 | Fix-breaks-its-own-gate reconciliation mandate (1.1.8-dev remediation, 2026-06-03) | CM-COVENANT-114-120-PROPAGATION,CM-GATE-RECONCILED-NOT-FAKE-PASSED | proven-mutation-pair |
| 11.4.127 | Session-handoff resumption-prompt mandate (User mandate, 2026-06-06) | CM-COVENANT-114-127-PROPAGATION,CM-HANDOFF-RESUMPTION-PROMPT-PRESENT | proven-mutation-pair |
| 11.4.131 | Standing session-resumption file mandate (User mandate, 2026-06-07) | CM-COVENANT-114-131-PROPAGATION,CM-SESSION-RESUMPTION-FILE-PRESENT | proven-mutation-pair |
| 11.4.135 | Standing regression-guard suite + every-fixed-defect-gets-a-permanent-regression-test (User mandate, 2026-06-08) | CM-COVENANT-114-135-PROPAGATION,CM-REGRESSION-GUARD-REGISTERED,CM-REGRESSION-GUARD-SUIT... | proven-mutation-pair |
| 11.4.140 | Universal action-prefix system (`ACTION_NAME ::`) (User mandate, 2026-06-09) | CM-ACTION-PREFIX-SYSTEM,CM-COVENANT-114-140-PROPAGATION | proven-mutation-pair |
| 11.4.148 | Workable-item integrity (status+type+id) + comprehensive structured description + bidirectional external-tracker sync + BLOCKED unblock-choices man... | CM-BLOCKED-UNBLOCK-CHOICES,CM-COVENANT-114-148-PROPAGATION,CM-ITEM-COMPREHENSIVE-DESCRI... | proven-mutation-pair |
| 11.4.151 | Project-prefixed release-tag/version-naming mandate (User mandate, 2026-06-12) | CM-COVENANT-114-151-PROPAGATION,CM-RELEASE-PREFIX-NAMING,CM-RELEASE-TAG-CARRY | proven-mutation-pair |
| 11.4.156 | All CI/CD automation (GitHub Actions / GitLab pipelines / equivalents) MUST be disabled (User mandate, 2026-06-15) | CM-COVENANT-114-156-PROPAGATION,CM-NO-ACTIVE-CI | proven-mutation-pair |
| 11.4.157 | GEMINI.md maintained in lockstep with CLAUDE.md / AGENTS.md / QWEN.md (User mandate, 2026-06-15) | CM-COVENANT-114-157-PROPAGATION,CM-GEMINI-MD-LOCKSTEP | proven-mutation-pair |
| 11.4.162 | OpenDesign UI design system mandate (User mandate, 2026-06-21) | CM-COVENANT-114-162-PROPAGATION,CM-OPENDESIGN-UI-SYSTEM | proven-mutation-pair |
| 11.4.164 | Universal Constitution Auto-Propagation & Hook System (User mandate, 2026-06-21) | CM-CONSTITUTION-AUTO-PROPAGATION,CM-COVENANT-114-164-PROPAGATION | proven-mutation-pair |
| 11.4.168 | Exported-document independent content + textual + full-visual validation mandate (User mandate, 2026-06-23) | CM-COVENANT-114-168-PROPAGATION,CM-EXPORTED-DOC-VISUALLY-VALIDATED | proven-mutation-pair |
| 11.4.171 | Mandatory comprehensive human-readable workable-item descriptions (User mandate, 2026-06-29). | CM-COVENANT-114-171-PROPAGATION,CM-HUMAN-READABLE-DESCRIPTION | proven-mutation-pair |
| 11.4.174 | Shared-host process-ownership verification mandate (User mandate, 2026-06-29). | CM-COVENANT-114-174-PROPAGATION,CM-PROCESS-OWNERSHIP-VERIFIED | proven-mutation-pair |
| 11.4.176 | Conflict-free multi-track work-division + exactly-once claim registry + capability-aware deadlock-proof device-lock (User mandate, 2026-07-02). | CM-COVENANT-114-176-PROPAGATION,CM-DEVICE-LOCK-DEADLOCK-FREE,CM-LOGICAL-GROUP-COHESION,... | proven-mutation-pair |
| 11.4.180 | Commit/push (single-writer) wrappers MUST auto-reap provably-stale locks before acquiring (User mandate, 2026-07-04). | CM-COVENANT-114-180-PROPAGATION,CM-WRAPPER-STALE-LOCK-AUTO-REAP | proven-mutation-pair |
| 11.4.181 | Consistent controlled feature-branch naming: one feature/logic-group ⇒ exactly ONE canonical branch name across the main repo + all owned submodule... | CM-BRANCH-NAME-CONSISTENCY,CM-COVENANT-114-181-PROPAGATION | proven-mutation-pair |
| 11.4.182 | Track+branch work-stream identity label `(T<N>/<branch>)` on every agent/subagent/work-stream label and every operator-facing work-stream reference... | CM-COVENANT-114-182-PROPAGATION,CM-TRACK-BRANCH-LABEL | proven-mutation-pair |
| 11.4.186 | Anti-divergence enforcement: cross-document consistency is a mandatory-before-export/commit gate, never an after-the-fact audit (research-derived, ... | CM-COVENANT-114-186-PROPAGATION,CM-DOC-INTEGRITY-VALIDATION | proven-mutation-pair |
| 11.4.187 | Automatic multi-track ruler orchestration (User mandate, 2026-07-04; landed 2026-07-09). | CM-COVENANT-114-187-PROPAGATION,CM-MULTITRACK-AUTOINSTALL-WIRED,CM-MULTITRACK-BIND-ON-S... | proven-mutation-pair |
| 11.4.191 | Work-to-track/branch binding enforcement: a logic-group's work can NEVER be committed OR dispatched onto the wrong track/branch (research-derived, ... | CM-COVENANT-114-191-PROPAGATION,CM-WORK-TRACK-BINDING-ENFORCED,CM-WORK-TRACK-BINDING-HO... | proven-mutation-pair |
| 11.4.202 | Reporting directives: a report MUST auto-create a fully-populated, fully-synced workable item — never a prose acknowledgement (User mandate, 2026-0... | CM-COVENANT-114-202-PROPAGATION,CM-REPORTING-DIRECTIVES | proven-mutation-pair |
| 11.4.207 | Instant multi-stream resume engine: whole-fleet continuation state is a durable, content-addressed, atomically-committed snapshot resumed in O(chan... | CM-CONTINUUM-RESUME-ENGINE-PRESENT,CM-COVENANT-114-207-PROPAGATION | proven-mutation-pair |
| 11.4.208 | Operator-request-history document: every project maintains a project-local, always-in-sync ledger of every operator request/prompt (content + times... | CM-COVENANT-114-208-PROPAGATION,CM-REQUEST-HISTORY-DOC-PRESENT | proven-mutation-pair |
| 11.4.210 | Zero-loss request/prompt intake: every operator request MUST be mechanically captured, tracked, and processed — never skipped, ignored, avoided, or... | CM-COVENANT-114-210-PROPAGATION,CM-REQUEST-CAPTURE-HOOK-WIRED | proven-mutation-pair |
| 11.4.212 | Main README is the canonical starting-point / entry point for ALL project documentation — no doc may be an orphan unreachable from README (User man... | CM-COVENANT-114-212-PROPAGATION,CM-README-DOC-ENTRYPOINT-COMPLETE | proven-mutation-pair |
| 11.4.213 | FEATURE research-scheduling directive: recognized via all §11.4.140 forms, SCHEDULES (never synchronously executes) a deep, enterprise-grade resear... | CM-COVENANT-114-213-PROPAGATION,CM-FEATURE-DIRECTIVE | proven-mutation-pair |
| 11.4.215 | A doc that BINDS work MUST live, tracked, in the repository where that work happens (research-derived, 2026-07-17) | CM-BINDING-DOC-IN-REPO,CM-COVENANT-114-215-PROPAGATION | proven-mutation-pair |
| 11.4.223 | Provenance-marker discipline for design documentation + central open-item registry in the area index (User mandate, 2026-07-22) | CM-COVENANT-114-223-PROPAGATION,CM-DESIGN-DOC-PROVENANCE-MARKERS | proven-mutation-pair |
| 11.4.224 | Test-first (TDD) for ALL work, not only fixes + a minimum code-coverage floor that is NECESSARY-never-sufficient (User mandate, 2026-07-22) | CM-COVENANT-114-224-PROPAGATION,CM-COVERAGE-FLOOR,CM-TEST-FIRST-ALL-WORK | proven-mutation-pair |
| 11.4.227 | Governance-corpus self-custody: the rule corpus is bound by the same custody it imposes — every named gate is implemented-or-registered-deferral un... | CM-ANCHOR-BLOCK-INTEGRITY,CM-COVENANT-114-227-PROPAGATION,CM-GATE-LEDGER-RATCHET | mixed:invalid-mutation-pair+proven-mutation-pair |
| 11.4.228 | Cross-agent extension lifecycle mandate: per-platform compatibility declaration, source tracking, per-extension documentation with compatibility ma... | CM-CONSTITUTION-EXTENSIONS-AUTO-WIRED,CM-COVENANT-114-228-PROPAGATION,CM-EXTENSION-CATA... | proven-mutation-pair |
| 11.4.230 | Parallelized-pipeline methodology: build↔validate overlap + affected-stages-only re-run + parallel multi-device testing/recording + fan-out-subagen... | CM-CANONICAL-MIRROR-BODY-LOCKSTEP,CM-COVENANT-114-230-PROPAGATION,CM-DELIVERY-HARDENING... | proven-mutation-pair |
| 11.4.232 | Anti-mess long-op orchestration: every long-op is registered, single-owned-per-purpose, liveness-PROVEN, handed-off-on-stop, safely-reaped, consist... | CM-AGENT-TYPE-LABEL,CM-COVENANT-114-182-PROPAGATION,CM-COVENANT-114-232-PROPAGATION,CM-... | proven-mutation-pair |
| 11.4.233 | Standing anti-mess control plane: a level-triggered, idempotent, invariant-catalogue reconciliation loop over the WHOLE persistent System state, or... | CM-ANTIMESS-CONTROL-DATA-PLANE-SPLIT,CM-ANTIMESS-INVARIANT-CATALOGUE,CM-ANTIMESS-LEVEL-... | proven-mutation-pair |
| 11.4.234 | Dedicated hook-validation script: hook checks run as an explicit stage of a dedicated commit/push script, and the commit/push mechanism is ALWAYS u... | CM-COMMIT-PUSH-ALWAYS-UNBLOCKED,CM-COVENANT-114-234-PROPAGATION,CM-DEDICATED-HOOK-VALID... | proven-mutation-pair |
| 11.4.235 | Build-and-deploy the moment source fixes are proven-correct (test-side hardening is a parallel stage, never a build gate) + post-deploy version inc... | CM-BUILD-ON-SOURCE-PROVEN-NOT-TEST-SIDE,CM-COVENANT-114-235-PROPAGATION,CM-GROUP-DEPLOY... | proven-mutation-pair |
| 11.4.236 | QA-deploy-readiness gate: no manual-QA hand-off until the mandated validation produced a candidate-fingerprinted PASS verdict; a blocker MUST bind ... | CM-COVENANT-114-236-PROPAGATION,CM-QA-DEPLOY-READINESS-GATE | unproven-no-mutation-test |
| 11.4.238 | Automated QA must be the DISCOVERER: manual QA finds nothing new, and anything it finds is a coverage escape (User mandate, 2026-08-08) | CM-COVENANT-114-238-PROPAGATION,CM-DISCOVERY-CHANNEL-RECORD-COMPLETE,CM-ESCAPE-RATCHET-... | proven-mutation-pair |
| 11.4.245 | Oracle-problem-first test authoring: identify the oracle BEFORE authoring the test (research-derived, 2026-08-15) | CM-COVENANT-114-245-PROPAGATION,CM-ORACLE-STRATEGY-NAMED-AND-INDEPENDENT | proven-mutation-pair |
| 11.4.248 | Flaky-test quarantine + protected-regression-spec gate via `[PROTECTED-SPEC: ATM-NNN]` tag + CODEOWNERS required reviewer (operator decision, 2026-... | CM-COVENANT-114-248-PROPAGATION,CM-FLAKY-TEST-QUARANTINE-WIRED,CM-PROTECTED-REGRESSION-... | proven-mutation-pair |
| 11.4.251 | Byte-identical-fork prohibition + role-as-data-pack (research-derived, 2026-08-15) | CM-COVENANT-114-251-PROPAGATION,CM-NO-BYTE-IDENTICAL-FORK | proven-mutation-pair |
| 11.4.252 | Fail-closed-on-dangerous-combination for mutating / credential surfaces (research-derived, 2026-08-15) | CM-COVENANT-114-252-PROPAGATION,CM-DANGEROUS-COMBINATION-FAIL-CLOSED | proven-mutation-pair |
| 11.4.253 | Idempotency under retry + DB-level durable uniqueness guard (research-derived, 2026-08-15) | CM-COVENANT-114-253-PROPAGATION,CM-IDEMPOTENCY-CHAOS-VERIFIED,CM-IDEMPOTENCY-DB-LEVEL-U... | proven-mutation-pair |
| 11.4.254 | Boot-time invariant assertion + capability matrix (research-derived, 2026-08-15) | CM-BOOT-TIME-INVARIANT-ASSERTED,CM-CAPABILITY-MATRIX-PRESENT-AND-IN-SYNC,CM-COVENANT-11... | proven-mutation-pair |
| 11.4.255 | Mandatory HelixTranslate canonical translation pipeline (User mandate, 2026-06-25) | CM-COVENANT-114-255-PROPAGATION,CM-MANDATORY-HELIXTRANSLATE-PIPELINE | proven-mutation-pair |
| 11.4.256 | Mandatory independent per-language translation review (User mandate, 2026-06-25) | CM-COVENANT-114-256-PROPAGATION,CM-MANDATORY-TRANSLATION-REVIEW | proven-mutation-pair |
| 11.4.257 | Comprehensive user-manual + guide + FAQ coverage: every component / service / feature / user-visible workflow ships an operator-usable manual, task... | CM-COVENANT-114-257-PROPAGATION,CM-FAQ-FROM-REAL-QUESTIONS,CM-GUIDE-PER-USER-WORKFLOW,C... | proven-mutation-pair |
| 11.4.258 | Architectural + data-flow + state-machine + sequence-diagram coverage: every project ships accurate, exported, machine-derivable-or-honestly-author... | CM-ARCHITECTURE-DIAGRAM-PRESENT-ACCURATE,CM-COVENANT-114-258-PROPAGATION,CM-DATAFLOW-DI... | proven-mutation-pair |
| 11.4.259 | README quality-status badge row: at the top of every project README, a comprehensive row of quality badges with a closed green→amber→red vocabulary... | CM-BADGE-CLOSED-COLOR-VOCABULARY,CM-BADGE-MACHINE-DERIVED-SOURCE,CM-BADGE-SELF-VALIDATE... | proven-mutation-pair |
| 11.4.260 | Cutting-edge enterprise quality + production-deployment readiness: every work product is built for production deployment, maximal stability, zero n... | CM-CORRELATION-ID-THREADED-ACROSS-BOUNDARIES,CM-COVENANT-114-260-PROPAGATION,CM-CRASH-F... | proven-mutation-pair |
| 11.4.261 | Zero-shortcomings / zero-gaps / zero-weak-spots / zero-danger-zones invariant with a mechanical audit ratchet: at all times the project holds exact... | CM-COVENANT-114-261-PROPAGATION,CM-EVERY-FINDING-CLOSED-OR-TRACKED,CM-ZERO-FINDINGS-AUD... | proven-mutation-pair |
| 11.4.262 | Machine-created evidence at every gate: every claim of "works" / "passes" / "verified" cites a captured, machine-derived, machine-verifiable eviden... | CM-COVENANT-114-262-PROPAGATION,CM-EVIDENCE-ANALYZER-SELF-VALIDATED,CM-EVIDENCE-LAYER-M... | proven-mutation-pair |
| 11.4.263 | Process-group signal-safety mandate: NEVER signal pgid ≤ 1, NEVER trust a mock-derived pid/pgid — validate as int > 1 before every `killpg` / `kill... | CM-COVENANT-114-263-PROPAGATION,CM-KILLPG-PGID-GUARD,CM-TEST-MOCK-PID-EXPLICIT-INT | proven-mutation-pair |
| 11.4.266 | Claim-vs-reality ledger: every ADVERTISED capability is a row, typed from the closed bluff-type vocabulary, and a capability with no passing challe... | CM-CLAIM-REALITY-LEDGER-COMPLETE,CM-COVENANT-114-266-PROPAGATION,CM-LEDGER-ROW-TYPED-FR... | proven-mutation-pair |
| 11.4.271 | Waiver mechanism: the strict FORMALIZATION of allow-with-tracked-debt (unifying §11.4.234(D)'s recorded-deferral, §11.4.236(4)'s explicit-operator-... | CM-COVENANT-114-271-PROPAGATION,CM-WAIVER-ROSTERED-EXPIRY-TRACKED | skip-when-unbound |
| 11.4.272 | Dynamic, on-demand skill/extension activation: the active capability surface is the MINIMUM needed now, everything else stays DISCOVERABLE and one ... | CM-COVENANT-114-272-PROPAGATION,CM-SKILL-ACTIVATION-FAIL-SAFE,CM-SKILL-PRUNE-PRESERVES-... | proven-mutation-pair |
| 11.4.274 | Mechanical work belongs in a script, not in an agent's context: extract it, test it, and re-scan for it on a cadence (User mandate, 2026-09-08) | CM-COVENANT-114-274-PROPAGATION,CM-EXTRACTED-TOOL-DOCUMENTED-AND-TESTED,CM-MECHANICAL-W... | proven-mutation-pair |
| 11.4.275 | Semantic (Lumen) index + indexing-efficiency gate + universal agent/subagent accessibility: every indexed space reaches every agent and subagent, i... | CM-CODE-INDEX-AGENT-ACCESSIBLE,CM-CODE-INDEX-BENCH,CM-CODE-INDEX-COMPLETE-BEFORE-READY,... | proven-mutation-pair |
| 11.4.277 | llmctl model validation gate: every model run through llmctl (Vision included) by a project or any of its components / services / submodules (recur... | CM-COVENANT-114-277-PROPAGATION,CM-HUB-ENGINE-NO-OWNORG-NESTING,CM-LLMCTL-ONLY-ACQUISIT... | proven-mutation-pair |
| 11.4.279 | Decision-model detection-first mandate (User mandate, 2026-10-07) | CM-COVENANT-114-279-PROPAGATION,CM-JEV-DETECTION | proven-mutation-pair |
| 11.4.280 | Per-agent decision-layer installation mandate (User mandate, 2026-10-07) | CM-COVENANT-114-280-PROPAGATION,CM-JEV-WIRING | proven-mutation-pair |
| 11.4.281 | Bootstrap wizard and post-update auto-trigger (User mandate, 2026-10-07) | CM-COVENANT-114-281-PROPAGATION,CM-JEV-BOOTSTRAP-IDEMPOTENT | proven-mutation-pair |
| 11.4.282 | Maximal decision-instance utilization (User mandate, 2026-10-07) | CM-COVENANT-114-282-PROPAGATION,CM-JEV-DETECTION | proven-mutation-pair |
| 11.4.283 | Decision-layer token-reduction proof (User mandate, 2026-10-07) | CM-COVENANT-114-283-PROPAGATION,CM-JEV-TOKEN-REDUCTION | proven-mutation-pair |
| 11.4.284 | Decision layer as pre-ladder routing stage (amends §11.4.231) (User mandate, 2026-10-07) | CM-COVENANT-114-284-PROPAGATION,CM-JEV-WIRING | proven-mutation-pair |
| 11.4.285 | Traditional-LLM auto-tuning of decision thresholds (User mandate, 2026-10-07) | CM-COVENANT-114-285-PROPAGATION,CM-JEV-WIRING | proven-mutation-pair |
| 11.4.286 | Decision-layer dependency submodules (User mandate, 2026-10-07) | CM-COVENANT-114-286-PROPAGATION,CM-JEV-DETECTION | proven-mutation-pair |
| 11.4.287 | Destructive-path safeguard: no agent, script, hook, test or subagent may recursively delete, re-permission or sync-delete the filesystem root, a sy... | CM-COVENANT-114-287-PROPAGATION,CM-GUARD-CLASS-P-NOT-OVERRIDABLE,CM-GUARD-DEEP-DOTDOT-A... | proven-mutation-pair |
| 11.4.288 | All work on `main`, recursively: every current and future change in the project root and in every own-org submodule and constitution hub engine it ... | CM-ALL-WORK-ON-MAIN,CM-BRANCH-TAXONOMY-CLASS,CM-COVENANT-114-288-PROPAGATION,CM-FEATURE... | proven-mutation-pair |
| 11.4.289 | No stubs, mocks or fixture servers as evidence: all testing, validation and verification of produced results is LIVE and deterministic (real artifa... | CM-COVENANT-114-289-PROPAGATION,CM-FIXTURE-SERVER-CLASSIFIED-UNIT,CM-LIVE-DEPENDENCY-AB... | proven-mutation-pair |
| 11.4.290 | Optimistic done with parallel background verification: PROVISIONAL-DONE vs VERIFIED-DONE, automatic non-silent reopen, honest release labelling (Us... | CM-COVENANT-114-290-PROPAGATION,CM-PROVISIONAL-DONE-ANCHOR-WIRED | proven-mutation-pair |
| 11.4.291 | Capacity-aware decision-model placement: a local decision model runs only when the host's LIVE load leaves room for it; otherwise decision traffic ... | CM-CONSTITUTION-NEVER-ENABLES-LLMCTL,CM-COVENANT-114-291-PROPAGATION,CM-DECISION-FALLBA... | proven-mutation-pair |
| 11.4.292 | Reproduce first: every issue being fixed is REPRODUCED LIVE before any cause hypothesis is acted on or any fix is written; the reproduction is a re... | CM-COVENANT-114-292-PROPAGATION,CM-REPRO-FIRST-ANCHOR-WIRED,CM-REPRODUCTION-RECORD-BEFO... | proven-mutation-pair |
| 11.4.293 | Scope discipline and image no-worse proof: all work serves the main Roadmap's workable items and stays inside the codebase context of the issue it ... | CM-COMMIT-NAMES-ROADMAP-ITEM,CM-COVENANT-114-293-PROPAGATION,CM-IMAGE-NO-WORSE-PROVEN,C... | proven-mutation-pair |
| 11.4.294 | Reproduction and investigation states are workable-item fields: every defect item carries a reproduction state and an investigation state from clos... | CM-COVENANT-114-294-PROPAGATION,CM-STATE-FIELDS-ANCHOR-WIRED,CM-STATE-FIELDS-LIFECYCLE,... | proven-mutation-pair |
| 11.4.295 | Substitute app, same verdict: when a content API is geo-restricted the refusal is recorded as GEO_RESTRICTED and the SAME test runs with a substitu... | CM-COVENANT-114-295-PROPAGATION,CM-GEO-SUBSTITUTE-ANCHOR-WIRED,CM-GEO-SUBSTITUTE-SAME-V... | proven-mutation-pair |
| 11.4.296 | GitHub Issues are a source of workable items: the issues assigned to a declared account are imported on a declared interval, one tracker item per i... | CM-COVENANT-114-296-PROPAGATION,CM-GITHUB-ISSUES-SOURCE-ANCHOR-WIRED,CM-GITHUB-ISSUES-S... | proven-mutation-pair |
| 11.4.297 | Pull-request delivery: a project that declares it by a recorded operator decision delivers each task on one task branch with one pull request per t... | CM-COVENANT-114-297-PROPAGATION,CM-PR-DELIVERY-ACCOUNT-NAME-FREE,CM-PR-DELIVERY-ANCHOR-... | proven-mutation-pair |
| 11.4.298 | Release gate per product: a deployable build is deployed or tagged only after a full, deterministic LIVE run of every existing test on connected ta... | CM-COVENANT-114-298-PROPAGATION,CM-IMAGE-NO-WORSE-PROVEN,CM-RELEASE-GATE-ANCHOR-WIRED,C... | proven-mutation-pair |
| 11.4.301 | Cost-tier default-deny: a pay-as-you-go provider alias defaults to its CHEAP model tier, and an expensive tier is reachable ONLY through an explici... | CM-COVENANT-114-301-PROPAGATION,CM-PAYG-DEFAULT-CHEAP-TIER | proven-mutation-pair |
| 11.4.304 | Pi's working spinner is a known CPU sink that makes long sessions appear STUCK; the remedy is a declared Pi extension and every host running Pi for... | CM-COVENANT-114-304-PROPAGATION,CM-PI-REQUIRED-EXTENSIONS-PRESENT | proven-mutation-pair |
| 11.4.303 | Sensitive data lives only in a PRIVATE nested git submodule: every key, token, credential, certificate, personal record and sensitive configuration... | CM-COVENANT-114-303-PROPAGATION,CM-GITIGNORE-PRECOMMIT-AUDIT,CM-PRIVATE-SUBMODULE-VISIB... | proven-mutation-pair |

## 3. Systemic findings beyond the per-anchor table

### 3.1 The named-gate ledger is currently RED, and its own count is not the whole debt

`bash scripts/gates/cm_gate_ledger_ratchet.sh` -> `LEDGER: unimplemented=13 baseline=0 fails=1`, exit
non-zero. Thirteen named gates have neither an implementation nor a registered deferral:

- `CM-CODEGRAPH-WRITER-EXCLUSIVE`
- `CM-COVENANT-114-163`
- `CM-COVENANT-114-177`
- `CM-COVENANT-114-214`
- `CM-COVENANT-114-216`
- `CM-COVENANT-114-230`
- `CM-COVENANT-114-239`
- `CM-COVENANT-114-254`
- `CM-COVENANT-114-257`
- `CM-COVENANT-114-262`
- `CM-DEPENDENCY-EXISTENCE-VERDICT-REGISTER`
- `CM-REOPENS-DOC-REVISION-HEADER`
- `CM-SCRIPT-DOCS-SYNC`

Nine of those thirteen are `CM-COVENANT-114-*-PROPAGATION` wrappers, i.e. the §11.4.227(B)
block-integrity family for §11.4.163, .177, .214, .216, .230, .239, .254, .257 and .262 is missing
entirely, so nobody checks that those nine anchors exist exactly once, identically, across the
governance carriers. `CM-SCRIPT-DOCS-SYNC` (§11.4.18) and `CM-REOPENS-DOC-REVISION-HEADER` (§11.4.55)
are absent too, and `CM-DEPENDENCY-EXISTENCE-VERDICT-REGISTER` (§11.4.270) has no seam.

### 3.2 A gate shipped with a RED mutation pair (measured, not inferred)

`bash scripts/gates/cm_anchor_block_integrity.sh` -> PASS (rc 0). Its paired
`cm_anchor_block_integrity_mutation_test.sh` -> `SUMMARY pass=11 fail=1`, `MUTATION PAIR INVALID`,
rc 1: mutant `GM4_registry_form_check_disabled` is caught, but the case reports
`exit 2, expected 0` with `guard lib missing: fail closed`. The gate's fail-capability proof is red on a
clean tree, which is the §11.4.115(F) unvalidated-instrumentation condition for that mutation arm.

### 3.3 `anchor_seam_coverage.tsv` is stale relative to the corpus

The seam-coverage map that exists precisely to catch no-gate anchors holds 20 rows; the corpus now has
28 no-gate anchors. Not covered by the map at all: §11.4.3, .5, .6, .10, .12, .26, .84, .85, .100 —
including §11.4.6 (no-guessing), §11.4.5 (captured evidence) and §11.4.10 (credentials), which are
three of the corpus's most load-bearing mandates. They are outside both instruments: the named-gate
ledger cannot see them (no token) and the coverage map does not list them.

### 3.4 Deferral quality: two buckets carry the bulk

`OWED-GATE-191` (137 propagation gates with no generated wrapper) and `OWED-GATE-192` (266 named gates
with no executable seam) together carry 302 of the 420 deferred gate rows. Both are documented honestly
in `docs/owed_gate_implementations.md`, and both are still a statement that the mechanism does not
exist — the anchor text is the only artefact.

## 4. Honest boundary (§11.4.6)

- **`ENFORCED` means a seam exists and is credited IMPLEMENTED — not that it enforces the WHOLE anchor.**
  Several anchors name a dozen gates; one implemented gate puts the anchor in (d). The per-anchor gate
  list in the TSV is what a reviewer must read before treating an anchor as covered.
- **`proven-mutation-pair` means the paired mutation test FILE exists**, plus the two live spot-runs
  recorded above (one green pair, one red pair). The other 115 pairs were not executed in this pass;
  "the file exists" is weaker evidence than "the mutant was observed to FAIL the gate".
- **Propagation gates prove text presence, not enforcement.** Counting them as coverage would be the
  exact bluff §11.4.227 was written against, so they are excluded from the `ENFORCED` test.
- **This report does not fix anything.** It is the Phase-1 discovery input for the v77 mission.

