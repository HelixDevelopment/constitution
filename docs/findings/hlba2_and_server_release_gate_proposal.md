# Proposal — HLBA-2 local build assurance, server release gate, Flutter label rule, scanner exit parsing

**Revision:** 1
**Last modified:** 2026-12-18T00:00:00Z

| Field | Value |
| --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-18T00:00:00Z |
| **Status** | PROPOSAL — not landed; `Constitution.md` is NOT edited by this document |
| **Status summary** | Draft amendment text for §11.4.246 and §11.4.298 after the operator decision of 2026-12-18 that CON-641 (the SLSA L2 precondition of the v74 production tag) is redefined as the HLBA-2 control. Needs independent review (§11.4.142, §11.4.209) and operator sight before any edit to `Constitution.md`. |
| **Issues** | Roadmap-Item: CON-PENDING-SLSA-HOSTED-GAP (placeholder id; the real id is minted by the tracker, §11.4.202) |
| **Fixed** | — |
| **Continuation** | After review: land the text as dated amendment notes, assign the anchor number through the allocator, register the gate rows. |

## Why this exists

SLSA v1.1 (requirements page, isolation strength "Hosted", read 2026-12-18 through a condensing fetch, so quoted "as extracted") defines the Hosted level as "All build steps ran using a hosted build platform on shared or dedicated infrastructure, not on an individual's workstation". Builds of this project are local only (§11.4.156 forbids CI/CD), so the text of §11.4.246, which says "SLSA Build Level 2 ... on hosted tamper-resistant build platform", cannot be met literally and a claim of "SLSA L2" would be a §11.4.6 over-claim. Sources and the unconfirmed parts are in the research notes `research_r2/01_primary_research.md` and `02_constitution_and_plan_changes.md` (kept outside this repository under the plan directory of 2026-12-18; they are not tracked here, so this document restates every fact it relies on).

## Anchor number

The text below is written as a dated amendment note to §11.4.246 and §11.4.298. A new numbered anchor is NOT needed: HLBA-2 refines §11.4.246 and the server gate refines §11.4.298 (extend, never restate, §11.4.227). If review decides a new anchor is required for clause (D) (which is not tied to either existing anchor), its number is `<ANCHOR-TO-BE-ASSIGNED>`: numbers are minted only through the allocator and are never hand-chosen.

## Proposed text

### Amendment note to §11.4.246 (HLBA-2, proposed, dated 2026-12-18)

Operator decision of 2026-12-18 (relayed by the conductor, not verbatim). This note amends §11.4.246 at the SLSA-L2 requirement only and nowhere else.

**(A) HLBA-2 — Helix Local Build Assurance level 2.**

1. Name and meaning. HLBA-2 is a project-defined control set inspired by SLSA Build L2. It is NOT SLSA-conformant and is verified by no external party. Wherever §11.4.246 or a consumer document says "SLSA Build Level 2", it reads "HLBA-2" for builds on a workstation or host that is not a hosted build platform. "SLSA Build L2" stays reserved for a build on a hosted platform and is never claimed without one.
2. Controls, all required.
   (a) The build runs in a rootless podman container (§11.4.161) from a digest-pinned image, on a separate build account that is not the interactive session account, from a clean clone of a commit that is on `main` of every upstream.
   (b) A driver script, kept in the constitution and outside the build steps (the build steps cannot edit it), writes an in-toto Statement (`_type` `https://in-toto.io/Statement/v1`) with `predicateType` `https://slsa.dev/provenance/v1`, whose `builder.id` is a project URI naming the mode `local-rootless` (a platform with modes of different security uses different `builder.id` values), and signs it with a KEY-BASED cosign key (`cosign generate-key-pair`; `cosign attest --key`; verification with `cosign verify-attestation --key`; fail closed). The key is held in a PRIVATE submodule (§11.4.303), encrypted at rest with a passphrase only the operator holds (§11.4.303(D)). Keyless signing needs the Fulcio and Rekor services and a TUF root, whose offline use the Sigstore overview page does not describe (UNCONFIRMED), so keyless signing is treated as unavailable offline and is forbidden for HLBA-2.
   (c) A second, separate account rebuilds from the same commit and the same pinned image and the artifact digests are compared. A mismatch is a FAIL. This is the compensating control for the missing hosted tenant isolation.
