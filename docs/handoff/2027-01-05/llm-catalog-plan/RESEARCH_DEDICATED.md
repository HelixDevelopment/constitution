# LLM Catalog / Model Registry — dedicated web research

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Access date for every source: 2026-12-31. Method: WebSearch result summaries only (primary pages were mostly NOT opened/fetched). Source quality: P = primary spec/standard/vendor doc, V = vendor/project blog, S = secondary blog/news/paper. Anything not directly confirmed is marked UNCONFIRMED.

## Sub-topics

### 1. Model metadata schema (Hugging Face model cards)
- Card = README.md with YAML front matter; `license`, `base_model` (single id or list for merges), `base_model_relation` (e.g. quantized) are core fields.
- Custom license: `license: other` plus name and link.
- Eval results: legacy `model-index` block (from Papers-with-Code spec); a newer `.eval_results/` file format referencing Hub benchmark datasets exists.
- Self-reported results may be run under favorable conditions (third-party note).
- Sources: https://huggingface.co/docs/hub/model-cards (P), https://huggingface.co/docs/hub/model-release-checklist (P). UNCONFIRMED: which eval format is current/authoritative.

### 2. Model packaging as OCI artifacts (CNCF ModelPack, KitOps, Docker)
- ModelPack accepted to CNCF Sandbox 2025-05-13; spec built on OCI image spec + artifact guidelines; models treated as opaque layers.
- Media types: `application/vnd.cncf.model.manifest.v1+json`, `...config.v1+json`, weight layers `...weight.v1.gguf` / `.safetensors`.
- Docker Model Runner (`docker model package --format cncf`) and KitOps emit ModelPack packages; standard registries can host them.
- Go module showed v0.0.7 (2025-07) — spec still pre-1.0.
- Sources: https://github.com/modelpack/model-spec (P, not opened), https://www.docker.com/blog/oci-artifacts-for-ai-model-packaging/ (V), https://www.cncf.io/projects/modelpack/ (P). UNCONFIRMED: current spec version and field list.

### 3. AI-BOM / ML-BOM (CycloneDX, SPDX 3.0)
- CycloneDX: component type `machine-learning-model`, model card attachable; ML support since 1.5; CycloneDX is ECMA-424; 1.7 reported Oct 2025; hashes + pedigree/ancestors capture weights digest and base-model lineage.
- SPDX 3.0 (2024-04-16; 3.0.1 current) has AI and Dataset profiles.
- OWASP mapping reference: only 17 of 29 fields map by exact name — conversion is lossy.
- Sources: https://cyclonedx.org/guides/OWASP_CycloneDX-Authoritative-Guide-to-AI-ML-BOM-en.pdf (P), https://www.linuxfoundation.org/hubfs/LF Research/lfr_spdx_aibom_102524a.pdf (V), https://arxiv.org/pdf/2510.07070 (S). UNCONFIRMED: exact 1.7 field names (official specs not opened).

### 4. License tracking and compliance
- License landscape: OpenRAIL family (use restrictions; ~37k of ~1.79M HF models as of 2025-06), custom licenses (Llama, Qwen, Gemma, Grok) with usage restrictions.
- OSI says Llama licenses fail the Open Source Definition; OSAID 1.0 released Oct 2024.
- Llama terms changed across versions (output-for-training rule differs 2/3 vs 3.1+) → license must be versioned per model revision.
- HF supports license "family" tagging.
- Sources: https://opensource.org/?p=121585 (P), https://huggingface.co/blog/open_rail (V), https://arxiv.org/pdf/2402.05979.pdf (S). UNCONFIRMED: current per-model OSAID compliance; license terms must be re-read from official pages.

### 5. Hardware requirements and quantization metadata (GGUF, VRAM)
- GGUF key `general.file_type` encodes the quantization; `general.alignment` default 32. File-type enum differs from tensor-type ids — do not conflate.
- Authoritative enum: `LlamaFileType` in llama.cpp (not opened).
- Weights ≈ params × bits/8 × overhead; KV cache = 2 × layers × KV heads × head_dim × context × concurrency × bytes; GQA/MLA change KV-head count; quantization scales add memory; add ~10–40% runtime buffers.
- One secondary rule of thumb (75 MB/1k tokens/B params) contradicts the formula — do not use.
- Sources: https://github.com/ggerganov/ggml/blob/master/docs/gguf.md (P), https://flaviocopes.com/llm-vram-requirements/ (S), https://sebastianraschka.com/llm-architecture-gallery/memory-calculator/ (S). UNCONFIRMED: numeric accuracy vs. real runtimes.

