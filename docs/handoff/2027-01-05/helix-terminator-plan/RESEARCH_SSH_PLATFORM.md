# RESEARCH_SSH_PLATFORM — primary-source research for Helix Terminator (SSH access SaaS)

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Access date for every URL: 2026-12-31. Quotes are <=25 words, taken from WebFetch results of that day.
Verdict vocabulary: CONFIRMED (primary page read, claim matches) / STILL-UNCONFIRMED (page unreachable, truncated, or the claim was not on the page; stated as such).
Scope note: RESEARCH_DEDICATED.md (terminal-emulator assumption) is superseded here except for generic PTY/escape-sequence points, which were not re-researched (STILL-UNCONFIRMED in this file).

## 1. SSH protocol and OpenSSH

| # | Item | Source | Evidence | Verdict | Production implication |
|---|------|--------|----------|---------|------------------------|
| 1.1 | Host key must be verified; skipping is MITM-exposed | https://www.rfc-editor.org/rfc/rfc4251.html | "Such usage is vulnerable to man-in-the-middle attacks." (§9.3.4); skipping verification is "NOT RECOMMENDED" (§4.4) | CONFIRMED | ssh-proxy/terminal must never default to accept-any host key. Store and pin per-host fingerprints, require explicit user trust-on-first-use confirmation, alert on change. |
| 1.2 | Algorithm negotiation: strongest first, ability to swap broken algorithms | RFC 4251 §4.4, §9.3.8 | "It is RECOMMENDED that the algorithms be sorted by cryptographic strength, strongest first." | CONFIRMED | Client and proxy keep an explicit allowlist and order; no "accept whatever" fallback. |
| 1.3 | RFC 8308 extension negotiation (ext-info, server-sig-algs) | https://www.rfc-editor.org/rfc/rfc8308.html | "Servers that implement public key authentication SHOULD implement this extension." Client "MUST NOT make any assumptions about the server's public key algorithm support" without it. | CONFIRMED | Needed to avoid SHA-1 ssh-rsa fallback and auth-attempt penalties; the library must advertise ext-info-c. (RFC 8308 itself does not define strict-kex; page says so.) |
| 1.4 | Terrapin prefix truncation; strict KEX countermeasure | https://terrapin-attack.com/ | "a prefix truncation attack targeting the SSH protocol"; strict KEX is "a backwards-incompatible change to the SSH handshake"; affects ChaCha20-Poly1305 and CBC-EtM, not AES-GCM; disclosed 2023-12-18 | CONFIRMED | Require strict-kex on both legs of the proxy where the peer supports it; prefer AES-GCM; test with a Terrapin scanner against ssh-proxy. |
| 1.5 | Current OpenSSH state | https://www.openssh.org/releasenotes.html (openssh.com 301-redirects there) | Page lists 10.7 released 2026-12-28: "fix a remotely-exploitable client side use-after-free" (-O proxy); "The next release will disable by default finite field Diffie-Hellman in the client." Default signature preference now post-quantum hybrids. | CONFIRMED for 10.7 items quoted; older-release details (DSA, ssh-rsa, strict KEX, mlkem) STILL-UNCONFIRMED (only first 100k of 803k chars read) | Pin sshd/bastion images to >=10.7 patch level; track release notes; disable finite-field DH and sub-384-bit ECDH in the algorithm allowlist now. |
| 1.6 | Agent forwarding risk | https://man.openbsd.org/ssh_config#ForwardAgent | "Users with the ability to bypass file permissions on the remote host" can reach the forwarded agent socket; enable with caution | CONFIRMED | Agent forwarding off by default in the product; per-host opt-in, audit-logged; prefer ProxyJump / certificates over forwarding. |
| 1.7 | StrictHostKeyChecking default and known-hosts behaviour | same man page | Default `ask`; "connections to hosts with changed keys are refused" | CONFIRMED | Mirror these semantics: changed key = hard refuse requiring explicit re-trust. |
| 1.8 | SSH certificates | same man page (CertificateFile) | "A corresponding private key must be provided separately in order to use this certificate." | CONFIRMED (client semantics only) | pki-service: short-lived user certs with principals; certificate CA key lives in KMS/HSM. CA design guidance beyond this man page: STILL-UNCONFIRMED (RFC 4253/PROTOCOL.certkeys not fetched). |
| 1.9 | RFC 4252/4253/4254 specifics (auth, transport, channels) | not fetched | — | STILL-UNCONFIRMED | Read §§ on channel window and PTY requests before the terminal-WS design is frozen. |

## 2. Sessions, JWT, tokens

