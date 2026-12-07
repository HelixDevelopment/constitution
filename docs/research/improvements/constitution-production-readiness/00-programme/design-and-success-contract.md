# Helix Constitution Production-Readiness Design and Success Contract

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:42:31Z |
| Status | active-design |
| Status summary | Defines the programme's outcomes, constraints, measurable targets, and evidence contract. |
| Authority | Programme design, not a production rule or a claim that hardening has shipped. |
| Scope | Research, remediation planning, implementation governance, independent evaluation, and release acceptance. |
| Issues | External health/security scores have no reproducible baseline; adoption remains unproven. |

## Intent

Turn Helix Constitution from a powerful but difficult-to-adopt governance repository into a safe, verifiable, progressively adoptable engineering standard. The target is not a favorable article or badge. The target is that independent evaluators can reproduce strong evidence and therefore give the strongest justified answer to the original question: whether the technology is worth incorporating into an AI project.

## Product definition

Helix Constitution is a governance and verification system for AI coding agents working on repositories. It is not, by virtue of this programme, a runtime guardrail, RAG framework, model evaluator, observability stack, or agent-orchestration framework for an AI application. Documentation and marketing must preserve that distinction.

The improved product has four layers:

1. **A minimal core** that a small project can inspect and adopt without hooks, nested dependencies, or background services.
2. **Capability packs** for testing, security, release, documentation, multi-agent orchestration, and decision routing, each independently versioned and verified.
3. **A trust and evidence plane** that authenticates what was installed, records what ran, and lets consumers reproduce verdicts.
4. **A community and compatibility plane** that makes governance, support, upgrades, migration, and external contribution routine.

## Goals

- Eliminate every substantiated reviewer concern or carry it as an explicit, owned, unexpired risk with a remediation path.
- Make clean installation, uninstall, upgrade, rollback, and selective adoption deterministic and independently verified.
- Achieve the strongest honest results on named public engineering-health measurements.
- Preserve and independently validate anti-bluff behavior and token efficiency.
- Reduce cognitive, operational, dependency, and host-side-effect costs per adopted capability.
- Create a contributor and maintainer system that does not depend on one person.
- Produce implementation-ready phases, tasks, tests, templates, diagrams, and machine-readable records for parallel teams.

## Non-goals

- No attempt to manufacture stars, forks, watchers, testimonials, reviews, or adoption claims.
- No deletion of `UNCONFIRMED` markers without closing evidence.
- No weakening of existing anti-bluff, host-safety, credential, or data-safety requirements to improve convenience or speed.
- No promise that all projects need all features or that a green badge proves correctness.
- No production implementation is implied by this research package.
- No goal of incorporating the project into thousands of repositories by a fixed date; adoption follows demonstrated value.

## Anti-goals and failure conditions

The programme fails even if every scanner is green when:

- an installer or update executes unauthenticated or surprising code;
- a consumer cannot adopt the core without unrelated host changes;
- an evaluation suppresses failing cases, uses only self-authored tests, or hides an instrument failure;
- metadata or badges diverge from the artifact they describe;
- a release contains known unmitigated critical or high findings;
- tasks cannot be executed without asking the programme authors for missing decisions;
- the original-question evaluation is steered toward a positive answer;
- documentation volume is inflated without adding operational coverage.

## Measurable target contract

Targets are release gates, not current-state claims. `N/A` requires a documented applicability decision and an independent reviewer; it never means silent omission.

