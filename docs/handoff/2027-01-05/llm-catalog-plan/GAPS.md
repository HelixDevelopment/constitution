# Gaps to production (ranked). Anchors: §11.4.298 release gate, .40/.185/.236, .27/.169, .257/.258/.259, .303, .31, .288/.297.

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Evidence status: all items below are from inventory, not yet RED-reproduced (§11.4.292).
## P0 blockers
1. G1 Secrets: TMDB credentials in git history + local config.yaml/llm.yaml hold real SMB/provider creds. Rotate; move config to PRIVATE nested submodule (§11.4.303); history not rewritten on pushed remotes (§11.4.113/.303(H)).
2. G2 Constitution integration stale/mis-wired: pin v73.8-440 vs canon 7676d1d9e; .gitmodules URL codeberg (to be removed); staged half-update; helix-deps.yaml scaffold; no CONTINUATION, request ledger, Status/Fixed docs, §11.4.259 badge row (README has 3 static badges, not machine-derived). Needs install/update from released v74 (blocked: v74 final not tagged).
3. G3 Release gate §11.4.298: no deployable-product definition, no connected-hardware live-run record, no baseline, no §11.4.293 comparison; for a non-hardware server product declare product class/N-A by operator decision; otherwise BLOCKED-NO-BASELINE.
4. G4 Live evidence: all prior "verified" claims rely on a local SMB fixture/host data (scan processed=872) and TMDB etc. live calls; no machine-written verdict pairs (§11.4.115(F)), no candidate-fingerprinted verdict (§11.4.236), no manual-QA record (§11.4.185).
5. G5 Delivery mode: no PR flow declared (§11.4.297 config absent); work landed directly on main; no branch/PR hygiene record.
## P1
6. G6 Open workstreams W18-W23 (registry-driven enrichment order, smoketest in gate, external provider in scan path, spec tasks reconciliation, plugin usage text).
7. G7 Test taxonomy (§11.4.27/.169): unit/integration present; missing security, chaos, stress, perf/benchmark, scaling, UX/UI (no UI?), Challenges, HelixQA banks; no coverage floor (≥85%, §11.4.224) measurement; no mutation pairs.
8. G8 API security (OWASP API Top10 2023): authN/authZ model, rate limiting, resource-consumption limits (SSRF via provider/plugin URLs, SMB path traversal), TLS, CORS; SBOM/govulncheck/supply chain (§11.4.246 SLSA L2 target).
9. G9 Third-party licensing/ToS: TMDB non-commercial + attribution + caching limit; OMDB/Fanart/Watchmode/Trakt/Simkl terms; decide commercial vs personal; attribution UI/README.
10. G10 Deployment: no container image/Containerfile (podman present), no compose for prod (only dev), no systemd/runbook, backup/restore of SQLite (data dir 8 GB), migration/versioning strategy, observability (§11.4.260/.254 boot assertions, capability matrix).
11. G11 Docs: user manual/guide/FAQ (§11.4.257), architecture/dataflow/state/sequence diagrams (§11.4.258), CHANGELOG, exports md/html/pdf/docx, README entrypoint reachability (§11.4.212), translations (§11.4.255) if multi-lang.
12. G12 Repo hygiene: stray binaries/socket/test_results.txt/main in tree (§11.4.30), docs/CONTINUATION.md absent, branches/remotes 6 upstreams parity (§11.4.299), Codeberg removal PR.
## P2
13. Firebase release scope (operator order 2026-12-18): LLM Catalog debug+prod variants, configs in PRIVATE submodule: applicability to a Go server UNCONFIRMED (Q4).
14. Provider cost guard (§11.4.301) check on llm.yaml defaults.
15. Roadmap/burn-down/tracker (§11.4.93 DB + exports) not initialised.