### 6. Benchmark provenance, reproducibility, contamination
- Open benchmarks leak into training data; HELM study recommends hybrid/dynamic benchmarks with private test sets.
- A 2026-dated paper claims contamination inflates scores but rarely reorders leaderboards (rank corr 0.997) — single source.
- Arena-style gaming (many private variants) documented; proposals: contamination reports per submission, n-gram overlap checks, label obfuscation.
- Private benchmarks reduce reproducibility.
- Sources: https://arxiv.org/html/2507.00460 (S), https://arxiv.org/pdf/2609.02899 (S), https://aclanthology.org/anthology-files/pdf/emnlp/2025.emnlp-main.1208.pdf (S). UNCONFIRMED: lm-evaluation-harness-specific guidance (search returned nothing) — rely on recording harness version, task version, commit, seed, prompt template, few-shot count.

### 7. Supply-chain security: model signing
- OpenSSF model-signing v1.0 (April 2025): library + CLI (`sign`/`verify`), Sigstore recommended, also key/cert-based; signs directory trees; Rekor transparency log inclusion proofs; dataset/model-card signing is future work.
- Sources: https://blog.sigstore.dev/model-transparency-v1.0 (V), https://openssf.org/?p=8118 (V), https://pypi.org/project/model-signing/1.0.0/ (P). UNCONFIRMED: releases after April 2025.

### 8. Malicious-model scanning (pickle, safetensors)
- picklescan blocklist approach bypassed: CVE-2025-10155/10156/10157 (CVSS 9.3, fixed 0.0.31), later CVEs (e.g. operator.methodcaller) fixed in later versions; scanner/loader behavior divergence is systemic.
- Safetensors does not allow arbitrary code execution; users still choose pickle.
- Implication: scanning is defence-in-depth, never proof of safety; prefer safetensors/GGUF, refuse or quarantine pickle.
- Sources: https://jfrog.com/blog/unveiling-3-zero-day-vulnerabilities-in-picklescan/ (V), https://thehackernews.com/2025/12/picklescan-bugs-allow-malicious-pytorch.html (S), https://www.arxiv.org/pdf/2602.19818 (S). UNCONFIRMED: "no known vulns in 1.0.4+" claim (single secondary).

### 9. Build provenance, SBOM, reproducible builds (SLSA, in-toto)
- SLSA v1.1: Build Track L1–L3; provenance is an in-toto Statement with predicate `https://slsa.dev/provenance/v1`; attestation format recommended not mandatory.
- BuildKit emits v1 provenance (mode=min/max).
- Search returned nothing on reproducible builds / SBOM attestation specifics.
- Sources: https://slsa.dev/spec/v1.1/onepage (P), https://docs.docker.com/build/attestations/slsa-provenance/ (V). UNCONFIRMED: reproducible-build and SBOM-attestation guidance (not researched).

