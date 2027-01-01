# Phased production plan (placeholders CON-PENDING-*). Test-first §11.4.224; every PASS has machine evidence (JSON verdict + sha256 + target fingerprint, §11.4.262/.115(F)); LIVE only (§11.4.289).

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Rules: all work by agents; PR mode per §11.4.297 once declared; ff-only, no force; creds by variable name only.
## Phase 0 Decide (operator): Q1-Q8 in OPEN-QUESTIONS.md. Gate for everything else.
## Phase 1 Secure + hygiene (parallel stream A)
- CON-PENDING-LC-01 Credential rotation: see the operator's private list. Move secrets config to a PRIVATE submodule (visibility read back). Test: gate fails closed when submodule absent (§11.4.303(C)).
- -02 remove stray artefacts, .gitignore audit; -03 Codeberg removal + constitution URL repoint via PR.
## Phase 2 Constitution v74 install/update (stream B; starts after v74 tag)
- -04 update.sh/install per canon; finalize helix-deps.yaml (simkl-service, superspec, constitution hub); run verify_helix_deps_manifests.sh; -05 add CONTINUATION, request ledger, Status/Fixed, tracker DB, badge row computed.
## Phase 3 Close engineering backlog (stream C)
- -06 W18-W23 each with RED test first (registry order, smoketest in gate, plugin path, usage text); -07 reconcile spec tasks via verifier, never by ticking.
## Phase 4 Test breadth (stream D, after P3 begins)
- -08 coverage instrument (go test -coverprofile), floor 85% + RED-capable test rule; -09 security (OWASP mapped, govulncheck, SSRF/path-traversal), -10 stress/chaos (SMB drop, provider 429/cooldown, DB busy), -11 perf/bench on 8 GB data; -12 contract tests both sides (OpenAPI, plugin protocol §11.4.244); -13 Challenges + HelixQA banks for API (no UI unless Q3).
## Phase 5 Deploy + ops (stream E)
- -14 Containerfile (rootless podman), compose prod, boot-time invariant asserts + capability matrix (§11.4.254), SQLite backup/restore test on a copy, migration test, observability (structured logs, correlation id).
## Phase 6 Docs (stream F)
- -15 manual/guide/FAQ, diagrams (arch, dataflow, state of scan, sequence of enrichment), exports 4 formats, README entrypoint, TMDB attribution.
## Phase 7 Release (§11.4.298)
- -16 product class decision; if hardware-less server: recorded operator decision; full live run on real SMB host vs baseline (§11.4.293 NO-WORSE-PROVEN); -17 §11.4.40 retest, §11.4.236 verdict, operator §11.4.185 QA, tag with project prefix §11.4.151, push read back on all upstreams (§11.4.299).
## Parallel streams: A,B(after v74),C,D,E,F run concurrently; file-scope disjoint; one conductor.
## Evidence formats: verdict JSON {item,guard,polarity,exit,fingerprint,iterations>=3,evidence[]}; coverage profile + sha256; OpenAPI diff report; govulncheck JSON; per-upstream ls-remote table.
- REQ-RESCAN.md: CRITICAL requirement 2026-12-31 (existence re-check + move detection on every scan, 10+ test types); placeholder ids CON-PENDING-LC-RESCAN-*; read before test planning.