| # | Item | Source | Evidence | Verdict | Implication |
|---|------|--------|----------|---------|-------------|
| 2.1 | Validate alg/issuer/audience; explicit typing; cross-JWT confusion | https://www.rfc-editor.org/rfc/rfc8725.html | "Libraries MUST enable the caller to specify a supported set of algorithms."; "the relying party or application MUST validate the audience value."; "Explicit typing is RECOMMENDED for new uses of JWTs."; substitution mitigations "MUST be employed" | CONFIRMED | Directly explains GAPS G01: a refresh token usable as access token is cross-JWT confusion. Distinct `typ`, distinct audience, mutually exclusive validation rules per token kind. |
| 2.2 | JWT access-token profile | https://www.rfc-editor.org/rfc/rfc9068.html | `typ` "SHOULD be "at+jwt""; resource server "MUST reject any JWT in which the value of "alg" is "none""; required claims iss, exp, aud, sub, client_id, iat, jti | CONFIRMED | Adopt at+jwt, require jti (enables denylist), validate typ at gateway. |
| 2.3 | Refresh-token rotation / PKCE | https://www.rfc-editor.org/rfc/rfc9700.html | "Refresh tokens for public clients MUST be sender-constrained or use refresh token rotation"; "Public clients MUST use PKCE" | CONFIRMED | Flutter clients are public clients: rotate refresh tokens with reuse detection (revoke family on reuse); PKCE for any OAuth/OIDC login. |
| 2.4 | OWASP ASVS 5.0 | https://asvs.owasp.org/ | Current is 5.0.0, stable, published 30 May 2025. Page did not list levels or session/token chapters. | CONFIRMED (version/date); chapter contents STILL-UNCONFIRMED | Use ASVS 5.0 as the checklist baseline; download CSV and bind each requirement to a test before release. |
| 2.5 | OWASP JWT cheat sheet (revocation, storage) | cheatsheetseries.owasp.org JWT_for_Java | page returned only a redirect | STILL-UNCONFIRMED | Re-fetch the canonical JSON_Web_Token cheat sheet. |

## 3. Secrets and credential vault

| # | Item | Source | Evidence | Verdict | Implication |
|---|------|--------|----------|---------|-------------|
| 3.1 | Envelope encryption DEK/KEK | https://cheatsheetseries.owasp.org/cheatsheets/Cryptographic_Storage_Cheat_Sheet.html ; https://docs.cloud.google.com/kms/docs/envelope-encryption | "The Data Encryption Key (DEK) is used to encrypt the data." / "The Key Encryption Key (KEK) is used to encrypt the DEK."; "For this to be effective, the KEK must be stored separately from the DEK."; "Generate a DEK locally." | CONFIRMED | vault-service: per-item (or per-tenant) DEK, wrapped by a KMS-held KEK; KEK never in the DB or env. |
| 3.2 | Authenticated mode; rotation; no reversible passwords | OWASP Cryptographic Storage | "The most commonly used authenticated modes are GCM and CCM, which should be used as a first preference."; rotate on compromise or cryptoperiod end | CONFIRMED | AES-256-GCM with unique nonces; rekey job and test; password hashing for login (not reversible). |
| 3.3 | Secrets management practice | https://cheatsheetseries.owasp.org/cheatsheets/Secrets_Management_Cheat_Sheet.html | "Implement automated rotation for static credentials and cryptographic keys"; "Enforce the principle of least privilege across all secrets infrastructure."; short-lived OIDC tokens for pipelines | CONFIRMED | Replace sealed-secret scaffolds with real workload identity; automate rotation; audit every secret read. |
| 3.4 | Zero-knowledge vault designs | no primary source fetched | — | STILL-UNCONFIRMED | Decision needed: server-side-encrypted (KMS) vs client-side zero-knowledge. Zero-knowledge conflicts with server-side session sharing and AI features; research OPAQUE/SRP and cite primary before choosing. |
| 3.5 | Terraform state holds secrets | https://developer.hashicorp.com/terraform/language/state/sensitive-data | "Terraform stores your state in a plaintext file, which includes any secret values you defined in your configuration." | CONFIRMED | Remote encrypted backend with locking and restricted IAM; never commit tfstate. |

## 4. Multi-tenancy, audit, recording