| Area | Target | Evidence and anti-gaming control |
| --- | --- | --- |
| GitHub community profile | 100% on the canonical GitHub repository | API read-back plus a fixture showing the checker detects a removed required file. |
| OpenSSF Scorecard | 10/10 for every applicable check; each exception documented | Pinned scanner version, raw JSON per check, configuration, and an explicit check-by-check applicability review. |
| OpenSSF Best Practices | Passing first, then Silver, then Gold when its multi-party requirements are genuinely met | Public project record and independent audit of justifications; no premature Gold claim. |
| SLSA | Build L2 for the first signed release pipeline; Build L3 for the production-hardening release | Verify provenance on the exact release artifact and test an artifact with the wrong source identity fails. |
| Release integrity | 100% release artifacts signed, content-addressed, SBOM-attached, and provenance-attested | Clean-host verification, wrong-digest and wrong-signer negative controls. |
| Dependency integrity | 100% build/release dependencies pinned; automated update path enabled | Manifest diff plus an unpinned-dependency mutation. |
| Vulnerability management | Zero unresolved critical/high findings; medium findings owned within declared SLA | OSV and dependency/container scans with raw reports and VEX where justified. |
| CI least privilege | Read-only by default; write scopes job-local and justified | Workflow lint and an over-privileged fixture. |
| Installer | 100% declared OS/package-manager/network/profile matrix passes three consecutive times | Real clean clones and real mirrors, machine logs, no PATH-shimmed substitutes outside gate-logic tests. |
| Host safety | Zero writes outside the declared scope for each installation profile | Before/after filesystem and process census; unexpected write mutation. |
| Test breadth | Unit, integration, E2E, installer, upgrade, rollback, security, performance, chaos/stress, UI where applicable | Coverage ledger maps each capability and profile to every applicable class. |
| Code coverage | At least 85% on the measured first-party executable corpus, with an approved exclusion list | Real instrument output; line coverage is not used as proof of correctness. |
| Mutation discipline | Every gate has a paired mutation; every remediation test has a failing-first or equivalent proof | Independent reviewer-authored mutations also fail. |
| Determinism | Three identical green runs per normal gate; ten for cycle-validation suites | Same source/artifact/topology hashes; any divergence fails. |
| Fresh-clone independence | At least one independent clean-host sign-off per release candidate | Fresh identity and host, immutable evidence bundle, no producer-authored verdict. |
| Progressive correctness | 100% on declared golden queries; every wrong class disclosed | Frozen and held-out corpora, per-query results, wrong-answer list. |
| Token efficiency | Statistically significant reduction with no correctness loss on the declared benchmark | Provider `usage`, cold/warm arms, identical prompts/settings, multiple models and hosts. |
| Performance | No p95 regression above 5% for install, gate suite, search, and load operations unless a reviewed exception exists | Baseline/candidate paired runs, p50/p95/p99, CPU/RSS/IO, multiple repetitions. |
| Documentation consistency | Zero stale machine-derivable facts | Generated values and mutation-tested freshness gate covering narrative as well as badges. |
| Original-question evaluation | Strongest justified score on the declared rubric, with no unresolved blocking findings | At least three fresh independent reviewers, raw reports, and a planted-defect negative control. |
| Adoption | At least three external pilots complete the defined onboarding and verification journey | Pilot artifacts, time-to-first-value, support burden, and unedited outcomes; stars are not a KPI. |

## Evidence contract

Every PASS must identify:

- requirement and task IDs;
- producer and independent verifier;
- exact command and working directory;
- source commit and artifact digest;
- target environment and topology;
- tool name, version, configuration, and invocation;
- machine-written result, timestamp, and evidence SHA-256;
- positive control proving the instrument can see the condition;
- negative control or mutation proving it rejects the defect;
- repeated-run determinism result;
- limitations, skipped topology, and unresolved findings.

`UNCONFIRMED`, `SKIP`, `BLIND`, `INCONCLUSIVE`, and `NOT_APPLICABLE` are distinct states and never count as PASS. A skipped check lists the owed live run and tracked task. No narrative-only PASS is accepted.

## Programme constraints

- Existing work outside `docs/research/improvements/constitution-production-readiness/` is not modified by this research deliverable.
- Implementation must be test-first and reviewed independently, with small, individually testable increments.
- Consumer opt-in is explicit for hooks, background services, global/user-level configuration, external network calls, and decision routing.
- The default installation is pinned, minimal, inspectable, and free of automatic fetched-code execution.
- Existing consumers receive a migration and rollback path; no flag day.
- Generated content is derived from declared data rather than maintained as contradictory hand-written copies.

## Documentation strategy

The package is organized as an executable programme, not a pile of essays. Narrative volumes explain decisions; YAML/JSON/SQL artifacts enumerate requirements, tasks, controls, evidence, risks, and evaluation records; Mermaid diagrams expose architecture and sequencing; templates provide the actual community and verification starting points.

Depth is measured by requirement coverage, executable acceptance criteria, and independent review, not by padded page counts. Repetition is replaced by linked canonical records. This is a deliberate anti-slop constraint: a smaller number of decisive, testable statements is more useful to implementers than generated prose.

## Deliverable map

1. Current-state baseline and reviewer adjudication.
2. Authoritative external-research digest.
3. Gap, weakness, and danger-zone register.
4. Target architecture and trust model.
5. Adoption profiles, migration, and compatibility plan.
6. Security and software-supply-chain plan.
7. Deterministic testing and independent-verification strategy.
8. Performance and token-efficiency plan.
9. Community, governance, release, and adoption plan.
10. Phased implementation plan and fine-grained backlog.
11. Risk register, evaluation rubric, and release-acceptance protocol.
12. Root swarm kickoff prompt and execution guide.
13. Schemas, templates, diagrams, and machine-readable baseline/control records.

## Review focus

The following must be challenged explicitly during independent review:

- a profile marked minimal that still writes to user-level configuration or pulls nested dependencies;
- a high score obtained by excluding first-party code or declaring a relevant check inapplicable;
- a token-saving result caused by cache differences rather than the progressive mechanism;
- a green installer test that used a fixture server where a real mirror was required;
- a favorable original-question response produced by a reviewer that saw the desired conclusion.

## Definition of ready for implementers

The research package is ready only when its documents form a closed traceability graph: every reviewer concern and discovered gap maps to a requirement; every requirement maps to a task and test; every task maps to a phase, owner role, dependencies, and evidence; the root prompt points to all of them; schemas parse; links resolve; diagrams render; and independent reviewers find no unresolved blocking ambiguity.

Readiness of the documentation does not mean readiness of the production repository. The latter is earned only by executing the programme and passing its release-acceptance protocol.
