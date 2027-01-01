# LLM Catalog — state (read-only inventory, 2026-12-31)

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

## Location (CONFIRMED)
- Repo: /mnt/DATA1TB/projects/llm_catalog (NOT /mnt/DATA7TB/projects/llm_catalog, which does not exist). Data dir /mnt/DATA7TB/llm_catalog (8.1 GB, readable at probe time; sqlite DB, assets, backups, openapi.yaml.bak). /mnt/DATA7TB is mounted rw now.
- Other candidates: ~/Projects/catalogizer (empty dir, unrelated), /mnt/DATA1TB/projects/catalogizer (different product, not inspected).
## What the product IS (important correction)
README title "LLM Movie Catalog Utility": a Go (1.26) movie-cataloguing tool: scans SMB movie libraries, ffprobe analysis over a loopback HTTP Range server, filename parser + OpenCV cross-check, LLM only when deterministic detection fails, enrichment via TMDB/OMDB/Fanart.tv/Watchmode/Trakt/Simkl, SQLite (WAL) store, REST API (Gin, h2c, /v1, OpenAPI contract), provider registry + out-of-process plugin protocol v1 + Go SDK. It is NOT an LLM model registry; the planning prompt's model-registry assumption does not hold. Research section covers both readings; confirm intent (OPEN-QUESTIONS Q1).
## Repo facts
- Branch main only locally; remotes codeberg, gitflic, github, gitlab, gitverse, m3w, upstream, origin (push URLs fan out to 6). Last commit 51b57b2 "track QWEN.md and helix-deps.yaml". Working tree: staged gitlink change on submodules/constitution, untracked .agents/, .claude/skills/*, .claude/settings.json(+bak).
- 227 tracked files, 852 *_test.go files on disk (many untracked/ignored? UNCONFIRMED: tracked count of tests not measured). Specs 001-003 (provider SDK, external provider SDK, machine-readable API contract) with tasks.md/progress.yml; MASTER_TODO W18-W23 open; specs tasks 44 boxes unreconciled.
- scripts/ci-local.sh stages: fmt build vet test api-contract python-provider logo shellcheck phase1 (phase1 opt-in). No .github / .gitlab-ci (consistent with §11.4.156).
- scripts/release.sh exists (shim to constitution release engine). No CHANGELOG, no docs/CONTINUATION.md, no docs/requests ledger, no Status/Fixed trackers, no roadmap file other than MASTER_TODO.md.
- README states Phase 1 only; "Simkl deferral".
## Constitution pin
- submodules/constitution gitlink 6880453a6 (helixconstitution-v73.8-440, 2026-12-06), staged change pending. Canon main tip now 7676d1d9e; tags helixconstitution-v74-pre-1/-pre-2 only (no v74 final). .gitmodules points constitution at codeberg (operator order: repoint to HelixDevelopment/constitution on GitHub/GitLab, remove Codeberg). helix-deps.yaml is the scaffold `deps: []` (does not list simkl-service/superspec own-org/third-party entries; §11.4.31 violation likely: UNCONFIRMED until verifier run).
- Not done here: no fetch of canon beyond read-only local refs; no tests run (read-only).
## Hygiene findings
- DECISIONS.md once held TMDB key/token (now REDACTED placeholders in tree) but git history contains them: treat as compromised, rotate (§11.4.303(H), §11.4.10). History check of other secret classes not performed (UNCONFIRMED).
- Stray tracked/untracked oddities: socket file "--help", test_results.txt, "main" (binary?), "catalog"/"catalog-scan" binaries, api/api_probe_bin_test: §11.4.30 no-versioned-artifacts review needed.
- API server defaults to :8080 with auth only in handlers (details UNCONFIRMED); no TLS/authN conclusion drawn.