| # | Item | Source | Evidence | Verdict | Implication |
|---|------|--------|----------|---------|-------------|
| 4.1 | Tenant isolation rules | https://cheatsheetseries.owasp.org/cheatsheets/Multi_Tenant_Security_Cheat_Sheet.html | "Treat client-supplied tenant identifiers as selectors only."; "Do not serve ordinary tenant-scoped requests through a privileged connection."; "Generate unique encryption keys per tenant where required." | CONFIRMED | tenant id from verified token claim only; Postgres RLS with non-owner app role; per-tenant DEK/KEK; per-tenant rate limits (noisy neighbour). |
| 4.2 | Logging requirements | https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html | "Build in tamper detection so you know if a record has been modified or deleted."; secrets and keys must not be logged; "Synchronize time across all servers and devices." | CONFIRMED | Audit log is append-only with hash chain and external anchor; log redaction tests; NTP/chrony in all nodes. |
| 4.3 | SOC 2 / ISO 27001 control mapping | ISO page returned 403; AICPA not fetched | — | STILL-UNCONFIRMED | Treat as owed: obtain current ISO/IEC 27001 edition (2022 expected, UNVERIFIED) and AICPA TSC mapping before claiming compliance; claims "SOC 2 ready" are banned until then. |
| 4.4 | NIST SP 800-92 Rev.1 log management | csrc.nist.gov URL | HTTP 404 | STILL-UNCONFIRMED | Locate correct URL. |
| 4.5 | Session recording requirements | no primary source specific to SSH recording (asciicast, retention, legal consent) | — | STILL-UNCONFIRMED | Define: encryption at rest per tenant, retention policy, consent banner, access audit, tamper-evident hash of each recording. |

## 5. Billing (Stripe)

| # | Item | Source | Evidence | Verdict | Implication |
|---|------|--------|----------|---------|-------------|
| 5.1 | Webhook verification | https://docs.stripe.com/webhooks | Verify `Stripe-Signature` with the `whsec_` secret; raw body required; default tolerance 5 minutes; "Don't use a tolerance value of `0`."; use constant-time comparison; allowlist Stripe IPs | CONFIRMED | billing-service: raw-body verification test, tolerance 300s, secret roll procedure with the 7-day overlap. |
| 5.2 | Duplicates, ordering, retries | same | "logging the event IDs you've processed, and then not processing already-logged events"; no ordering guarantee; live-mode retries for up to three days | CONFIRMED | Unique index on processed event id; handlers order-independent; queue then 2xx quickly. |
| 5.3 | Idempotency keys | https://docs.stripe.com/api/idempotent_requests | keys up to 255 chars; v1 keys removed after at least 24 hours; reuse with different parameters errors | CONFIRMED | Send Idempotency-Key on every POST, derived from our own operation id; persist it with the operation. |
| 5.4 | PCI scope | https://docs.stripe.com/security/guide | Low-risk integrations keep card data off your servers; otherwise "more than 300 security controls"; TLS 1.2+ | CONFIRMED | Use Stripe-hosted Checkout/Elements only; never accept PAN in any service; gate: no card-data fields in any proto or DB schema. |

## 6. Flutter client

| # | Item | Source | Evidence | Verdict | Implication |
|---|------|--------|----------|---------|-------------|
| 6.1 | dartssh2 | https://pub.dev/packages/dartssh2 | v4.6.0, MIT, verified publisher; `onVerifyHostKey` callback with SHA256 fingerprint; `SSHKnownHosts` incl. `@revoked`, `@cert-authority`; `mlkem768x25519-sha256` default; certificates supported; web needs own transport | CONFIRMED | Viable; must wire host-key callback to the pinned store (no auto-accept). Agent forwarding not mentioned (STILL-UNCONFIRMED). Web build needs a WS bridge via terminal/ssh-proxy. |
| 6.2 | xterm.dart | https://pub.dev/packages/xterm ; /changelog | v4.0.0, MIT, last release 2024-02-27 ("Updated for Flutter 3.19"); platforms Android/iOS/Linux/macOS/web/Windows | CONFIRMED | Last release ~22 months old: maintenance risk. Plan: vendor/fork under §11.4.305 with a tracked item, run fuzz on escape sequences, keep Flutter version pinned and tested. |
| 6.3 | App-store rules specific to SSH apps | not fetched | — | STILL-UNCONFIRMED | Apple/Google policy review owed (guideline text for terminal/remote-access apps). |

## 7. Signing, notarization, packaging

| # | Item | Source | Evidence | Verdict | Implication |
|---|------|--------|----------|---------|-------------|
| 7.1 | Android signing | https://developer.android.com/studio/publish/app-signing | Play App Signing required for new apps; upload key separate from app signing key; "you cannot retrieve a copy of your app's signing key"; key validity must end after 22 October 2033; keep signing info out of build files | CONFIRMED | Use Play App Signing + AAB; upload key in the private submodule (§11.4.303); no keystore passwords in gradle files. |
| 7.2 | macOS notarization | Apple page returned title only | Workflow (Developer ID, hardened runtime, `--timestamp`, notarytool, stapler) is from model knowledge, not the page | STILL-UNCONFIRMED | Re-verify against Apple docs before wiring CI-less local release script. |
| 7.3 | Windows/iOS/Linux packaging | not fetched | — | STILL-UNCONFIRMED | Owed. |

