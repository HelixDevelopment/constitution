# Proposal v2 — HLBA-2 local build assurance, reduced to one record (amendment note to §11.4.246)

**Revision:** 1
**Last modified:** 2026-12-19T13:00:00Z

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19T13:00:00Z |
| Status | draft |
| Status summary | PROPOSAL, not landed: `Constitution.md` is NOT edited. A structural replacement of `hlba2_proposal.md` (revision 5 on the branch `task/amend-hlba2-and-server-release-gate`, five NO-GO review rounds). Instead of patching the surface that grew each round, this version removes every element a reviewer cannot check from the document alone. Needs independent review (§11.4.142, §11.4.209) and operator sight before any edit to `Constitution.md`. |
| Issues | Roadmap-Item: CON-641 (the tracker row for the SLSA-L2 gap; this is its proposal text, not its closure) |
| Issues summary | CON-641 stays open: nothing here builds, rebuilds or compares anything. |
| Fixed | — |
| Fixed summary | — |
| Continuation | Review round 1 of the fresh budget (§11.4.276). On GO, land the proposed text by the [Landing steps](#landing-steps), then the operator answers the [Open questions](#open-questions-for-the-operator). |

## Table of contents

- [Why a replacement](#why-a-replacement)
- [Element-by-element: kept and removed](#element-by-element-kept-and-removed)
- [Marks](#marks)
- [Proposed text](#proposed-text)
- [UNENFORCED, stated honestly](#unenforced-stated-honestly)
- [Gates](#gates)
- [Class inventory of defects seen in rounds 1 to 5](#class-inventory-of-defects-seen-in-rounds-1-to-5)
- [Signing is not part of the control](#signing-is-not-part-of-the-control)
- [Landing steps](#landing-steps)
- [Open questions for the operator](#open-questions-for-the-operator)
- [Disposition of the round 1 to 5 findings](#disposition-of-the-round-1-to-5-findings)
- [Not verified](#not-verified)

## Why a replacement

Revision 5 of the first proposal used its five rounds and every round returned NO-GO. The reports are `hlba_r1` to `hlba_r5` under the review scratch directory (read-only). The pattern: each revision added records, gates and terms to close the last round's findings, and the next round found holes in the new surface (round 5 alone: R5-01 to R5-13, of which six important). Every new construct was a new unproven surface, and several rested on facts a document cannot establish: who owns a copied file, which key a builder id is bound to, who attended a signing. The replacement is smaller on purpose: one record, one rendered line, one block, and an honest list of what is not enforced.

## Element-by-element: kept and removed

Test applied to each element: what can a reviewer check from this document alone, using only the record's own fields? An element that needs a trust root, the owner or mode of a copied file, or a schema location the document does not define was removed.

| Element | Checkable from the document and the record alone? | Verdict | Why |
| --- | --- | --- | --- |
| One comparison record per subject (11 fields, below) | Yes: closed sets, 64-hex digests, equality of digests against `result` | KEPT | The control itself. |
| Verifier seam that is not the build account writes the record | No: who ran what is not in the record | KEPT as a requirement, listed UNENFORCED | The rule is the point of the control; no gate pretends to check it. |
| `build_digest` equals `subject_sha256` | Yes | KEPT | Binds the record to the shipped file. |
| `builder_id_declared` | Presence and type only | KEPT as a declared string | Its trust root is not checkable; it carries no weight in any gate. |
| `build_type`, `external_parameters` | Presence and JSON shape only | KEPT | Their truth is UNENFORCED. |
| `rebuild_attempts` | Integer at least 1 | KEPT | Makes a retry visible (§11.4.264(F)). Its truthfulness is UNENFORCED. |
| One rendered line from the record | Yes: re-render and compare | KEPT | The release note carrier. |
| Mismatch blocks every release class | Yes: reads `result` | KEPT | Quoted canon (§11.4.290(G)) already says so. |
| §11.4.271 waiver as the only route past a mismatch | Partly: the waiver exists in canon; a machine join to the record does not | KEPT, join removed | Canon register has no column for it (R5-09). |
| `not-claimed` with a closed reason code | Yes | KEPT, three codes | `no-built-artifact`, `not-attempted`, `rebuild-failed`. |
| Opt-in by a recorded declaration; non-adopters SKIP | Yes: declaration present or not | KEPT | Removes the fleet-wide refusal (R5-05). |
| Three OS accounts, run record, owner/mode/ACL facts | No: false on any copy, unreadable across rootless podman users | REMOVED | R4-05, R5-04. |
| Release subject manifest | No: an empty or incomplete manifest passes vacuously | REMOVED | R4-03, R5-01. Records are read per source commit instead. |
| Hosted verification verdict and hosted builder-id set | No: needs a trust root for a field the signer writes | REMOVED | Left to OWED-GATE-050 (R4-04, R5-03). |
| Signing and verification commands, no-network containers, mount lists | No: first run never captured, flags version-dependent | REMOVED from the control | See [Signing is not part of the control](#signing-is-not-part-of-the-control). |
| Key custody, passphrase, operator attendance | No | REMOVED | Listed UNENFORCED. |
| `independence_tier`, invocation identity | No | REMOVED | Not verifiable on a single-user host. |
| OCI manifest and config digests as extra compared values | Needs an undefined archive-determinism fact | REMOVED | A consumer that cannot compare a file byte-for-byte declares a different subject. |
| `Current assurance` closed set and the reading rule for §11.4.246 | Yes, but it rewrites an anchor and invites contradictions | REMOVED | Whether the record satisfies §11.4.246 is an operator question (Q1). |
| Gates for the hosted claim, run record and manifest | Follow from the removals | REMOVED | Five of the eight old gates. |
| Server-software class, scanner text | Not this subject | REMOVED | Parked on their own branches. |

## Marks

- **RECORDED** — an operator decision whose record exists. The decision of 2026-12-18 that CON-641 is redefined as a local build assurance control with the wording "local build, provenance signed, independently rebuilt: match yes/no" lives only in the conductor's session memory, relayed, not verbatim; no tracked file holds it (§11.4.215: not binding until tracked; a tracked decision record is OWED). What rests on it: the name and the two values `match yes` and `match no`.
- **INTERPRETATION (UNCONFIRMED)** — the author's reading; binds nothing until the operator confirms (§11.4.66). Listed in the open questions: dropping "provenance signed" from the rendered line, the third value `not claimed`, the opt-in scope.
- **UNCONFIRMED** — a fact not established by a captured read or run.
- **MEASURED** — read in this session. Canon quotations below were matched verbatim against `Constitution.md` at `main` `289c137b`; cosign facts were read from `--help` of the pinned v3.1.7 binary, no network.

## Proposed text

Only the text between the two marker lines is proposed for `Constitution.md`, as one dated amendment note placed after the §11.4.246 block. No new anchor number is proposed (extend, never restate, §11.4.227). It states the reading of one sentence of canon and adds no allowance: §11.4.246 says "SLSA-L2 = signed provenance describing source URI + commit hash + builder identity + invocation + artifact hash, on hosted tamper-resistant build platform" and "CURRENT below L2 without tracked item is violation"; HLBA-2 does not change either sentence.

BEGIN PROPOSED TEXT

**Amendment note (date at landing, §11.4.246): HLBA-2, an opt-in local build comparison record.** HLBA-2 (Helix Local Build Assurance, level 2) is a project-defined control. It is NOT SLSA-conformant and no external party verifies it; the words "SLSA Build L2" are never used for a build it covers. It does not change §11.4.246, does not relax REPRODUCIBLE or HERMETIC, and does not decide whether a local build meets the SLSA-L2 requirement (that stays an operator decision, §11.4.66). A hosted-platform build is outside this note.

1. **Opt-in.** HLBA-2 applies to a consumer that declares it in a tracked DATA file (§11.4.35) naming the directory of its records. A consumer without that declaration is neither passed nor failed by any HLBA-2 gate: its gates report SKIP with the reason `hlba2-not-declared`.
2. **The record.** For each subject (a file the consumer ships, named and identified by sha256) a verifier seam that is not the account that ran the build writes one JSON record, never edited afterwards, with exactly these fields: `subject_name`, `subject_sha256`, `source_commit`, `build_type`, `external_parameters` (a JSON object), `builder_id_declared` (a string the consumer declares; no gate gives it weight), `build_digest`, `rebuild_digest`, `result` (`match`, `mismatch` or `not-claimed`), `reason_code` (present exactly when `result` is `not-claimed`: `no-built-artifact`, `not-attempted` or `rebuild-failed`) and `rebuild_attempts` (an integer, at least 1 when a rebuild ran). `build_digest` equals `subject_sha256`. `result` is `match` exactly when `build_digest` equals `rebuild_digest`, and `mismatch` exactly when both are present and differ; a `not-claimed` record carries no rebuild digest. The rebuild is a verification rebuild: its output is never shipped (§11.4.264). Records are append-only: a later record never removes an earlier one, and every record of the release's `source_commit` is read.
3. **One line.** The release note of a covered subject carries exactly one line produced from its record by these templates and no others: `Local build assurance (HLBA-2), <subject_name>: independently rebuilt: match yes`; `Local build assurance (HLBA-2), <subject_name>: independently rebuilt: match no`; `Local build assurance (HLBA-2), <subject_name>: not claimed (<reason_code>)`. A release with no built artifact carries one `not claimed (no-built-artifact)` line.
4. **A mismatch blocks.** While any record of the release's `source_commit` has `result` `mismatch`, the release seam refuses the release in every release class. A later `match` record does not erase it (§11.4.264 calls "rebuilding to get a different result" something that "launders a real failure into a pass"). The only route past it is a §11.4.271 waiver; this note does not create or presume one.
5. **Honest boundary.** HLBA-2 detects a build whose output differs between two runs. It does not detect a malicious commit, a compromised dependency, a forged record, or a rebuild that was not independent. A consumer that adopts HLBA-2 lists in its own record of the control what it does not enforce (at least: that the verifier seam is a different account from the build, and that no record was deleted) and marks each item UNENFORCED.

END PROPOSED TEXT

## UNENFORCED, stated honestly

No gate checks any of these; each is a review obligation (§11.4.142) or an OWED item, and none is hidden behind a field the writer fills in:

| Not enforced | Why no gate can check it | Where it is tracked |
| --- | --- | --- |
| The verifier seam is a different account from the build | Account identity is not in the record; owner and mode of a copied file are the copier's | Review obligation; host accounts are an operator action (§12) |
| `builder_id_declared` is trustworthy | No trust root is defined | Hosted builder identity stays with OWED-GATE-050 |
| The rebuild used the same commit and inputs | Only `source_commit` is recorded, by the writer | Review obligation |
| `rebuild_attempts` is the true count | Self-reported by the seam | Tamper evidence for records is §11.4.268, OWED |
| A record was not deleted | Append-only is a convention; a deleted mismatch is invisible | §11.4.268, OWED |
| The mismatch waiver is linked to a record | The canon waiver register has no scope column (R5-09) | Until it has one the seam reports BLOCKED and a human applies the waiver |
| Signing, key custody, operator attendance | Not part of the control (below) | Open question Q2 |
| The line "never says SLSA L2 for a local build" | A prose check fires on carriers (R1-19, R2-05) | Review obligation |

## Gates

Three gates, each reading a field of the machine record, none reading prose except gate 3's comparison against a re-rendering. Gate code is a separate work item and NOT claimed shipped (§11.4.6, §11.4.227); at landing each gets the next free `OWED-GATE-NNN` row in `scripts/gates/gate_ledger_deferrals.tsv`, re-read then. Exit codes: 0 PASS, 1 FAIL, 2 BLIND (an instrument that cannot see; never a pass), 3 SKIP.

| Gate | Reads | FAIL when | SKIP / BLIND | Golden-TRUE (must FAIL) | Golden-FALSE with carrier (must NOT FAIL) | Control needle |
| --- | --- | --- | --- | --- | --- | --- |
| `CM-HLBA2-RECORD-VALID` | each record's own fields | a field missing or extra; a digest that is not 64 hex; `build_digest` not equal to `subject_sha256`; `result` not equal to the value its two digests imply; `reason_code` present when not `not-claimed`, absent when `not-claimed`, or outside the three codes | SKIP `hlba2-not-declared`; BLIND when the declared directory cannot be read | a record with `result` `match` and two different digests | a prose document that contains the word `mismatch` and a valid `not-claimed` record | a known-valid record in the same directory must be read and pass, else BLIND |
| `CM-HLBA2-MISMATCH-BLOCKS-RELEASE` | every record whose `source_commit` equals the release commit | any such record has `result` `mismatch` (a later `match` record does not clear it) | SKIP as above; BLIND when no record of that commit is readable and the consumer declared HLBA-2 | a `mismatch` record followed by a `match` record for the same subject | a `mismatch` record for a different `source_commit`, and a release note whose prose says "mismatch" | a known `mismatch` record for the release commit must make the gate FAIL, else BLIND |
| `CM-HLBA2-LINE-FROM-RECORD` | each record and the release note line for its `subject_name` | the line differs from the template rendering of the record, or two lines exist for one subject | SKIP as above; BLIND when the release note is unreadable | a `mismatch` record whose line says `match yes` | a record with `result` `match` and its exact `match yes` line, and a note quoting the template inside a code block | the rendering of a known record must equal the known line, else BLIND |

Paired §1.1 mutations per gate (owed with the gate code): flip `result`, change one digest, delete the `reason_code`, swap the `match yes` template for `match no`; each must make its gate FAIL.

## Class inventory of defects seen in rounds 1 to 5

| Class | Instances (examples) | How v2 closes it |
| --- | --- | --- |
| K1. A fact a document cannot establish is made a gate input (owner or mode of a copy, a builder id, attendance) | R4-05, R5-03, R5-04, R3-21 | Removed; listed UNENFORCED |
| K2. A gate fires on the wrong subject or on non-adopters | R1-19, R3-03, R4-03, R5-05 | Gates read record fields only; SKIP when not declared |
| K3. An aggregate over an unbounded set passes vacuously | R5-01, R4-03 | No manifest; each record stands alone; a release with no artifact says so in a line |
| K4. Two copies or two definitions of one rule | R4-01, R5-06, R2-01 | One block; one record shape; cardinality stated |
| K5. Repository-specific or unrelated subjects inside universal text | R1-07, R1-09, R1-10, R3-07 | Removed; parked separately |
| K6. Contradiction with canon | R1-01, R3-01, R3-11 | The note states it changes no canon sentence |

## Signing is not part of the control

The recorded wording mentions "provenance signed". v2 does not make signing part of the control, because every signing control proposed in rounds 1 to 5 needed a key custody rule, a no-network container recipe or an attendance rule that no gate could check, and none was ever run (UNCONFIRMED). Facts only, from `--help` of the pinned cosign `v3.1.7`, no network: `attest-blob` lists the flags `--bundle`, `--key`, `--predicate`, `--signing-config` and `--type`; `verify-blob-attestation` lists `--bundle`, `--check-claims`, `--key`, `--rekor-threshold`, `--timestamp-threshold`, `--trusted-root` and `--type`. Whether a consumer signs its record is its own choice and adds no value to the three gates; whether the operator's wording requires it is open question Q2.

## Landing steps

Delivery is by pull request (`config/delivery.conf`, `mode=pr`; §11.4.297), one task id `CON-641`, from a clean branch.

1. This document and its README row land first, on the branch `task/hlba2-proposal-v2` (already one clean branch from `main`), in a pull request after review GO. The commit carries `Roadmap-Item: CON-641`; `docs/findings/` is outside CON-641's file-scope manifest, so the commit also carries an `Out-of-scope: docs/findings/ — <reason> — <justification>` trailer with a reason from the §11.4.293 closed list, decided by the conductor at landing. Merge `main` into the branch first so no row another change added to `docs/findings/README.md` is lost (R5-12a).
2. After the operator answers Q1 and Q2 and records the decision in a tracked file (§11.4.215), a separate pull request from a fresh branch adds the text between the marker lines to `Constitution.md` as one dated note after §11.4.246. The mirror carriers carry a compact §11.4.246; they receive a cross-reference sentence only, not a copy (§11.4.227(B)). Run the propagation and lockstep gates.
3. A third change adds the three `OWED-GATE` rows to `scripts/gates/gate_ledger_deferrals.tsv`. Steps 2 and 3 touch shared single files and land serially (§11.4.297(B)).
4. Before step 1 is committed: run `CM-DOC-REACHABILITY` and the README link gates on the branch.

## Open questions for the operator

- **Q1.** Does a consumer that adopts HLBA-2 thereby satisfy §11.4.246's SLSA-L2 requirement for a local build, or only carry extra evidence beside an open gap? v2 decides nothing here (v1's reading rule was removed). INTERPRETATION: the second.
- **Q2.** Is "provenance signed" in the recorded wording a requirement of the control, or descriptive? v2 treats it as descriptive.
- **Q3.** Is HLBA-2 fleet-wide in intent (a future gate could then refuse non-adopters) or opt-in permanently? v2 states opt-in.
- **Q4.** Should the third value `not claimed` exist in the rendered line? INTERPRETATION: yes, with a closed reason code.

## Disposition of the round 1 to 5 findings

Codes: **R** closed by removal (the element is gone); **T** closed by text (v2 states it); **U** UNENFORCED, honest (listed above, no gate).

| Findings | Code | Reason |
| --- | --- | --- |
| R1-02, R1-20, R2-04, R2-09, R2-10, R2-11, R3-13, R3-12, R4-11, R5-10 | R | Signing, flags, key path and no-network commands left the control. |
| R1-04, R2-06, R2-19, R3-05, R4-05, R5-04, R5-11 | R | Accounts, isolation and run record removed; the one seam rule is listed UNENFORCED. |
| R1-07, R1-09, R1-10, R1-12, R2-07, R2-08, R2-12, R2-21 (partly), R3-07, R3-08, R3-09, R3-10, R3-17, R3-18 | R | Server class, scanner, v74-specific text: not this subject, parked. R2-21: see step 1 of the landing. |
| R1-19, R2-05, R2-17, R3-04, R4-04, R5-03 | R | Hosted-claim and `Current assurance` gates removed; the hosted value is left to OWED-GATE-050. |
| R1-03, R1-06, R1-13, R1-14, R1-15, R1-16, R1-17, R1-18, R2-13, R2-14, R2-15, R2-16, R2-20, R2-24, R3-19, R3-20, R3-22, R4-07, R4-08, R4-14, R4-15, R4-16, R5-12, R5-13 | T | Header, ToC, links, trailers, delivery and citation hygiene: this document is new and checked by the doc gates; one rendered line replaces the clashing strings; the record carries the SLSA provenance fields it needs (source, commit, builder declared, parameters, digest). |
| R1-01, R3-01 | T | The note changes no canon sentence and says byte equality is a comparison the control makes, not a redefinition of REPRODUCIBLE. |
| R1-05, R4-06, R5-06, R5-07 | T | `rebuild_attempts`, append-only records, a mismatch that no later record erases, three reason codes including `rebuild-failed`. |
| R1-08, R3-11 | T | OWED-GATE-050 and OWED-GATE-063 are not touched; the rebuild is stated to be a verification rebuild that ships nothing. |
| R1-11, R2-22 | T | The Marks section says what is RECORDED and what is not. |
| R2-01, R3-15, R3-16, R4-10 | R | The reading rule, `Current assurance` set and the mismatch-wording clause are gone. |
| R2-02, R3-02, R4-02, R4-01, R5-02 | T | One block; mismatch blocks every class (gate 2); `result` is computed from the two digests by gate 1; every record of the commit is read, so `not-claimed` cannot hide a mismatch. |
| R2-03, R2-18, R2-25, R3-14, R4-09, R5-08 | R | One subject, one digest, one line per subject; OCI extras and builder-id equality removed. |
| R3-03, R4-03, R5-01 | R | The manifest and its vacuous aggregate are gone. |
| R5-05 | T | Opt-in with SKIP `hlba2-not-declared` (clause 1). |
| R2-23 | R | No invocation identity field. |
| R3-06, R4-12, R5-09, R3-21, R4-13 | U / T | R4-12 and R5-09: waiver-to-record join is UNENFORCED. R3-21: attendance is UNENFORCED. R3-06 and R4-13: the document is self-contained and every gate has fixtures and a needle. |

## Not verified

Not run: any build, rebuild, signing or verification; the three gates (they do not exist); the mutations. Not read: the five review reports beyond their finding tables and the full text of R5-01 to R5-06 and R5-12; findings in the disposition table are mapped from those one-line summaries and the revision-5 text, so a mapping may be coarser than the finding. Canon was checked verbatim only for the four quotations in this document; other canon sections are cited by number. Whether the three exit codes match each gate's wrapper convention was not checked. The §11.4.293 `Out-of-scope` reason to use at landing is not decided here.
