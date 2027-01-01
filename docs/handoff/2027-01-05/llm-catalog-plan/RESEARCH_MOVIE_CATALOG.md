# RESEARCH_MOVIE_CATALOG — primary-source research for the LLM Movie Catalog Utility

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Access date for every source: 2026-12-31. Quotes are <=25 words. Verdicts: CONFIRMED (primary page read) / STILL-UNCONFIRMED (not readable or not stated). Fetches that returned HTTP 403 are listed as such. No repository access was used.

## 1. Provider terms

### 1.1 TMDB — CONFIRMED (terms), rate limit CONFIRMED (approximate)
- https://www.themoviedb.org/api-terms-of-use: "You must use the TMDB logo to identify Your use of TMDB, the TMDB APIs, or TMDB Content." A non-endorsement notice is also required (text not quoted here).
- Same page: "The license in Paragraph 1.A above does not permit any commercial use of TMDB, the TMDB APIs, or TMDB Content." Commercial use needs a separate written agreement.
- Caching: the terms forbid you to "Cache, for longer than 6 months, any information obtained through or from TMDB or the TMDB APIs." On termination all cached content must be purged.
- https://developer.themoviedb.org/docs/rate-limiting: "They sit somewhere in the 40 requests per second range." HTTP 429 must be respected; the legacy 40 per 10 s limit was disabled on 2019-12-16.
- Implication: the product is non-commercial only unless a TMDB agreement exists; every cached TMDB row needs a fetched_at timestamp and a re-fetch or purge by 6 months; TMDB logo and notice must appear in the UI/docs; client must back off on 429.

### 1.2 OMDb — PARTLY CONFIRMED
- https://www.omdbapi.com/apikey.aspx: "FREE! (1,000 daily limit)". The page states "All content licensed under CC BY-NC 4.0".
- Patron tier details and API commercial terms are not on that page: STILL-UNCONFIRMED. The CC BY-NC mention refers to site content; whether it binds API data is unverified.
- Implication: treat OMDb as non-commercial, a 1,000/day budget with a persisted counter, and a hard stop at the cap.

### 1.3 Fanart.tv — STILL-UNCONFIRMED (official docs returned 403)
- https://fanart.tv/api-docs/ returned HTTP 403 to fetch.
- Search result summary (official fanart.tv blog on Medium, "What are fanart.tv Personal API keys?"): a project key is mandatory, a personal key is optional but shows newer images (48 h instead of 7 days); VIP shows all. No official numeric limit or terms text was read.
- Implication: need a project key; ship the personal key as optional user config; no assumption about limits, so use client-side throttling and caching; confirm terms manually before release.

### 1.4 Trakt — STILL-UNCONFIRMED for official text (apiary docs returned 403)
- https://trakt.docs.apiary.io/ returned HTTP 403.
- Only a third-party mirror (apis.guru/apis/trakt.tv) was reported by search: exceeding the limit returns 429 with Retry-After; example header shows 1000 per 300 s for unauthenticated GET, with separate authed/unauthed limits; dated 2020.
- Implication: honour Retry-After; make limits configurable; verify numbers against Trakt's own docs before release.