3. Honest wording. Every release note and every document that states the assurance says exactly: "local build, provenance signed, independently rebuilt: match yes/no". It never says "SLSA L2" or "SLSA-compliant". A release note whose third field is `no` or absent states that, and the build is not described as HLBA-2.
4. The 2026-12-16 operator decision that SLSA L2 is a precondition of the v74 production tag is satisfied by HLBA-2 per the 2026-12-18 decision and by nothing weaker.
5. Honest boundary (§11.4.6). HLBA-2 detects a build whose output differs between two accounts and a provenance that was altered after signing. It does not detect a malicious commit (§11.4.142), a compromised dependency source, a compromised signing key, or a host compromised in both accounts at once; it proves nothing about build-tool reproducibility beyond the compared digests. If a hosted platform is later adopted, §11.4.246 reverts to SLSA L2 for that platform and HLBA-2 stays as the label of local builds.
6. Consumer record. The consumer's `docs/security/SLSA_LEVEL.md` (or its declared equivalent, §11.4.35) records the current level as `HLBA-2`, `SLSA L1 or none`, or `HLBA-2 not met` with cited evidence; a current level below HLBA-2 needs a tracked item (§11.4.197), as §11.4.246 already requires.

**(C) Flutter and Android reproducibility — "not claimed" label rule.** Flutter's own FAQ does not document reproducible builds, and a third-party report (the F-Droid forum thread on a Flutter app, not opened in full: UNCONFIRMED in detail) names build paths embedded in a generated plugin-registrant file as one cause of differing output. A Flutter, Dart or Android application artifact is therefore not claimed bit-for-bit reproducible. The HLBA-2 third field for such an artifact reads "independently rebuilt: not claimed (SDK-pinned, same-image rebuild compared: result <match yes/no>)". A `not claimed` label is an honest state and not a PASS; an artifact is called reproducible only when two-account digests match and a test shows the match is stable (§11.4.50). It does not count as a failure of the release gate unless the consumer's own policy requires reproducibility for that product.

