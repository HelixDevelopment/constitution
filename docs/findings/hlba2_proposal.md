# Proposal — HLBA-2 local build assurance (amendment note to §11.4.246)

**Revision:** 3
**Last modified:** 2026-12-19

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-18 |
| Last modified | 2026-12-19 |
| Status | draft |
| Status summary | PROPOSAL, not landed: `Constitution.md` is NOT edited by this document. Revision 3 is a structural rebuild after two NO-GO rounds (R1-01 to R1-20, R2-01 to R2-25): the document is split (server class and scanner text moved to their own proposals), every rule is stated once, every control names its enforcement, and every gate reads a structural field. Needs independent re-review (§11.4.142, §11.4.209) and operator sight before any edit to `Constitution.md`. |
| Issues | Roadmap-Item: CON-641 (the tracker row for the SLSA-L2 gap; this document is its proposal text, not its closure) |
| Issues summary | CON-641 stays open: nothing here builds, signs or verifies anything. |
| Fixed | — |
| Fixed summary | — |
| Continuation | After re-review: land the text between the two marker lines as one dated amendment note, following [Landing steps](#landing-steps); then the operator confirms the INTERPRETATION items. |

## Table of contents

- [Why this exists](#why-this-exists)
- [Class inventory and how each class is closed](#class-inventory-and-how-each-class-is-closed)
- [Marks and decision sources](#marks-and-decision-sources)
- [Numbers](#numbers)
- [Proposed text: HLBA-2 (amendment note to §11.4.246)](#proposed-text-hlba-2-amendment-note-to-114246)
  - [Terms](#terms)
  - [Clauses](#clauses)
- [Control-to-enforcement table](#control-to-enforcement-table)
- [Proposed gate rows and reconciliation with registered deferrals](#proposed-gate-rows-and-reconciliation-with-registered-deferrals)
- [Notes for the CON-641 item (not constitution text)](#notes-for-the-con-641-item-not-constitution-text)
- [Landing steps](#landing-steps)
- [Open questions for the operator](#open-questions-for-the-operator)
- [Disposition of the round-2 findings](#disposition-of-the-round-2-findings)

## Why this exists

SLSA v1.1 defines the "Hosted" isolation strength as "All build steps ran using a hosted build platform on shared or dedicated infrastructure, not on an individual's workstation" (slsa.dev/spec/v1.1/requirements, read in review round 1, evidence E9; applies to L2 and L3). §11.4.246 says "SLSA Build Level 2 ... on hosted tamper-resistant build platform". The repository's own record, `docs/security/SLSA_LEVEL.md`, measures it at SLSA Build L0 (CON-641; sub-gaps CON-649, CON-650): no hosted platform, no provenance, no SBOM. All builds are local. A claim of "SLSA L2" for a local build would be a §11.4.6 over-claim. INTERPRETATION (UNCONFIRMED by the operator): §11.4.156 forbids provider automation triggered by push, schedule or dispatch; whether a manually invoked hosted builder is allowed is not decided by that text, so "§11.4.246 cannot be met literally" is the author's reading, not a fact. The research notes this grew from were kept outside this repository; every fact relied on is restated here with its source.

## Class inventory and how each class is closed

Rounds 1 and 2 found 45 findings that fall into six classes; each recurred at a sibling location after a point fix. Revision 3 closes a class by a construction rule, then re-derives every clause under that rule instead of patching the clause that was named.

| Class | Instances | Closure by construction in this revision |
| --- | --- | --- |
| K1. A gate fires on its own golden-FALSE fixture or on a literal token (§11.4.201(1), (7)(a)) | R1-19, R2-05, R2-17 | No gate reads prose. Every gate reads one FIELD of a machine-written record (the assurance record, the run record, the consumer record's `Current assurance` row). The human-readable line is rendered FROM the record, so the record is the claim and the line is a carrier. Every gate row names a golden-FALSE-with-carrier fixture that contains the forbidden token in prose and a record that does not claim. |
| K2. Text refers to a rule that is not in the text | R2-01, R2-13 | A rule is stated once, in [Clauses](#clauses), as an operative sentence. Nothing says "the reading rule applies" without the sentence being in the same block; no clause cites a clause of another anchor that its own text forbids citing. A reference check at the end of [Landing steps](#landing-steps) resolves every cited clause letter. |
| K3. Contradiction between clauses or between a clause and canon | R1-01, R1-06, R2-02, R2-06 | Each value, state and location has exactly one definition (the [Terms](#terms) section and the assurance record). The value table says what each value allows in every release class, with no class allowance. Canon texts relied on (§11.4.246, §11.4.290(G), §11.4.264, §11.4.303) were re-read for this revision and are quoted verbatim or paraphrased without quotation marks. |
| K4. A control is stated without its enforcement | R1-04, R2-04, R2-06, R2-19 | The [Control-to-enforcement table](#control-to-enforcement-table) maps each control to the record field and gate that enforce it, or says in the same row that it is UNENFORCED and which OWED row tracks it. Controls that can be made structural are made structural (the signing step runs in a container with no network, so "no public log" does not depend on a flag). |
| K5. Repository-specific text inside a universal anchor | R1-07, R2-03 | Everything about this repository (its subject, CON-649, CON-650, the SBOM, the v74 tag) is in [Notes for the CON-641 item](#notes-for-the-con-641-item-not-constitution-text). Only the text between the two marker lines is proposed for landing. |
| K6. Scope creep of one document over several subjects | R1-09, R1-12, R2-07 | The server-software class and the scanner text are separate proposals with their own revision, findings and landing (`server_software_release_class_proposal.md`, `scanner_exit_parsing_proposal.md`). This document proposes one amendment note to one anchor. |

## Marks and decision sources

- **RECORDED** — an operator decision whose record exists. The decision of 2026-12-18 that CON-641 is redefined as the HLBA-2 control, with the wording "local build, provenance signed, independently rebuilt: match yes/no", is recorded in the conductor's session memory (operator decisions 2026-12-18, entry dated 20:45) and relayed, not verbatim. No tracked file holds it: `docs/requests/history.md` has no entry after 2026-12-09 (gap tracked as CON-645). A tracked decision record is OWED.
- **INTERPRETATION (UNCONFIRMED)** — the author's reading; it binds nothing until the operator confirms it (§11.4.66). Each is also listed in [Open questions](#open-questions-for-the-operator).
- **UNCONFIRMED** — a technical fact not established by a captured read or run.
- **MEASURED** — read or run in this session; the command is named.

What rests on the RECORDED decision: the name, the two-account independent rebuild and the two values `match yes` and `match no`, scoped to the v74 tag precondition. INTERPRETATION (UNCONFIRMED), each listed as an open question: the third value `not claimed (<reason>)`, the third (driver) account, the verifier seam, the fleet-wide scope, and every technical control of (b) to (g).

## Numbers

No new numbered anchor is proposed: HLBA-2 refines §11.4.246 (extend, never restate, §11.4.227). No allocator exists in the tracked tree for anchor numbers or OWED-GATE ids. OWED-GATE ids are the next free rows of `scripts/gates/gate_ledger_deferrals.tsv` at landing (OWED-GATE-212 was the latest when this was written; re-read at landing). If review decides a new anchor is needed, its number is the next free §11.4.N at landing, checked against `Constitution.md`.

## Proposed text: HLBA-2 (amendment note to §11.4.246)

Only the text between the lines `BEGIN PROPOSED TEXT` and `END PROPOSED TEXT` is proposed for `Constitution.md`. Everything else in this document is review material.

BEGIN PROPOSED TEXT

### Terms

- **Hosted platform**: a build platform as defined by the SLSA v1.1 isolation requirement quoted above. Not a workstation or a host the project administers as a workstation.
- **Subject**: one artifact of a release (a package, a binary, a flashing image, an OCI archive of a container image, a set of rendered documents) identified by its name and sha256.
- **Accounts** (OS accounts of one host or of several): the BUILD account builds; the REBUILD account rebuilds; the DRIVER account owns the driver script, the signing key and the comparison step. The three are distinct. The DRIVER account's comparison step is the VERIFIER seam (§11.4.240, §11.4.249): it writes the comparison record and never builds a subject.
- **Assurance record**: one machine-written record per subject (§11.4.262), written by the verifier seam, with the fields `subject`, `subject_sha256`, `assurance` (closed set: `hlba2-met`, `hlba2-mismatch`, `not-claimed`), `reason` (required exactly when `assurance` is `not-claimed`, free text of at least one sentence), `comparison_record_sha256`, `rebuild_attempts`, and `independence_tier` (the §11.4.240(F) tier achieved: `instance`, `model` or `capability`).
- **Rendered line**: the one release-note line of a subject, produced by the verifier seam from its assurance record by the following templates and by no other path: for `hlba2-met`, `Local build assurance (HLBA-2), <subject>: provenance signed, independently rebuilt: match yes`; for `hlba2-mismatch`, `Local build assurance, <subject>: independent rebuild MISMATCH, release blocked`; for `not-claimed`, `Local build assurance, <subject>: not claimed (<reason>)`.

### Clauses

**(A) HLBA-2 — Helix Local Build Assurance level 2.**

1. **Name, scope and reading rule.** HLBA-2 is a project-defined control set inspired by SLSA Build L2. It is NOT SLSA-conformant and no external party verifies it. READING RULE: where §11.4.246, or any carrier of its SLSA-L2 requirement, requires SLSA Build Level 2 and the build ran on no hosted platform, that requirement is met only if every subject of the release has an assurance record with `assurance = hlba2-met` and controls (a) to (g) held for it. If any subject has `hlba2-mismatch` or `not-claimed`, or has no record, the requirement is NOT met, exactly as for a build with no provenance. This note adds no allowance for an unmet requirement in any release class; §11.4.246's own text ("CURRENT below L2 without tracked item is violation", "Non-compliance is a release blocker") and §11.4.290(G) ("A gate that FAILs on an artifact carrying the fix is contrary evidence (D) and blocks as before") apply unchanged. "SLSA Build L2" stays reserved for a build on a hosted platform and is never recorded for a local build. HLBA-2 does not touch the REPRODUCIBLE and HERMETIC requirements, the prohibition of `--skip-reproducibility`, or any other part of §11.4.246.
2. **Value semantics.** `hlba2-met`: the controls held and the digests matched. `hlba2-mismatch`: the independent rebuild produced a different digest; this is a REPRODUCIBLE failure of §11.4.246 and blocks the release in every release class; the only route past it is a §11.4.271 waiver (rostered non-producer authoriser, unelapsed expiry, tracked item), which this note does not create or presume, and §11.4.290(G) release classes give no allowance. `not-claimed`: HLBA-2 is not asserted for the subject, with a reason; the requirement of (A)(1) is not met for it, and this note decides nothing about whether a release may ship with it (open question 2).
3. **Controls, all required for `hlba2-met`.**
   (a) *Build.* The BUILD account builds in a rootless podman container (§11.4.161) from a digest-pinned image, from a clean clone of a commit that is on `main` of every upstream (§11.4.288). The clone does not initialise the private submodule of §11.4.303; the run record carries the output of `git submodule status` for the clone, in which that submodule shows as not initialised.
   (b) *Provenance and signature.* The driver script (kept in the constitution, outside the build steps) writes the SLSA provenance v1 predicate and signs it as a bundle for the subject with a key-based cosign key, inside a signing container (control (e)). For every subject, an image included (its subject is the OCI archive file the build produced), the commands are `cosign attest-blob --key <private key> --type slsaprovenance1 --predicate <predicate file> --bundle <bundle file> <subject file>` and `cosign verify-blob-attestation --key <public key> --type slsaprovenance1 --bundle <bundle file> --check-claims --rekor-threshold=0 --timestamp-threshold=0 <subject file>`. Registry-based `cosign attest` is not used: it needs a registry. Required predicate contents, each checked by the gate against the actual subject: `buildDefinition.buildType` (a project URI), `buildDefinition.externalParameters` (the source URI and commit, the pinned image digest, the entry command), `runDetails.builder.id` equal to the single value the consumer declares as DATA for the `local-rootless` mode (the gate compares by string equality; no id of another mode is reused: SLSA provenance v1, "each mode MUST have a different `builder.id`", evidence E9), and an invocation identity that is a pseudonymous role name and a start time, never an OS account name or a host name. The statement's `subject` digest is derived by cosign from the subject file; the gate recomputes the sha256 of the subject file and requires equality.
   (c) *Independent rebuild.* The REBUILD account rebuilds from the same commit and the same pinned image, and the digests are compared. Every rebuild attempt is recorded and counted (§11.4.264(F)). A mismatch is a FAIL that a later match does not erase without an established root cause (§11.4.102) recorded on the item; retrying until the digests match is forbidden. The rebuild's output is never shipped, promoted or signed (§11.4.264(A)) and is discarded after the comparison. The comparison record is written by the verifier seam, never by the BUILD or REBUILD account.
   (d) *Isolation.* The driver script and the signing key are owned by the DRIVER account, are never mounted into a build or rebuild container, and the driver file is read-only to the BUILD account. The encrypted key at rest lives in the private submodule (§11.4.303(A), (D)); the DRIVER account decrypts it only at signing time, into memory or a 0600 file in a 0700 tmpfs directory, removed after the step (§11.4.303(D)). Each signing is operator-attended or uses an operator-provided agent or keyring (§11.4.303(D)); the key passphrase is never in an environment variable (`COSIGN_PASSWORD` is never set) or a file, and an agent never types it. The public key is published in the repository at a path the consumer declares as DATA (§11.4.35); verifiers use only that copy.
   (e) *No network, no public log, by construction.* Signing and verification run in a rootless container started with no network (`--network none`) by the DRIVER account, with the subject, the predicate and the key material mounted and nothing else. No public Sigstore service (Fulcio, Rekor, a timestamp authority) is therefore reachable, whatever flags are set, and keyless signing is unavailable and forbidden for HLBA-2. Uploading to a public transparency log is forbidden for a build of a private repository (§11.4.303; what such an entry discloses is UNCONFIRMED here, so the conservative reading is forbidden). The two threshold flags of (b) are set to 0 because no log entry can exist; the flag text of the pinned binary is: "Set to 0 to skip transparency log verification, to be used when an artifact signature has not been uploaded to the transparency log. Artifacts cannot be publicly verified when not included in a log", so the transparency log is not a trust root in this mode, which is why (d) and the digest comparison of (c) matter. If the first run of (g) shows that verification needs a trusted root offline, a pinned local trusted-root file is passed with `--trusted-root` and that flag joins (b).
   (f) *Verifier independence.* The comparison record states the §11.4.240(F) tier achieved. On a host where the DRIVER account cannot be separated by a host-level access-control boundary from the BUILD account's rights, the honest value is `instance`, never `capability`.
   (g) *Version pin and first run.* The cosign version is pinned by the consumer as DATA. A flag named in (b) or (e) is valid only if it is present in the `--help` text of the pinned binary, checked by the gate. Until one sign-and-verify run with the pinned version and exactly these commands is captured in the signing container without network (command, exit status, verification output, sha256 of the bundle), controls (b) and (e) are UNCONFIRMED, no assurance record may carry `hlba2-met`, and HLBA-2 is "not met" by definition.
4. **Honest wording from the record.** Every release note and every document that states the build assurance of a subject contains exactly one rendered line for that subject (one line per subject; a release with several subjects has several lines, each naming its subject), produced from the record and by the templates of Terms. The rendered line is a carrier: no gate reads it as a claim. A line that is not equal to the rendering of its record, or a subject with no record, is a defect of the rendering gate, not a claim. The text never says "SLSA L2" or "SLSA-compliant" for a local build.
5. **Honest boundary (§11.4.6).** HLBA-2 detects a build whose output differs between two accounts, and a provenance altered after signing. It does not detect a malicious commit (§11.4.142), a compromised dependency source, a compromised signing key, or a host compromised in all accounts at once, and it proves nothing about build-tool reproducibility beyond the compared digests. Accounts on one host share the kernel and disks (open question 1). If a hosted platform is later adopted, §11.4.246 reverts to SLSA L2 for that platform and HLBA-2 stays the label of local builds.
6. **Operator-owned prerequisites.** The distinct accounts, the subordinate user and group ID ranges for rootless podman under them, and the private-submodule key location are host changes an agent may not make (§11.4.240(F), §12). Until the operator makes them, no assurance record may carry `hlba2-met`.
7. **Consumer record.** The consumer's `docs/security/SLSA_LEVEL.md` (or its declared equivalent, §11.4.35) carries in its metadata table the row `Current assurance` with one value of the closed set `SLSA L0`, `SLSA L1`, `SLSA L2 (hosted)`, `HLBA-2`, `HLBA-2 not met`, and, where the value is `SLSA L2 (hosted)`, a row `Hosted platform` naming the platform and the evidence. A value below the §11.4.246 minimum needs a tracked item (§11.4.197), as §11.4.246 already requires.

END PROPOSED TEXT

## Control-to-enforcement table

| Control | Enforced by | Field or evidence read | Where not enforced |
| --- | --- | --- | --- |
| (a) rootless digest-pinned build, clean clone of a `main` commit, private submodule not initialised | `CM-HLBA2-PROVENANCE-SIGNED-AND-REBUILT` | run record: container runtime mode, image digest, commit id and its presence on every upstream, `git submodule status` output hash | Whether the record is truthful is the verifier seam's honesty (§11.4.240(F), §11.4.268 owed). |
| (b) predicate fields, signature, subject digest | same gate | the bundle (verified by the pinned binary), the predicate fields, the recomputed subject sha256 | none beyond (g). |
| (c) rebuild attempts, no erase, output never shipped, verifier-written record | same gate | `rebuild_attempts`, the root-cause reference on a mismatch-then-match, the record writer role | none. |
| (d) isolation: owners, modes, mounts, no `COSIGN_PASSWORD`, key location | `CM-SIGNING-NO-KEYLESS-NO-PUBLIC-LOG` | run record: owner and mode of driver and key, container mount list, environment names (not values), key path inside the private submodule | Operator attendance at signing is not machine-checkable: UNENFORCED, tracked as the OWED row of that gate. |
| (e) no network, no public log | same gate | run record: container network mode `none` for the signing and verification containers, no keyless flag | none. |
| (f) independence tier | `CM-HLBA2-PROVENANCE-SIGNED-AND-REBUILT` | `independence_tier` field; `capability` requires a recorded host boundary | none. |
| (g) version pin, first run | same gate | pinned version vs `cosign version`; each flag present in `--help` of the pinned binary; the captured first-run record | none. |
| rendered line = record | `CM-ASSURANCE-LINE-RENDERED-FROM-RECORD` | record fields vs the rendered line of the release note | none. |
| `Current assurance` row | `CM-NO-SLSA-L2-CLAIM-WITHOUT-HOSTED-PLATFORM` | the row and, for `HLBA-2`, the latest record of every subject | none. |

## Proposed gate rows and reconciliation with registered deferrals

Format follows `scripts/gates/gate_ledger_deferrals.tsv` (name, tab, `OWED-GATE-<n>`, tab, contract text). Ids are assigned at landing. Gate code is a separate work item and is not claimed shipped (§11.4.6, §11.4.227).

| Existing row | Disposition |
| --- | --- |
| `CM-SLSA-L2-PROVENANCE-VERIFIED` (OWED-GATE-050, "blocked: requires a hosted tamper-resistant build platform emitting attestations") | KEPT, unchanged: it stays the contract for a hosted-platform build. The reading rule lets HLBA-2 satisfy the SLSA-L2 requirement only for a non-hosted build; nothing is retired, so no removal citation is needed. The HLBA-2 gate below is its non-hosted sibling and reuses its field-check helper when that exists. |
| `CM-BUILD-REPRODUCIBILITY` (OWED-GATE-008, two independent builds of identical source yield byte-identical artifacts or an accounted diff-set) | KEPT, unchanged and not relaxed. The HLBA-2 digest comparison is one instance of it; the HLBA-2 gate calls the same comparison and adds the account-pair and no-retry rules. |

| Gate name | Contract |
| --- | --- |
| `CM-HLBA2-PROVENANCE-SIGNED-AND-REBUILT` | Triggers on an assurance record whose field `assurance` equals `hlba2-met`, and on no other input. FAIL when, for that record, any of controls (a), (b), (c), (f), (g) of the proposed text is not shown by the run record as the Control-to-enforcement table states. Golden-TRUE: each control missing in turn. Golden-FALSE-with-carrier: a release note whose prose says "HLBA-2 was not claimed for the document set" together with a record whose `assurance` is `not-claimed`; and a record whose `assurance` is `hlba2-mismatch` (blocked by the release seam, not by this gate). Control needle (§11.4.273): a known-good recorded run is seen as PASS by the same parser. |
| `CM-ASSURANCE-LINE-RENDERED-FROM-RECORD` | FAIL when a subject of a release has no record, a record's `assurance` is outside the closed set, `reason` is missing for `not-claimed`, the release note's line differs from the rendering of its record, or a record was written by the BUILD or REBUILD account. Golden-FALSE-with-carrier: a release note with a free-text paragraph that names HLBA-2 and SLSA L2 beside correct rendered lines. |
| `CM-NO-SLSA-L2-CLAIM-WITHOUT-HOSTED-PLATFORM` | FAIL when the `Current assurance` row of the consumer record says `SLSA L2 (hosted)` and its `Hosted platform` row is empty, or says `HLBA-2` while the latest record of any subject is not `hlba2-met`. It reads those rows only. A mention of "SLSA L2" anywhere else (anchor text, OWED-GATE-050's row, `SLSA_LEVEL.md` prose, a tracker title, this proposal) is a carrier and MUST NOT fire it (§11.4.201(1), (7)(a)). Golden-FALSE-with-carrier fixtures: §11.4.246's own block, the OWED-GATE-050 row, a document saying "below the L2 minimum", the CON-641 title. |
| `CM-SIGNING-NO-KEYLESS-NO-PUBLIC-LOG` | FAIL when the run record of a signing or verification step shows keyless mode, a network mode other than `none`, a key path outside the private submodule, a public transparency-log upload, `COSIGN_PASSWORD` among the environment names, or a driver or key owner equal to the BUILD or REBUILD account. |

Each row needs a paired §1.1 mutation (strip the signature; set `builder.id` to another mode's id; set a record to `hlba2-met` with no comparison record; switch to keyless; start the signing container with a network; retry the rebuild until it matches; ship the rebuild output; edit a rendered line by hand; write `SLSA L2 (hosted)` with no platform) and its golden-FALSE fixtures (§11.4.201).

## Notes for the CON-641 item (not constitution text)

These belong in the tracker item and the release note of this repository (§11.4.17), not in the amendment.

- CON-641's own report says the repository "ships no compiled user-distributable binary — its 'artifact' is the tagged commit plus the rendered documentation twins" (`docs/Issues.md`, CON-641). `docs/security/SLSA_LEVEL.md` §3.3 (CON-649) records that rendered documents are not reproducible across hosts, and CON-650 records an unpinned install-time fetch.
- A `git archive` of the tagged commit with sorted names and fixed mtime is a function of the commit's tree: two accounts produce identical bytes whatever the build does, so a `hlba2-met` record over it would prove nothing beyond the commit id. That is the over-claim §11.4.6 forbids and the one `SLSA_LEVEL.md` names for the tag. So the proposal for this repository is: `assurance = not-claimed`, `reason = no built artifact`, until the rendered twins are reproducible (CON-649, CON-650), then the twins become the subject. The alternative is to make the twins the subject now and accept an honest `hlba2-mismatch` until then. The choice is an operator decision (open question 5).
- Whether the v74 production tag may be cut while the SBOM (named in the CON-641 title and absent today) is owed is an operator decision; this proposal does not drop the SBOM.
- The `Current assurance` row of (A)(7) is added to `docs/security/SLSA_LEVEL.md` in the landing change, with value `SLSA L0` today.

## Landing steps

1. Publish through `scripts/release/land_vehicle.sh prepare --item-id CON-641`. The parent commit `270e6d67` of this branch carries the placeholder `Roadmap-Item: CON-PENDING-SLSA-HOSTED-GAP`; `prepare` re-commits unpushed placeholder commits. History is not rewritten and nothing is force-pushed (§11.4.113). Pull-request landing does not check trailers, so the placeholder must not reach `main`.
2. Extend CON-641's file-scope manifest through the engine to `docs/findings/hlba2_proposal.md` and `docs/findings/README.md`, or carry an `Out-of-scope:` trailer with the closed reason `operator-order` (§11.4.293(A)). The server class and the scanner text serve no tracked item and have their own proposals and items to be filed (§11.4.302(B)).
3. After operator sight, add the text between the marker lines to `Constitution.md` as a dated amendment note under §11.4.246, and to every mirror carrier in lockstep (§11.4.157, §11.4.227(B)). Carriers known now: §11.4.246 itself; the SLSA-L2 wording of §11.4.264(A); the supply-chain integrity badge of §11.4.259(B) item (9); invariant (4) of §11.4.260(B); every mirror of those blocks. A control-needled census of the carriers (§11.4.273) at landing replaces this list: a carrier found by the census that the reading rule does not cover is a finding.
4. Register the four gate rows as the next free OWED-GATE ids in `scripts/gates/gate_ledger_deferrals.tsv`.
5. Add the `Current assurance` row (and `Hosted platform` when needed) to `docs/security/SLSA_LEVEL.md`.
6. Run `scripts/gates/cm_release_gate_anchor_wired.sh` and the block-integrity and lockstep gates (§11.4.227(B)); this change does not edit the §11.4.298 block, so its sha256 pins need no change here (the server-class proposal does change them and lists the re-pin).
7. Run a reference check: every clause letter cited in the landed text resolves to a clause of the cited anchor in `Constitution.md`.
8. Run `CM-DOC-REACHABILITY` and the README link gates for the touched documents.

## Open questions for the operator

1. Does a separate OS account on the same machine satisfy "separate build account" for HLBA-2, or must the rebuild run on a different host? (The research said "account/host"; this draft says accounts and records the shared-kernel limit in (A)(5).) INTERPRETATION.
2. May a release ship with a subject whose record is `not-claimed`, and in which release classes? (This note decides nothing; §11.4.246's text is unchanged.) INTERPRETATION.
3. Is the DRIVER account, with its comparison step as the verifier seam, wanted as a third account, or must the verifier be a separate fourth account? (INTERPRETATION: the third account and the verifier seam are additions to the recorded decision.)
4. Is HLBA-2 the fleet-wide §11.4.246 minimum for non-hosted builds (INTERPRETATION) or only the v74 tag precondition (RECORDED)?
5. What is the subject of this repository (see Notes), and may the v74 tag precede the SBOM?
6. May the third value `not-claimed (<reason>)` stay? It is not in the recorded wording.
7. Is the first captured offline run of (A)(3)(g) accepted as the condition for any `hlba2-met` record? (It is in the text; the operator may want to attend it.)

## Disposition of the round-2 findings

Round-2 report: `reviews/hlba_r2/report.md` (kept outside the repository). "Class" is the inventory class above.

| Finding | Class | Disposition |
| --- | --- | --- |
| R2-01 | K2 | Fixed: the reading rule is one operative sentence in (A)(1), with the result when the record is `hlba2-mismatch`, `not-claimed` or absent (requirement NOT met). |
| R2-02 | K3 | Fixed: `hlba2-mismatch` blocks every class; no class allowance; only a §11.4.271 waiver, not created here; the wording matches §11.4.246 and §11.4.290(G). |
| R2-03 | K5 | Fixed: the subject decision left the amendment text; the notes recommend `not-claimed (no built artifact)` and say why a `git archive` subject is the over-claim. |
| R2-04 | K4 | Fixed: one command path for every subject (OCI archive for images), registry `cosign attest` not used; network-less containers make the public-log control structural; flags are checked against the pinned binary's help. |
| R2-05 | K1 | Fixed: the claim is the record's `assurance` field; the rendered line is a carrier; the gate triggers on the field; a concrete golden-FALSE-with-carrier fixture is named. |
| R2-06 | K3 | Fixed: one key rule: encrypted at rest in the private submodule, not initialised in build clones (checked from the run record), decrypted by the DRIVER account at signing only. |
| R2-07 | K6 | Moved to the server-class proposal, which states the clauses it changes and reconciles OWED-GATE-185. |
| R2-08 | K6 | Moved to `p1_trivy_run_scan_false_pass_fix_brief.md`; not carried here as a follow-up. |
| R2-09 | K4 | Fixed: rule for the trusted root, proven by the network-less first run. |
| R2-10 | K2 | Fixed: the threshold help text is quoted verbatim from the pinned binary's `--help` (cosign v3.1.7, run locally with `--help`, no network). |
| R2-11 | K4 | Fixed: complete commands with the predicate file and subject argument. The `--statement` / `--type` interaction is no longer needed; whether cosign builds the statement for `--type slsaprovenance1` from the predicate is UNCONFIRMED until (g). |
| R2-12 | K6 | Moved to the server-class proposal. |
| R2-13 | K2 | Moved to the server-class proposal. |
| R2-14 | K2 | Fixed: the table of contents lists every H2 and H3 (§11.4.61). |
| R2-15 | K2 | Fixed: carriers include §11.4.259(B) and §11.4.260(B); a control-needled census at landing. |
| R2-16 | K6 | Not applicable to this document (the §11.4.298 block is not edited); stated in landing step 6; the re-pin is a landing step of the server-class proposal. |
| R2-17 | K1 | Fixed: the `Current assurance` row is defined with a closed value set and added in the landing change. |
| R2-18 | K3 | Fixed: one record and one rendered line per subject. |
| R2-19 | K4 | Fixed: the verifier seam is the DRIVER account's comparison step; the §11.4.240(F) tier is a record field. |
| R2-20 | K2 | Fixed in the landing steps: `land_vehicle.sh prepare --item-id CON-641`, no history rewrite. |
| R2-21 | K6 | Landing step 2; separate items for the server class and the scanner text. |
| R2-22 | K3 | Fixed: the additions are marked INTERPRETATION and listed as open questions 3 and 6. |
| R2-23 | K4 | Fixed: the invocation identity is a pseudonymous role name. |
| R2-24 | K2 | Fixed: the CON-641 quotation is verbatim, em dashes kept. |
| R2-25 | K4 | Fixed: `builder.id` equals one consumer-declared constant, compared by string equality. |

Not verified by this revision: no cosign sign or verify run (only `--help` of the pinned v3.1.7 binary was read locally, which also showed that `--no-signing-config`, named in the cosign documentation read in round 2, is NOT in that binary's help, so this text does not rely on it); behaviour of `attest-blob --type slsaprovenance1` with a bare predicate; whether verification with `--key` needs a trusted root offline; `--network none` signing as a working configuration; the carrier census; no gate code exists.