### 1.5 Simkl — CONFIRMED
- https://api.simkl.org/api-rules.md: attribution means "link back to the Simkl page for that specific item" wherever Simkl data appears; storing data and dropping the link does not count.
- Free for non-commercial apps and commercial apps under $150 per month; at $150 or more a commercial license is required.
- Limits: 10 GET and 1 POST per second per client_id and per user token; abuse can suspend the client_id "without warning, no appeal." Descriptive `User-Agent` name/version required (https://api.simkl.org/).
- Implication: store the Simkl item URL/slug per item and render links; 10 rps token bucket per provider; set User-Agent.

## 2. ffprobe — CONFIRMED (with a gap)
- https://ffmpeg.org/ffprobe.html: "Each section is printed using JSON notation." JSON/XML writers omit fields with invalid or non-applicable values. `-sections` doc: "The output is not meant to be parsed by a machine."
- `string_validation=ignore`: "Any validation error will be ignored. This will result in possibly broken output, especially with the json or xml writer." Default `replace` swaps invalid UTF-8; `fail` stops.
- No explicit stability guarantee for JSON field names and no untrusted-input warning on that page. The FFmpeg security page (https://ffmpeg.org/security.html) covers reporting only ("Do not provide unvalidated claims, always reproduce and validate each finding."). CVE practice for hostile media: STILL-UNCONFIRMED from primary text; handled as a design requirement.
- Implication: parse JSON defensively (all fields optional, pointer/zero-value types); run ffprobe as a subprocess with timeout, memory/CPU limits, no shell, argument list only, `-nostdin`, read-only mount, non-root, and ideally a sandbox; pin and record the ffprobe version; track FFmpeg CVEs via the dependency/OS image scan.

## 3. SMB from Go — CONFIRMED (library), signing/encryption details partially
- https://github.com/hirochachacha/go-smb2: supports SMB 2.0.2 to 3.1.1, SMB over QUIC; transparent encryption AES-128-CCM on 3.0+, plus AES-128-GCM and AES-256-CCM/GCM on 3.1.1; NTLMv2 and Kerberos (password, keytab, credential cache); BSD-2-Clause; v2 module is beta ("API may change").
- Signing: a Dialer option `RequireMessageSigning` exists; algorithm detail not on the page.
- README says v1 "is no longer maintained and gets no more fixes, including security fixes." The page states Go 1.27 or later is required: UNCONFIRMED: check against the project go.mod.
- https://github.com/cloudsoda/go-smb2 is a fork (BSD-2-Clause, Kerberos example); encryption/signing support not stated there.
- Implication: use v2 (pin exact version), require SMB 3.x, require signing (and encryption where the share supports it), fail closed on downgrade; credentials from env/secret file or keytab, never logged or stored in SQLite plaintext; read-only access to media shares; per-share timeouts.

## 4. Filename and folder conventions — CONFIRMED (Jellyfin), Plex/Kodi STILL-UNCONFIRMED (403)
- https://jellyfin.org/docs/general/server/media/movies/: "Movies should be organized into individual folders for each movie." Format "Movie Name (year) [metadata provider id]"; provider id tags improve matching (examples use `[imdbid-tt...]`; tmdbid tag not shown on that page); extras via subfolders or suffixes like `-trailer`.
- Plex naming page and Kodi wiki returned HTTP 403: not read.
- https://github.com/guessit-io/guessit: "GuessIt is a python library that extracts as much information as possible from a video filename." LGPLv3, Python, no Go port mentioned.
- Implication: implement a deterministic Go parser: folder-per-movie, `Title (YYYY)`, `[tmdbid-N]`/`[imdbid-ttN]` tags, edition/part markers, release-group noise stripping; use guessit only as an offline test oracle (LGPL and Python make linking it undesirable); id tags win over fuzzy matching.

## 5. LLM-fallback guardrails — CONFIRMED
- https://genai.owasp.org/llmrisk/llm01-prompt-injection/: "A Prompt Injection Vulnerability occurs when user prompts alter the LLM's behavior or output in unintended ways." Mitigations: "use deterministic code to validate adherence to these formats"; "Restrict the model's access privileges to the minimum necessary for its intended operations."; "Separate and clearly denote untrusted content to limit its influence on user prompts." The page notes prevention is not guaranteed.
- Implication: filenames and embedded tags (title, comment, subtitle track names) are untrusted data. LLM gets no tools, no network, no secrets; JSON schema output validated in code; result accepted only if it passes deterministic checks (year range, provider lookup that confirms title/year match, confidence floor); otherwise the item is marked unresolved. Cost caps: max calls per scan, per day and per item, token cap, persisted counters, circuit breaker; cache by normalized input hash; log prompt hashes not content.

## 6. OpenAPI and API security — CONFIRMED
- https://spec.openapis.org/oas/latest.html: latest version shown "3.2.1", dated 10 September 2026 (as served by the page on the access date). Do not assume 3.0/3.1.
- OWASP API Security Top 10 2023 (https://api-security.owasp.org/editions/2023/en/0x11-t10): API1 BOLA, API2 Broken Authentication, API3 BOPLA, API4 Unrestricted Resource Consumption, API5 BFLA, API6 Unrestricted Access to Sensitive Business Flows, API7 SSRF, API8 Security Misconfiguration, API9 Improper Inventory Management, API10 Unsafe Consumption of APIs.
- Gin: https://gin-gonic.com/en/docs/server-config/ says Gin works with a standard `http.Server` so you "control timeouts, TLS, and other settings directly"; trusted-proxy specifics were not on the fetched page (STILL-UNCONFIRMED; verify in code/tests).
- Implication: spec must validate against the current OAS version used (declare it); every list/scan endpoint paginated and bounded (API4); outbound provider calls and plugin URLs allow-listed (API7, API10: provider data is untrusted); auth plus per-object checks if multi-user; versioned inventory of endpoints (API9).

## 7. SQLite — CONFIRMED
- https://www.sqlite.org/wal.html: "All processes using a database must be on the same host computer; WAL does not work over a network filesystem." WAL file "should be kept with the database if the database is copied or moved"; continuous readers can make the WAL "grow without bound".
- https://www.sqlite.org/backup.html: online backup API makes a "consistent and up-to-date snapshot"; `VACUUM INTO` "will make a vacuumed copy of a live SQLite database"; copying the file mid-failure "may be corrupted".
- https://www.sqlite.org/pragma.html: "the default setting for foreign key enforcement is OFF"; WAL with synchronous=NORMAL "does lose durability"; `user_version` is application-defined; `integrity_check` exists.
- Implication: DB on local disk only (not on SMB); WAL, `foreign_keys=ON`, `busy_timeout` per connection; migrations versioned via user_version or a table, transactional, forward-tested; backups with `VACUUM INTO` or backup API plus restore test and integrity_check; periodic wal_checkpoint(TRUNCATE).

## 8. Go release engineering — CONFIRMED
- https://go.dev/blog/rebuild: "As of Go 1.21, the Go toolchain is perfectly reproducible: its only relevant input is the source code for that build." `-trimpath` removes the build directory from paths.
- https://go.dev/doc/security/vuln/: govulncheck "analyzes your codebase and only surfaces vulnerabilities that actually affect you."
- https://slsa.dev/spec/v1.1/levels: Build L1 "Package has provenance showing how it was built."; L2 hosted build platform signs provenance; L3 hardened builds with "strong tamper protection."
- https://docs.sigstore.dev/cosign/signing/overview/: "Keyless signing associates identities, rather than keys, with an artifact signature."
- https://github.com/anchore/syft: generates SBOMs in "CycloneDX, SPDX, Syft JSON, and more"; Go is a supported ecosystem.
- Implication: build twice and compare hashes; `-trimpath`, pinned toolchain; govulncheck gate; SBOM per artifact; cosign signature plus provenance; target SLSA L2 minimum; note this repo's constitution forbids active CI/CD pipelines, so run these locally by script and record evidence.

## 9. Verdict table
| Topic | Verdict |
|---|---|
| TMDB terms/limits | CONFIRMED |
| OMDb free limit | CONFIRMED; commercial/patron terms UNCONFIRMED |
| Fanart.tv terms/limits | STILL-UNCONFIRMED |
| Trakt official limits | STILL-UNCONFIRMED |
| Simkl terms/limits | CONFIRMED |
| ffprobe JSON | CONFIRMED defensive parsing; stability guarantee and CVE practice UNCONFIRMED |
| go-smb2 | CONFIRMED features; Go version requirement and signing detail UNCONFIRMED |
| Jellyfin naming | CONFIRMED; Plex/Kodi UNCONFIRMED |
| guessit | CONFIRMED (Python, LGPLv3) |
| Prompt-injection guardrails | CONFIRMED |
| OAS version / OWASP API 2023 | CONFIRMED |
| SQLite WAL/backup | CONFIRMED |
| Go supply chain | CONFIRMED |

## 10. Twenty-five production requirements (prioritized, each with a machine-checkable oracle)
P0 = release blocker.
1. P0 Non-commercial gate: README, NOTICE and config doc state TMDB/OMDb non-commercial scope; oracle: `grep -c "non-commercial" NOTICE.md` >= 1 and a test fails if a `commercial` build flag is set without a license file.
2. P0 TMDB attribution: UI/API docs carry the TMDB logo and non-endorsement notice; oracle: test asserts both strings in the rendered about/docs page.
3. P0 TMDB cache expiry: no TMDB-derived row older than 6 months (180 days); oracle: SQL `SELECT count(*) FROM tmdb_cache WHERE fetched_at < now-180d` = 0 after the purge job.
4. P0 Simkl link-back: every item with Simkl data stores and returns a Simkl item URL; oracle: contract test over fixtures, 100% of Simkl-enriched items have `simkl_url`.
5. P0 Rate limiting per provider: token bucket (TMDB <= 40 rps, Simkl <= 10 GET/s, OMDb 1000/day, Trakt/Fanart configurable) with 429/Retry-After handling; oracle: fault-injection test with a real local HTTP server returning 429 shows backoff and zero requests inside the Retry-After window.
6. P0 OMDb daily budget: persisted counter, hard stop at the configured cap; oracle: integration test makes cap+1 calls, last returns `quota_exhausted` with no network call.
7. P0 SMB security: require SMB 3.x and message signing, no downgrade; oracle: integration test against a real Samba container with `server signing = mandatory` passes, and a test against a signing-off server fails closed.
8. P0 Secret handling: no secret in logs, SQLite, API responses or crash dumps; oracle: gitleaks-style scan on repo plus a runtime test that greps logs for the canary secret = 0 hits.
9. P0 ffprobe isolation: subprocess with timeout, arg list (no shell), non-root, resource limits; oracle: test feeds a hanging/corrupt file, the call returns error within timeout and the process is killed (no zombie).
10. P0 ffprobe parse robustness: parser tolerates missing fields and invalid UTF-8; oracle: fuzz test (`go test -fuzz`, >= 60 s, zero panics) on probe JSON.
11. P0 LLM only on deterministic failure: oracle: test with a resolvable fixture set asserts LLM call count = 0; unresolvable fixtures call it exactly once.
12. P0 LLM output validated deterministically: schema, year range and provider cross-check before acceptance; oracle: adversarial fixtures (prompt injection in filename and tags) never produce an accepted record not confirmed by TMDB lookup; 100% rejected.
13. P0 LLM isolation: model call has no tools/network beyond the configured endpoint and no secrets in the prompt; oracle: prompt-capture test asserts no secret canary and no file paths beyond the input name.
14. P0 LLM cost caps: per-run, per-day and per-item limits; oracle: test with a mock-free real local OpenAI-compatible server counting calls; cap+1 call is refused and logged.
15. P0 SQLite integrity: WAL, foreign_keys=ON, busy_timeout set; oracle: on startup `PRAGMA journal_mode` = wal, `PRAGMA foreign_keys` = 1, and `PRAGMA integrity_check` = ok in a test.
16. P0 DB on local disk: refuse a DB path on a network mount; oracle: test with the path under the SMB mount exits non-zero with a clear error.
17. P1 Backup/restore: `VACUUM INTO`/backup API snapshot and restore round trip; oracle: restore then row counts and `integrity_check` equal the source in an automated test.
18. P1 Migrations: versioned, transactional, idempotent; oracle: apply migrations N..M on a fixture DB from every previous release, schema hash equals fresh install.
19. P1 Filename parsing accuracy: deterministic parser golden set (Jellyfin-style folders, id tags, editions, parts); oracle: >= 95% exact (title, year) on a labelled corpus and 100% on `[tmdbid-N]`-tagged names, tracked in CI-less script output.
20. P1 OpenAPI: spec declares its version, validates, and matches the implementation; oracle: spec linter exit 0 plus contract test sweep with zero undeclared routes/responses.
21. P1 API4 resource limits: pagination max, request body size, server read/write/idle timeouts; oracle: test requests page size above max get 400/clamped; oversize body gets 413; timeouts non-zero in `http.Server`.
22. P1 SSRF/unsafe consumption: outbound hosts allow-listed; provider responses size-bounded and schema validated; oracle: test pointing a plugin/provider URL at 127.0.0.1 or link-local is rejected.
23. P1 AuthN/AuthZ: API requires auth and per-object checks if multi-user; oracle: negative test matrix (no token, wrong token, other user's object) returns 401/403/404 as specified.
24. P1 Supply chain: `govulncheck ./...` exits 0, SBOM (CycloneDX or SPDX) generated, artifacts cosign-signed and verifiable; oracle: scripts exit 0 and `cosign verify-blob` passes in the release script.
25. P1 Reproducible builds: two clean builds with `-trimpath` and pinned toolchain give identical sha256; oracle: script compares hashes, diff = none; provenance targets SLSA L2.

Unresolved items to close before release: Fanart.tv and Trakt official terms/limits, Plex/Kodi naming rules, OMDb commercial/patron terms, go-smb2 Go version and signing detail, Gin trusted-proxy behavior, ffprobe JSON stability statement.