## 8. Infrastructure and supply chain

| # | Item | Source | Evidence | Verdict | Implication |
|---|------|--------|----------|---------|-------------|
| 8.1 | Pod Security Standards Restricted | https://kubernetes.io/docs/concepts/security/pod-security-standards/ | "Containers must be required to run as non-root users."; seccomp must be set to RuntimeDefault or Localhost; "Containers must drop `ALL` capabilities, and are only permitted to add back the `NET_BIND_SERVICE` capability."; allowPrivilegeEscalation false | CONFIRMED | Enforce namespace label `pod-security.kubernetes.io/enforce: restricted` for all 25 services; ssh-proxy exceptions need recorded waivers. |
| 8.2 | CIS Kubernetes Benchmark | https://www.cisecurity.org/benchmark/kubernetes | Version 2.1.0 listed among recent versions; control text not on page | CONFIRMED (version listing); controls STILL-UNCONFIRMED | Run kube-bench against the target cluster version; map failures to items. |
| 8.3 | SLSA | https://slsa.dev/spec/v1.1/levels | "Build L2: Forging the provenance or evading verification requires an explicit attack"; page says v1.1 is retired, "Version 1.2 is the current version." | CONFIRMED | Target v1.2 Build L2 (matches §11.4.246); pin to the current spec, not v1.1. |
| 8.4 | Helm, Terraform security baselines beyond state | not fetched | — | STILL-UNCONFIRMED | Owed: chart linting (kubeconform/trivy config), provider pinning. |

## 9. Operational readiness

| # | Item | Source | Evidence | Verdict | Implication |
|---|------|--------|----------|---------|-------------|
| 9.1 | SLI/SLO/error budget | https://sre.google/sre-book/service-level-objectives/ | SLO is "a target value or range of values for a service level that is measured by an SLI."; "Start with a looser target and tighten it over time."; error budget replaces 100% | CONFIRMED | Define SLIs for ssh connect success, terminal latency, auth, billing webhook; budgets drive release decisions. |
| 9.2 | Incident response | https://csrc.nist.gov/pubs/sp/800/61/r3/final | Rev.3 published April 2025, built on CSF 2.0 | CONFIRMED | IR runbook aligned to Rev.3; table-top exercise evidence. |
| 9.3 | Backup/restore, DR | no primary source fetched | — | STILL-UNCONFIRMED | Need tested restore (PITR) as evidence, not a document. |

## 10. Prioritized production requirements (25) with machine-checkable oracles

GAPS mapping uses G-numbers from GAPS.md. "new" = not covered by an existing gap.

