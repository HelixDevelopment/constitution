# Helix Terminator — RESEARCH2 (2026-12-31)

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Scope: web research only. All sources accessed 2026-12-31 via WebFetch (summarised by a fetch-side model, so exact quotes should be re-read before being cited in a binding doc). Anything without a primary source is marked UNCONFIRMED. Author could not read its own effort level. No secrets. Plan item ids `CON-PENDING-T-*`: only `CON-PENDING-T-001` was found in the plan dir; the other ids below are proposed topic tags (T-GDPR, T-VAULT, T-JWT, T-K8S, T-REL), to be mapped by the plan owner.

## 1. GDPR for an SSH access / credential-vault platform

Facts (source: https://gdpr-info.eu/art-28-gdpr/ , /art-33-gdpr/ , /art-35-gdpr/ ; Regulation text at https://eur-lex.europa.eu/legal-content/EN/TXT/HTML/?uri=CELEX:32016R0679 , operative articles NOT read from EUR-Lex — the fetch returned only recitals; articles read from the gdpr-info.eu mirror, UNCONFIRMED against the official text):
- Art. 28(2): processor needs the controller's prior specific or general written authorisation before engaging a sub-processor; under general authorisation it informs the controller of changes so it can object.
- Art. 28(3): processing governed by a binding contract: documented instructions only, confidentiality of personnel, Art. 32 security, sub-processor conditions, assist with data-subject rights and Arts. 32–36, delete/return data at end of service, audit support.
- Art. 28(4): same obligations flow down to sub-processors by contract; the processor stays liable.
- Art. 33(1): controller notifies the supervisory authority "without undue delay and, where feasible, not later than 72 hours" after becoming aware; Art. 33(2): processor notifies the controller without undue delay.
- Art. 35(1)/(3): DPIA when processing is likely to result in high risk; mandatory for (a) systematic extensive evaluation/profiling with significant effects, (b) large-scale special-category data, (c) large-scale systematic monitoring of public areas. Employee-session recording is not listed in 35(3); whether it triggers a DPIA is UNCONFIRMED here — the national supervisory authority "DPIA lists" (Art. 35(4)) and EDPB guidance must be checked (the EDPB Guidelines 07/2020 page https://www.edpb.europa.eu/our-work-tools/our-documents/guidelines/guidelines-072020-concepts-controller-and-processor-gdpr_en yielded no body text; read the PDF).
- Recitals 39/101/108 (EUR-Lex fetch): minimisation, storage limitation, transfers outside the Union need adequacy or safeguards. Articles 5(1)(c),(e), 44–46 not read in operative form: UNCONFIRMED against article text.

Implications:
- Role: if Helix Terminator is operated as a hosted service for customers, the operator is most plausibly a processor for credentials, session logs and end-user identities, and a controller for its own account/billing/security-log data; a self-hosted product makes the customer the controller and Helix a vendor with no processing role. Role depends on who determines purposes and means (EDPB 07/2020 — UNCONFIRMED, not read). Decide before writing the DPA.
- Design: per-tenant retention settings with defaults and hard deletion (credentials, recordings, audit logs); recording opt-in per policy; field-level minimisation of audit logs (no command payloads containing secrets); EU-region data location option per tenant; sub-processor register published and change-notification mechanism; breach runbook with a clock starting at awareness (72 h controller / "without undue delay" processor); DPIA template shipped for customers using session recording.

Decisions the operator must make:
1. Business model: hosted SaaS (processor) vs self-hosted vendor vs both.
2. Default retention periods for audit logs and session recordings (suggest configurable, no default of "forever").
3. Is EU-only data location a hard product requirement?
4. Who signs/owns the DPA and the sub-processor list; whether a DPO or EU representative is needed (UNCONFIRMED; thresholds in Arts. 27, 37 not read).
5. Whether session recording is enabled by default (recommend off).

## 2. Credential/key vault for SSH; session recording privacy

Facts:
- AWS KMS documents a managed-HSM key service where keys are used in HSMs, access is governed by key policies and IAM, with auditing (https://docs.aws.amazon.com/kms/latest/cryptographic-details/intro.html). The fetched excerpt did not cover envelope encryption or rotation specifics; those claims below are UNCONFIRMED against a primary source until NIST SP 800-57 Pt 1 (https://csrc.nist.gov/pubs/sp/800/57/pt1/r5/final) and the KMS "envelope encryption" doc are read.
- Kubernetes: Secrets are only base64 in etcd by default; enable encryption at rest, least-privilege RBAC (list/watch exposes content; pod-create rights allow mounting), short-lived secrets, external secret stores via Secrets Store CSI Driver (https://kubernetes.io/docs/concepts/security/secrets-good-practices/).

Implications (design guidance, labelled as such, not cited):
- Envelope pattern: per-tenant (or per-credential) data keys encrypt stored SSH keys/passwords; data keys are wrapped by a KEK held in a KMS/HSM or equivalent behind a provider-neutral interface (cloud KMS, Vault transit, or PKCS#11). Keep an interface so provider choice (topic 4) does not leak into service code.
- Zero-knowledge option (client-held key) conflicts with server-side session brokering/recording; choose per product mode. UNCONFIRMED as a standard: needs a design decision, not a citation.
- Prefer short-lived SSH certificates (signed by a CA) over stored private keys where the target hosts allow; reduces vault contents. Primary source to read: OpenSSH PROTOCOL.certkeys (UNCONFIRMED, not read).
- Rotation: KEK rotation via re-wrap of data keys (no bulk re-encrypt); credential rotation per target policy; audit every decrypt.
- Recordings and audit logs are personal data (commands, usernames, IPs): access restricted, encrypted, retained per Topic 1, with redaction of secrets typed into sessions (best-effort, state the limit honestly).

Decisions: (1) vault mode: server-managed KEK vs customer-managed key (BYOK) vs zero-knowledge; (2) certificate-based SSH vs stored keys as the default; (3) KMS choice deferred to provider decision (topic 4) — define the KMS interface now.

## 3. JWT / refresh-token handling (fixes refresh-token-accepted-as-access-token)

Facts:
- RFC 8725 (https://www.rfc-editor.org/rfc/rfc8725.html): §3.8 validate issuer and subject; §3.9 use and validate audience ("MUST validate"); §3.11 use explicit typing via `typ`; §3.12 use mutually exclusive validation rules for different kinds of JWTs (via typ, claims, keys, `aud`, issuer).
- RFC 9068 (https://www.rfc-editor.org/rfc/rfc9068.html): JWT access tokens carry `typ` of `at+jwt`; the resource server MUST verify it and reject others (§4); `aud` must contain the resource, `client_id` and `jti` required; reject `alg: none`; distinct `aud` per resource to prevent cross-JWT confusion (§5).
- RFC 9700 (https://www.rfc-editor.org/rfc/rfc9700.html): §2.2.2 refresh tokens for public clients MUST be sender-constrained or use rotation; §4.14.2 rotation issues a new refresh token on every refresh, a replayed old token reveals a breach and the server revokes the active token; refresh tokens bound to scope/resource servers as consented; §4.14.1 refresh tokens are attractive targets because not constrained to one resource.

Implications for the defect class:
- Root cause shape: the same signing key/claims accepted for both token kinds. Fix per RFC 8725 §3.12: access tokens `typ: at+jwt` with `aud` = API; refresh tokens either opaque (preferred; server-side lookup) or JWT with a different `typ` and `aud` (the token endpoint only); the API middleware rejects anything not `at+jwt`; the refresh endpoint rejects `at+jwt`. Use separate signing keys per kind as defence in depth.
- Rotation with a token family id; reuse of a rotated token revokes the family and forces re-login; store only hashes of refresh tokens; short access TTL.
- Required tests (paired mutants): refresh token presented to a protected API → 401; access token presented to refresh endpoint → 401; wrong `aud` → 401; `alg: none` → 401; replayed rotated refresh token → family revoked.

Decisions: (1) refresh token format: opaque vs JWT; (2) access TTL and refresh absolute/idle lifetimes; (3) per-kind signing keys now or later; (4) clients are public (mobile/web/desktop) so rotation or DPoP/mTLS sender-constraint is mandatory per §2.2.2 — choose which.

## 4. Provider-neutral Kubernetes production baseline and provider choice

Facts:
- Pod Security Standards, Restricted: runAsNonRoot true, allowPrivilegeEscalation false, capabilities drop ALL (only NET_BIND_SERVICE may be added), seccompProfile RuntimeDefault/Localhost, restricted volume types with hostPath forbidden; enforce by namespace label `pod-security.kubernetes.io/enforce=restricted` (https://kubernetes.io/docs/concepts/security/pod-security-standards/ — the fetch-side model said part of the page was cut off and supplied the table from its own knowledge; UNCONFIRMED against the live page, re-read before relying on it).
- NetworkPolicy only works if the CNI enforces it; default-deny ingress+egress via empty podSelector with both policyTypes; policies are additive (https://kubernetes.io/docs/concepts/services-networking/network-policies/; the example YAML was supplied from standard docs, not the fetched excerpt).
- Secrets: see topic 2 (encrypt at rest, RBAC, external stores).
- Backup/DR: primary source not fetched. UNCONFIRMED — read https://kubernetes.io/docs/tasks/administer-cluster/configure-upgrade-etcd/ (etcd snapshot) and the chosen database operator docs; backups must include persistent volumes and the KMS key policy.

Baseline checklist (derived, to be validated): namespace PSA enforce=restricted; default-deny NetworkPolicies + explicit allows; non-root read-only root filesystem images pinned by digest; resource requests/limits; PodDisruptionBudgets; encryption at rest for etcd; external secrets store; RBAC least privilege, no cluster-admin for workloads; audit logging; tested restore (RPO/RTO stated).

Provider decision matrix (criteria; weights are an operator decision, scores to be filled after quotes):
| Criterion | Why it matters here |
|---|---|
| EU region availability and data-residency contract terms | GDPR topic 1 |
| Managed K8s with CNI that enforces NetworkPolicy | topic 4 baseline |
| KMS/HSM and etcd secrets encryption support | topic 2 |
| Sub-processor / DPA terms and transparency | Art. 28 |
| Egress to arbitrary SSH targets allowed (port 22 policy, no abuse blocking) | product-critical, UNCONFIRMED per provider |
| Managed Postgres/Redis with PITR | backup/DR |
| Cost model (egress, load balancers, per-node) | budget |
| Portability (no proprietary CRDs), Terraform provider quality | provider neutrality |
| Operational load (managed vs self-run) | team size |
| Certifications on provider side (ISO 27001 etc.; SOC2 not a target now) | procurement |

Decisions: (1) rank and weight criteria; (2) managed vs self-managed K8s; (3) single region vs multi-region; (4) RPO/RTO targets; (5) shortlist 2–3 providers for written quotes and DPA review.

## 5. Per-platform release gating for Flutter clients without CI

Facts:
- Android (https://docs.flutter.dev/deployment/android): upload keystore, `key.properties` kept out of source control, release signing config, `flutter build appbundle` producing `app.aab`; Play App Signing holds the distribution key. Google Play target API (https://developer.android.com/google/play/requirements/target-sdk): from 2026-08-31 new apps and updates must target API 36 (Android 16); extension request to 2026-11-01 mentioned; internal-only permanently private apps are excepted. Re-read before release since dates shift.
- iOS (https://docs.flutter.dev/deployment/ios): requires macOS with Xcode, Apple Developer Program enrolment, explicit App ID, App Store Connect record, signing, unique build number per upload, `flutter build ipa`, upload via Transporter/altool/Xcode, TestFlight internal testing, App Review.
- Desktop and web signing/notarisation requirements (macOS notarisation, Windows code signing, Linux packaging, web hosting/CSP): NOT researched, UNCONFIRMED; read https://docs.flutter.dev/deployment/macos , /windows , /linux , /web.

"Target hardware" definition (proposal, per the release-gate rule that hardware is physical): Android = at least one physical device per supported API-level band plus one tablet if tablets are claimed (emulators are not target hardware); iOS = physical iPhone (and iPad if claimed) on a supported iOS version, built on a Mac; desktop = physical machines per OS (Linux, Windows, macOS); web = real browsers (Chromium, Firefox, WebKit) on physical or hosted-static hardware per the hosted-static class of the constitution gate, since a server-hosted web build is part of the server stack. Without CI, the gate is a local scripted run on connected hardware with machine-written verdict records and a no-worse comparison against the previous build on the same device.

Implications: signing keys and Apple/Google accounts are operator-owned secrets; they belong in the private secrets submodule (encrypted), never in the public tree. An Apple Developer account and a Mac are hard prerequisites for iOS gating — if absent the iOS product is BLOCKED-NO-HARDWARE, not green.

Decisions: (1) which store channels at pre-release (TestFlight / Play internal testing / direct download) — provisional pre-release class permits internal tracks; (2) who holds Apple/Google developer accounts; (3) device inventory purchase/borrow list per platform; (4) whether desktop and web clients are in scope for the first gated release or deferred.

## Not researched / open
SSH certificate primary source, NIST SP 800-57, KMS envelope specifics, EDPB 07/2020 text, GDPR operative Art. 5/44–46 on EUR-Lex, desktop/web store requirements, K8s backup docs, DPIA national lists.