### 10. API design (OpenAPI, pagination, errors, versioning)
- RFC 9457 (July 2023) supersedes 7807; `application/problem+json`.
- Cursor/keyset pagination for large or mutating sets; offset only for small bounded sets.
- Versioning mechanism debated; prefer additive evolution, version only on breaking change.
- OpenAPI 3.1 = JSON Schema 2020-12; lint in CI; 3.2 (Sept 2025) claim unverified.
- Rate limiting: 429 + Retry-After; IETF RateLimit headers draft.
- Sources: all secondary (https://www.moesif.com/blog/technical/api-development/essential-REST-API-best-practices, https://zuplo.com/learning-center/api-design-patterns). Primary RFCs not opened — UNCONFIRMED details.

### 11. Regulation and legal (EU AI Act GPAI)
- GPAI obligations applied from 2025-08-02; Commission training-content summary template published 2025-07-24; pre-existing models have until 2027-08-02.
- Art. 53: technical documentation (licenses, distribution, training process, compute/energy), copyright policy incl. TDM opt-out; Code of Practice: keep prior doc versions 10 years; open-source exemptions do not cover systemic-risk models and do not remove the training-data summary.
- Sources: https://digital-strategy.ec.europa.eu/en/factpages/general-purpose-ai-obligations-under-ai-act (P), https://digital-strategy.ec.europa.eu/en/faqs/template-general-purpose-ai-model-providers-summarise-their-training-content (P). Not legal advice; UNCONFIRMED whether a catalog operator is itself regulated (likely not a provider, but depends on hosting weights).

### 12. Ingestion/dedup, search/ranking, observability, data protection (thin)
- Not directly researched beyond the above. Dedup should key on content digest (OCI/ModelPack digest, file sha256) plus lineage (`base_model`, CycloneDX pedigree) — design inference, UNCONFIRMED by a source.
- Search/ranking, OpenTelemetry observability, GDPR for user data: UNCONFIRMED — no sources retrieved this pass; flag for a follow-up search.

## 25 prioritized requirements (oracle = machine evidence)

P0 (release blockers)
1. Every model record stores artifact digest(s) (sha256) per file. Oracle: re-download sample, hash matches; DB constraint NOT NULL.
2. No pickle-class artifact is served/marked "safe" without quarantine flag; safetensors/GGUF preferred. Oracle: corpus test with a known malicious pickle fixture → status=quarantined.
3. Scanner (picklescan or equivalent) version pinned and re-scan on advisory; evasion fixtures (bad CRC, wrong extension) must not yield "clean". Oracle: fixture suite per CVE-2025-10155/6/7 expects non-clean.
4. Signature verification recorded per artifact (Sigstore/model-signing identity + issuer) or explicit `unsigned`. Oracle: verify command exit code stored; tampered-file fixture fails.
5. License stored as SPDX id or `other` + name + URL + retrieved-at + source revision; license change creates new version row. Oracle: schema validation + diff test on a changed-license fixture.
6. Use-restriction licenses (OpenRAIL, Llama-style) carry boolean/enum flags (commercial, derivative-training, region limits). Oracle: fixtures for each family map to expected flags.
7. No claim "open source" unless license is OSI-approved; custom licenses labelled as such. Oracle: query returns zero models with open_source=true and license in custom set.
8. Benchmark scores carry provenance: harness name+version+commit, task version, prompt/few-shot, seed, hardware, date, source (self-reported vs independently run). Oracle: schema NOT NULL; ingest rejects score lacking them.
9. Self-reported and independently reproduced scores are never mixed in one ranking column. Oracle: API field `provenance` present; ranking test asserts separation.
10. Contamination status field per (model, benchmark): {unknown, checked-clean, flagged}; default unknown, never inferred clean. Oracle: default-value test; flagged fixture excluded from "verified" rank.

P1
11. API: OpenAPI 3.1 spec is source of truth, linted in CI, contract tests run against live server. Oracle: spectral/schemathesis exit 0.
12. Cursor (keyset) pagination on all list endpoints with stable ordering; no duplicates/skips under concurrent inserts. Oracle: concurrent-write property test.
13. Errors use RFC 9457 problem+json. Oracle: every 4xx/5xx response validates against the schema in the contract suite.
14. Versioned API with documented deprecation; breaking-change detector in CI (oasdiff). Oracle: diff against previous spec fails on breaking change without version bump.
15. Rate limiting returns 429 + Retry-After. Oracle: load test asserts headers.
16. Metadata schema: HF-card-compatible import (license, base_model, base_model_relation, model-index/eval results) with lineage graph. Oracle: import of fixture cards round-trips fields; lineage cycle check passes.
17. Hardware metadata: params, quantization (GGUF file_type decoded to name), context length, layers, KV heads, head_dim; derived VRAM estimate with formula + assumptions recorded. Oracle: estimate within stated tolerance of measured allocation on at least 3 reference models on real hardware (live run).
18. GGUF parser validates header/metadata and rejects malformed files without crashing. Oracle: fuzz corpus run, zero crashes.
19. Export SBOM per model: CycloneDX ML-BOM (and SPDX 3.0 AI) generated from DB. Oracle: output validates against official JSON schema; hashes equal item 1.
20. Ingestion is idempotent and deduplicates by content digest + (source, revision); re-running yields zero new rows. Oracle: run twice, row-count diff = 0.

P2
21. Provenance for the catalog's own release: SLSA provenance (in-toto) + SBOM attached, build reproducible from tag. Oracle: slsa-verifier passes; two builds produce identical digest (or documented diff).
22. Ingestion source health: each upstream fetch logs status, revision, fetched-at; stale >N days flagged. Oracle: metrics query + staleness fixture.
23. Observability: structured logs, request metrics, traces with correlation id across ingest→API. Oracle: live request shows same id in log, metric exemplar and trace.
24. EU AI Act documentation fields (training-data summary link, copyright policy link, doc version history retained) stored when provider publishes them; absent shown as `not-published`, never blank-as-ok. Oracle: schema + UI/API test of the three states. (Legal applicability UNCONFIRMED.)
25. Personal-data minimization: no user data beyond account basics; deletion endpoint erases user rows; secrets never logged. Oracle: delete-then-query test; log scanner finds no credential patterns. (GDPR specifics UNCONFIRMED — not researched.)

## Gaps for follow-up
Primary-spec verification (CycloneDX 1.7, SPDX 3.0.1, ModelPack field list, RFC 9457/OpenAPI), lm-evaluation-harness/HELM docs, search/ranking, ingestion/dedup practice, OpenTelemetry, GDPR/DPA, reproducible builds.