**(D) Vulnerability-scanner gates parse output, not exit status.** A gate that runs a vulnerability scanner (govulncheck, osv-scanner or an equivalent) decides from the parsed findings. For govulncheck, the JSON, SARIF and OpenVEX formats exit successfully (0) whether or not vulnerabilities exist (pkg.go.dev page, as extracted), so exit 0 proves nothing there. Rules: (1) the gate parses the structured output and counts findings, with a control needle proving the parser sees a known finding (§11.4.273); (2) an empty or unparsable output is BLIND, never clean; (3) a scan in offline mode uses a pre-downloaded database whose download date is recorded and bounded by a declared staleness limit, and a database older than the limit is BLIND (osv-scanner `--offline` with a pre-downloaded database is documented; file-URL databases for govulncheck are UNCONFIRMED and Trivy's offline procedure is UNCONFIRMED until read from its own documentation); (4) a finding the consumer waives follows §11.4.271.

### Amendment note to §11.4.298 (server-software release gate, proposed, dated 2026-12-18)

Operator decision of 2026-12-18 (relayed, not verbatim). This note adds one class to §11.4.298(H) and changes nothing else.

**(B) SERVER-SOFTWARE class.** For a product that is server software with no target hardware of its own:
1. The live target is a DECLARED TOPOLOGY stood up from digest-pinned artifacts (images referenced by digest, §11.4.264) with REAL dependencies (real database, real broker, real downstream services) and no test doubles (§11.4.289). The declaration is consumer DATA (§11.4.35) and names every component and its digest.
2. The §11.4.298(B) live run executes every existing test of the product's suite against that topology, deterministically, and the §11.4.293 no-worse comparison against the previous release's run on the same suite and topology shape is required for `RELEASABLE`.
3. When the topology cannot be stood up (a component missing, a digest unfetchable, a dependency unavailable), the state is `BLOCKED-NO-TARGET` (a new member of the §11.4.298(D) set for this class). It deploys and tags nothing and is never reported as passed.
4. The first-baseline acceptance stays an operator decision (§11.4.298(D)): without a recorded decision the state is `BLOCKED-NO-BASELINE`.
5. Honest boundary: a topology run proves the server behaves on that topology, not on the customer's production environment. It does not relax §11.4.185 manual QA or §11.4.264 build-once-promote.

## Proposed gate deferral rows

Format follows `scripts/gates/gate_ledger_deferrals.tsv` (name, tab, `OWED-GATE-<n>`, tab, contract text). Numbers are NOT chosen here; `<TBD>` is replaced by the allocator at landing. Gate code is a separate work item and is not claimed shipped (§11.4.6, §11.4.227).

| Gate name | Row id | Contract (short) |
| --- | --- | --- |
| `CM-HLBA2-PROVENANCE-SIGNED-AND-REBUILT` | `OWED-GATE-<TBD>` | FAIL when a release record claims HLBA-2 and lacks any of: build in a rootless digest-pinned container on a separate account; a driver-written statement with `predicateType` `https://slsa.dev/provenance/v1` and `builder.id` naming `local-rootless`; a key-based signature that `cosign verify-attestation --key` accepts; a second-account digest comparison. Golden-FALSE: a release note saying `not claimed` honestly. |
| `CM-NO-SLSA-L2-CLAIM-WITHOUT-HOSTED-PLATFORM` | `OWED-GATE-<TBD>` | FAIL when any tracked document or release note says "SLSA L2" or "SLSA Build L2" for a build with no hosted platform recorded; the exact required wording `local build, provenance signed, independently rebuilt: match yes/no` must appear. Control needle required (§11.4.273). |
| `CM-SIGNING-KEYLESS-FORBIDDEN-OFFLINE` | `OWED-GATE-<TBD>` | FAIL when the signing step uses keyless mode or any key not held in the private submodule. |
| `CM-NOT-CLAIMED-LABEL-ON-UNPROVEN-REPRODUCIBILITY` | `OWED-GATE-<TBD>` | FAIL when a Flutter, Dart or Android artifact is labelled reproducible without a stable two-account digest match; golden-FALSE: an honest `not claimed` label. |
| `CM-VULN-SCAN-OUTPUT-PARSED-NOT-EXIT-STATUS` | `OWED-GATE-<TBD>` | FAIL when a scanner gate reads only the exit status of a JSON, SARIF or OpenVEX run, accepts empty output as clean, or accepts an offline database with no recorded date or past its staleness bound. |
| `CM-SERVER-RELEASE-TOPOLOGY-LIVE` | `OWED-GATE-<TBD>` | FAIL when a SERVER-SOFTWARE release lacks a topology declaration with digests, runs against a test double, or reports `RELEASABLE` while a component could not be stood up (must be `BLOCKED-NO-TARGET`). |

Each row needs a paired §1.1 mutation (strip the signature, claim "SLSA L2", switch to keyless, drop the date, run against a fixture server) and a golden-FALSE fixture (§11.4.201).

## Open questions for the operator

1. Does a separate OS account on the same machine satisfy "separate build account" for HLBA-2, or must the second rebuild run on a different host? (The research names "account/host"; the draft says account.)
2. Which release classes may ship with the third field `no` (digest mismatch) or `not claimed` (Flutter)? The draft leaves the policy to the consumer.
3. Is the `BLOCKED-NO-TARGET` name acceptable as an addition to the §11.4.298(D) closed set, or should it reuse `BLOCKED-NO-HARDWARE` with a reason?
4. Should clause (D) (scanner exit parsing) be its own anchor, or a clause of an existing supply-chain anchor? That decides whether an anchor number is requested.
5. UNCONFIRMED research that blocks nothing here but should be read before gate code: cosign tlog and offline flags, Trivy offline database, govulncheck file-URL databases.
