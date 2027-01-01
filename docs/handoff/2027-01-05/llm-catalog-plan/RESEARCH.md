# Research (searched 2026-12-31; weak sources marked UNCONFIRMED)

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Web tools gave summaries only; official pages not opened; verify before relying.
## A. For the product as built (movie catalog + enrichment)
- TMDB: free for non-commercial use with mandatory attribution (logo + "not endorsed" notice); commercial use needs a separate licence from TMDB; reported 6-month cache limit and IP-based rate limiting with conflicting numbers (40-50 req/s). Sources: https://www.themoviedb.org/talk/599c92949251411ef30057a0 , https://decodeerror.com/tmdb/pricing , https://apimap.dev/apis/tmdb/ . UNCONFIRMED: third-party sites; read https://www.themoviedb.org/api-terms-of-use directly (not fetched). Impact: DB caches TMDB data indefinitely -> check retention; attribution in README/API docs.
- OWASP API Security Top 10 2023 (BOLA, broken auth, property-level authz, unrestricted resource consumption, BFLA, sensitive business flows, SSRF, misconfiguration, inventory, unsafe consumption of APIs): https://owasp.org/API-Security/editions/2023/en/0x11-t10/ . Map each to a test (SSRF via plugin/provider URLs, unsafe consumption of TMDB/OMDB responses, resource limits on scan/frames).
## B. If the operator instead means an LLM model catalog/registry
- Hugging Face model card: YAML front matter with license (+license_name/license_link), base_model (+ relation), eval results (model-index or newer eval_results.yaml: UNCONFIRMED which is current), datasets, tags: https://huggingface.co/docs/hub/model-cards ; https://github.com/huggingface/hub-docs/blob/main/modelcard.md
- Suggested schema (our synthesis, UNCONFIRMED vs spec): id, family, params, quantisations(sha256), context length, license SPDX + restrictions, hardware req (VRAM/RAM per quant; cf. llmctl catalog), benchmark provenance (harness, version, date, source URL, hash), safety/supply-chain (signature/sha256, SBOM, source repo), update pipeline (pull, diff, review, publish), API (OpenAPI, pagination, ETag), security (OWASP list above). The sibling llmctl project already carries a catalog with sha256 per model: reuse-first (§11.4.74).
## C. Constitution-side
- Canon requirements read from CLAUDE.md anchors (§11.4.298/.293/.292/.297/.299/.303/.31). No external research needed.
