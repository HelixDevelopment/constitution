# PLAN — Helix Terminator to production (placeholders CON-PENDING-*; PR mode; test-first §11.4.224; evidence = machine verdict JSON + sha256 + target fingerprint per §11.4.262/.289)

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Phase 0 (parallel, no operator needed)
- CON-PENDING-T-001 re-measure: go build/vet/test all 25 services (host, nice), coverage per service (go test -cover), Flutter analyze/test; write baseline ledger. Evidence: logs+sha256.
- T-002 inventory 78 branches: unique-commit counts (git rev-list), open PRs; merge via PRs / retire (§11.4.288, §11.4.302(E) instrument).
- T-003 bump constitution to canon main via PR; run post_update_hook, deps manifest gate (§11.4.31), propagation gates; record PR-mode config (§11.4.297) after operator decision.
- T-004 migrate trackers: import 59 open spec tasks + review findings + completion report items into workable_items.db (no requirement loss), mint real ids, fix CON-PENDING-TERMINATOR-DEPENDABOT.
Phase 1 security P0 (stream A)
- T-010 HEL-001: RED test per validator (refresh token rejected) on real service; fix fleet-wide; GREEN pair; cross-tenant authz fix (fix/hel-crosstenant-authz), auth fail-closed. Review Opus-xhigh §11.4.209.
- T-011 secrets: PRIVATE nested submodule (§11.4.303), visibility read-back, key encryption; remove placeholders.
Phase 2 functional completion (stream B, per-service parallel, test-first)
- T-020..T-025 tasks T011-T015+ of spec: users/me, vault items/share, host connect, terminal WS, session share; remove gateway 501s or document honest 501 with claim-vs-reality ledger (§11.4.266).
- Real persistence/migrations/protos (buf lint/breaking), idempotency (§11.4.253), fail-closed (§11.4.252), boot invariants+capability matrix (§11.4.254).
Phase 3 infra (stream C): Helm/K8s/Terraform validate (helm lint, kubeconform, terraform validate), NetworkPolicies, mTLS, pinned digests, build-once-promote (§11.4.264), SLSA L2 (§11.4.246), SBOM/cosign, progressive delivery with business-metric analysis (§11.4.265), runbooks real + drill evidence.
Phase 4 clients/UI (stream D): Flutter tokens (§11.4.216), light/dark, a11y, HelixQA Vision UI QA §11.4.278 (needs validated llmctl vision), responsive web if web target §11.4.190; open-design fork route §11.4.305.
Phase 5 test breadth (stream E): unit/integration (real Podman PG/Redis)/E2E/security/chaos/stress/k6 perf/UI/Challenges/HelixQA; coverage >=85% on measured corpus; paired §1.1 mutations; no doubles outside unit (§11.4.289).
Phase 6 docs (stream F): manuals/guides/FAQ per service, 4 diagram classes, badge row, PRODUCTION_READINESS.md, exports, translations via HelixTranslate if localized.
Phase 7 release: per-product §11.4.298 gate on real hardware/devices (server = real cluster staging; Flutter = device matrix test/devicematrix/topology.yaml), §11.4.293 no-worse vs baseline, §11.4.40 full-suite, §11.4.185 manual QA, Firebase distribution (debug+prod), tag + push to all upstreams (§11.4.299), then after-release hardening stream (§11.4.230(F)).
Parallelism: streams A-F concurrent, ≤30 agents, §12.6/§12.12 bounds, Sonnet default, reviews Opus-xhigh, ≤5 review rounds (§11.4.276).
- 2026-12-31 CRITICAL req 'Helix Termius better than Termius': see REQ-TERMIUS-PARITY.md (interpretation UNCONFIRMED; placeholder items CON-PENDING-T-TERMIUS-*).
- 2026-12-31 CRITICAL req QA media (screenshots + full videos of all clients/flows, README location, embedded in docs): see REQ-QA-MEDIA.md (placeholder items CON-PENDING-T-QAMEDIA-*).