| P | # | Requirement | Oracle (machine-checkable) | GAPS |
|---|---|-------------|----------------------------|------|
| P0 | R01 | Access tokens carry typ `at+jwt`, distinct audience; refresh token rejected as access at every service | Table-driven test over all 25 services' auth middleware: feed refresh token, expect 401; fail if any service accepts | G01 |
| P0 | R02 | JWT alg allowlist, `none` rejected, iss/aud/exp validated | Unit tests with forged tokens (alg none, wrong aud, expired) against shared validator; grep gate: no `ParseUnverified` outside tests | G01 |
| P0 | R03 | Refresh rotation with reuse detection, family revocation | Integration test: use old refresh twice, second call revokes the family and later access calls fail | G01 |
| P0 | R04 | SSH host keys pinned; unknown key needs explicit confirm; changed key refused | Live test against a real sshd container: swap host key, expect connect refusal and audit event; static gate forbids `InsecureIgnoreHostKey`/auto-accept callback | G16, G05 |
| P0 | R05 | Algorithm allowlist (no CBC, no ssh-rsa SHA-1, no finite-field DH, no <384-bit ECDH) and strict-kex | `ssh-audit` (or equivalent) run against ssh-proxy listener and an outbound handshake capture: zero fail findings | G16, new |
| P0 | R06 | Agent forwarding off by default, per-host opt-in, audited | Config test plus integration: session without opt-in exposes no agent channel; audit record exists when enabled | G16 |
| P0 | R07 | Vault uses envelope encryption, KEK in KMS, DEK per item/tenant | Test: DB dump contains no plaintext and no KEK; rotate KEK, all items still decrypt; key id stored per record | G13, new |
| P0 | R08 | No secrets in repo, private-submodule rule enforced | Secret scanner with control needle over tree and history returns zero; private submodule visibility read-back is PRIVATE | G13 |
| P0 | R09 | Tenant isolation: tenant from token only, Postgres RLS, non-owner app role | Cross-tenant test suite: tenant A token requesting tenant B ids returns 404/403 on every resource route; `\d+` shows RLS enabled on every tenant table | new |
| P0 | R10 | Stripe webhook: raw-body signature verification, 300 s tolerance, processed-event unique index | Replay test (old timestamp rejected), duplicate event processed once, tampered body rejected; DB unique constraint present | G16, G13 |
| P0 | R11 | Stripe API calls carry idempotency keys derived from operation id | Wire-capture test of billing-service POSTs: every POST has Idempotency-Key; retry yields identical single charge | G16 |
| P0 | R12 | No card data (PAN) handled in any service or schema | Schema/proto grep gate for pan/card_number fields; HTTP fuzz of billing routes shows no PAN accepted | G13 |
| P0 | R13 | Gateway has zero 501 routes for the declared API; every route has a handler test | OpenAPI-vs-router diff gate: no 501, every operation has a live test hit | G05 |
| P1 | R14 | Tamper-evident audit log (hash chain + external anchor), covers auth, vault read, session start/stop, admin | Verifier tool detects deleted/reordered entry in a mutated copy; anchor cross-check catches truncation | G15, G17, new |
| P1 | R15 | Session recording encrypted per tenant, with retention and hash | Recording file decrypts only with tenant key; hash recorded in audit; retention job deletes expired items | new |
| P1 | R16 | Logs never contain secrets, keys, tokens, or terminal payloads | Canary-secret test: inject unique canary through login/vault/terminal, grep all service logs and traces for it: zero hits | G15 |
| P1 | R17 | PTY/escape-sequence safety in terminal WS and client (title/OSC/clipboard abuse bounded) | Fuzz corpus of hostile escape sequences against xterm.dart widget and WS relay: no crash, no clipboard write without confirmation | G10 |
| P1 | R18 | Pod Security `restricted` enforced on all workloads | `kubectl` dry-run/`kubeconform` + policy test: every Deployment has runAsNonRoot, seccomp RuntimeDefault, drop ALL, no privilege escalation | G07 |
| P1 | R19 | Default-deny NetworkPolicy and mTLS between services | Live cluster probe: pod-to-pod calls not in allowlist time out; plaintext call to a service port rejected | G07 |
| P1 | R20 | Images pinned by digest, scanned, signed; SLSA v1.2 Build L2 provenance verified | `cosign verify` and `slsa-verifier` pass on release artifact; trivy shows zero critical; docs/security/SLSA_LEVEL.md present | G09 |
| P1 | R21 | Terraform state remote, encrypted, locked; no secrets in plan output | Backend config check gate; secret canary absent from plan logs | G07 |
| P1 | R22 | SLOs defined and measured (connect success, latency, auth, webhook lag) with alert rules | Prometheus rule files exist and a synthetic probe produces SLI series; `promtool test rules` passes | G15, G08 |
| P1 | R23 | Runbooks with executed drills: cert rotation, key rotation, failover, PITR, incident response | Each runbook has a dated drill record with machine log; PITR restore test restores a canary row | G08 |
| P2 | R24 | Signed releases per platform: Android AAB via Play App Signing, macOS notarized+stapled, Windows signed; keys in private submodule | `apksigner verify`, `spctl --assess`, signtool verify on artifacts; no keystore password in build files (grep gate) | G14, G13 |
| P2 | R25 | Release gate: live run of full suite on connected hardware/targets with no-worse comparison per product; xterm.dart/dartssh2 maintenance and licence tracked | §11.4.298 gate record `RELEASABLE` per product; dependency register has verdicts for dartssh2 (MIT) and xterm (MIT, last release 2024-02-27) | G02, G03, G09, G10 |

Residual unmapped gaps from GAPS.md in this file: G04 (branch hygiene), G06 (open-design fork route), G11/G12 (docs, tracker) are process items not driven by external research; they remain governed by the constitution anchors named there.

## 11. Open research owed (all STILL-UNCONFIRMED above)
SOC 2/ISO 27001 mapping text; zero-knowledge vault primary sources; OpenSSH older-release details; RFC 4252-4254 channel/PTY details; JWT cheat-sheet; Apple/Google/Windows packaging rules; Helm/CIS control text; backup/DR guidance; NIST SP 800-92 correct URL.
