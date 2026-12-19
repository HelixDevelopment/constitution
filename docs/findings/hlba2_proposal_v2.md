# Proposal v2 — HLBA-2 local build assurance, reduced to one record (amendment note to §11.4.246)

**Revision:** 2
**Last modified:** 2026-12-19T17:00:00Z

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19T17:00:00Z |
| Status | draft |
| Status summary | PROPOSAL, not landed: `Constitution.md` is NOT edited. A structural replacement of `hlba2_proposal.md` (revision 5 on the branch `task/amend-hlba2-and-server-release-gate`, five NO-GO rounds). Revision 2 answers review round 1 of the fresh budget (V2-01 to V2-14, NO-GO) by tightening the record rules and the gates, not by adding constructs: every rule added is proven by a mutation of the author's gate model ([evidence](../qa/hlba2_v2_r2/README.md)). Needs independent review (§11.4.142, §11.4.209) and operator sight before any edit to `Constitution.md`. |
| Issues | Roadmap-Item: CON-641 (the tracker row for the SLSA-L2 gap; this is its proposal text, not its closure) |
| Issues summary | CON-641 stays open: nothing here builds, rebuilds or compares anything. Six duties lost by earlier closures are carried as tracked-deferral entries D-1 to D-6, each UNFILED - owed, none claimed closed. |
| Fixed | — |
| Fixed summary | — |
| Continuation | Review round 2 of the fresh budget (§11.4.276, `R_max` 5). On GO, land by the [Landing steps](#landing-steps), then the operator answers the [Open questions](#open-questions-for-the-operator). |

## Table of contents

- [Why a replacement](#why-a-replacement)
- [Element-by-element: kept and removed](#element-by-element-kept-and-removed)
- [Marks](#marks)
- [Proposed text](#proposed-text)
- [UNENFORCED, stated honestly](#unenforced-stated-honestly)
- [Gates](#gates)
- [Class inventory of defects seen in rounds 1 to 5](#class-inventory-of-defects-seen-in-rounds-1-to-5)
- [Signing is not part of the control](#signing-is-not-part-of-the-control)
- [Carried duties, tracked deferrals](#carried-duties-tracked-deferrals)
- [Landing steps](#landing-steps)
- [Open questions for the operator](#open-questions-for-the-operator)
- [Disposition of review round 1 of v2 (V2-01 to V2-14)](#disposition-of-review-round-1-of-v2-v2-01-to-v2-14)
- [Disposition of the round 1 to 5 findings](#disposition-of-the-round-1-to-5-findings)
- [Not verified](#not-verified)

## Why a replacement

Revision 5 of the first proposal used its five rounds and every round returned NO-GO. The reports are `hlba_r1` to `hlba_r5` under the review scratch directory (read-only). The pattern: each revision added records, gates and terms to close the last round's findings, and the next round found holes in the new surface (round 5 alone: R5-01 to R5-13, of which six important). Every new construct was a new unproven surface, and several rested on facts a document cannot establish: who owns a copied file, which key a builder id is bound to, who attended a signing. The replacement is smaller on purpose: one record, one rendered line, one block, and an honest list of what is not enforced.

## Element-by-element: kept and removed

Test applied to each element: what can a reviewer check from this document alone, using only the record's own fields? An element that needs a trust root, the owner or mode of a copied file, or a schema location the document does not define was removed. Revision 2 changes only the rows marked CHANGED.

| Element | Checkable from the document and the record alone? | Verdict | Why |
| --- | --- | --- | --- |
| One comparison record per rebuild ATTEMPT (11 fields, below) — CHANGED from one per subject | Yes: closed sets, 64-hex digests, equality of digests against `result`, attempt numbers 1..n without a gap | KEPT | The control itself. A retry is now a second record, so a hidden retry is a visible gap (V2-01). |
| Verifier seam that is not the build account writes the record | No: who ran what is not in the record | KEPT as a requirement, listed UNENFORCED | The rule is the point of the control; no gate pretends to check it. |
| `build_digest` equals `subject_sha256` | Yes, but both are writer-filled | KEPT, NOT claimed to bind the record to the shipped file — CHANGED | The binding to the shipped file is UNENFORCED (V2-09). |
| `builder_id_declared` | Presence and type only | KEPT as a declared string | Its trust root is not checkable; it carries no weight in any gate. |
| `build_type`, `external_parameters` | Presence, type (string, JSON object) | KEPT | Their truth is UNENFORCED; their type is checked by gate 1 (V2-03). |
| `attempt` (integer) replaces `rebuild_attempts` — CHANGED | Yes: per (`subject_sha256`, `source_commit`) the numbers of the attempts that ran are exactly 1..n | KEPT | No self-reported count remains: the count is the number of records. |
| One rendered line per subject, from ALL records of the subject at the release commit — CHANGED | Yes: re-render and compare | KEPT | The release note carrier; shows attempts above 1 (V2-01, V2-02). |
| Mismatch blocks every release class, at the release commit and at an ancestor in the release window — CHANGED | Yes: reads `result`, `source_commit` and git ancestry | KEPT | New rule of this note (no canon sentence says it, V2-11); a re-commit no longer sidesteps it (V2-01b). |
| §11.4.271 waiver as the only route past a mismatch, joined on the register's `gate` column — CHANGED | Yes: the scoped value is compared to the column | KEPT | The existing validator already reads the column (V2-08). |
| `not-claimed` with a closed reason code, shapes defined | Yes | KEPT, three codes | `no-built-artifact`, `not-attempted`, `rebuild-failed`; effect stated (V2-10). |
| Opt-in by a recorded declaration at a fixed path and key; withdrawal is refused; a claim without a declaration is refused — CHANGED | Yes: file, key, git history, note prefix | KEPT | Removes the fleet-wide refusal (R5-05) without a silent evasion (V2-05). |
| Three OS accounts, run record, owner/mode/ACL facts | No: false on any copy, unreadable across rootless podman users | REMOVED | R4-05, R5-04. |
| Release subject manifest | No: an empty or incomplete manifest passes vacuously | REMOVED | R4-03, R5-01. Completeness is listed UNENFORCED (V2-04). |
| Hosted verification verdict and hosted builder-id set | No: needs a trust root for a field the signer writes | REMOVED | Left to OWED-GATE-050, with its hosting gap carried as D-4 (R4-04, R5-03). |
| Signing and verification commands, no-network containers, mount lists | No: first run never captured, flags version-dependent | REMOVED from the control | See [Signing is not part of the control](#signing-is-not-part-of-the-control). |
| Key custody, passphrase, operator attendance | No | REMOVED | Listed UNENFORCED. |
| `independence_tier`, invocation identity | No | REMOVED | Not verifiable on a single-user host. |
| OCI manifest and config digests as extra compared values | Needs an undefined archive-determinism fact | REMOVED | A consumer that cannot compare a file byte-for-byte declares a different subject. |
| `Current assurance` closed set and the reading rule for §11.4.246 | Yes, but it rewrites an anchor and invites contradictions | REMOVED | Whether the record satisfies §11.4.246 is an operator question (Q1). |
| The word "independently" in the rendered line — CHANGED | The rebuild's independence is not checkable | REMOVED | V2-06; Q5 asks the operator. |
| Gates for the hosted claim, run record and manifest | Follow from the removals | REMOVED | Five of the eight old gates. |
| Server-software class, scanner text | Not this subject | REMOVED, duties carried as D-1 to D-3 | Parked on their own branches; see [Carried duties](#carried-duties-tracked-deferrals). |

## Marks

- **RECORDED** — an operator decision whose record exists. The decision of 2026-12-18 that CON-641 is redefined as a local build assurance control with the wording "local build, provenance signed, independently rebuilt: match yes/no" lives only in the conductor's session memory, relayed, not verbatim; no tracked file holds it (§11.4.215: not binding until tracked; a tracked decision record is OWED). Nothing in this document is marked RECORDED beyond the name HLBA-2 and the two values `match yes` and `match no`.
- **INTERPRETATION (UNCONFIRMED)** — the author's reading; binds nothing until the operator confirms (§11.4.66). Each is an open question: dropping "provenance signed" from the line (Q2); the third value `not claimed` (Q4); the opt-in scope (Q3); **dropping "independently rebuilt" from the line** and **dropping the recorded separate-account, rootless build and independent second-account rebuild** (Q5, new in revision 2); the strictness of clause 4 over ancestors (Q6, new).
- **UNCONFIRMED** — a fact not established by a captured read or run.
- **MEASURED** — read in this session. Canon quotations below were matched verbatim against `Constitution.md` at `main` `289c137b`; cosign facts were read from `--help` of the pinned v3.1.7 binary, no network; the waiver validator's interface was read from `scripts/lib/critical_blocker_gate.sh`.

## Proposed text

Only the text between the two marker lines is proposed for `Constitution.md`, as one dated amendment note placed after the §11.4.246 block. No new anchor number is proposed (extend, never restate, §11.4.227). It adds a new rule of its own (clause 4); it changes no canon sentence. §11.4.246 says "SLSA-L2 = signed provenance describing source URI + commit hash + builder identity + invocation + artifact hash, on hosted tamper-resistant build platform" and "CURRENT below L2 without tracked item is violation"; HLBA-2 does not change either sentence.

BEGIN PROPOSED TEXT

**Amendment note (date at landing, §11.4.246): HLBA-2, an opt-in local build comparison record.** HLBA-2 (Helix Local Build Assurance, level 2) is a project-defined control. It is NOT SLSA-conformant and no external party verifies it. The spellings "SLSA L2", "SLSA-L2" and "SLSA Build L2" (any case) are never used for a build it covers, outside a fenced code block of a release note. It does not change §11.4.246, does not relax REPRODUCIBLE or HERMETIC, and does not decide whether a local build meets the SLSA-L2 requirement (that stays an operator decision, §11.4.66). A hosted-platform build is outside this note. Gates: `CM-HLBA2-RECORD-VALID`, `CM-HLBA2-MISMATCH-BLOCKS-RELEASE`, `CM-HLBA2-LINE-FROM-RECORD`.

1. **Opt-in.** A consumer declares HLBA-2 in the tracked file `config/hlba2.conf` (`key=value` lines, the format of `config/delivery.conf`) with the keys `records_dir` (a directory of records) and `release_note` (the path of the release note under review). The records are the files `*.hlba2.json` in `records_dir`, one JSON object per file; other files there are ignored. A consumer whose `config/hlba2.conf` has never existed in the history of the release commit and whose release note has no line containing `HLBA-2` outside a fenced block is neither passed nor failed: its gates report SKIP `hlba2-not-declared`. If that file is absent at the release commit but exists anywhere in its history, or if the release note carries an `HLBA-2` line and no declaration exists, the three gates FAIL (`hlba2-declaration-withdrawn`, `hlba2-claim-without-declaration`); the route past a withdrawal is a §11.4.271 waiver (clause 4).
2. **The record.** For each rebuild ATTEMPT of a subject (a file the consumer ships, named, with its sha256) a verifier seam that is not the account that ran the build writes one record, before the next attempt starts, never edited afterwards. Every record has exactly these 11 fields, none absent: `subject_name`, `subject_sha256`, `source_commit` (40 hex), `build_type` (non-empty string), `external_parameters` (JSON object), `builder_id_declared` (non-empty string; no gate gives it weight), `build_digest`, `rebuild_digest`, `result` (`match`, `mismatch` or `not-claimed`), `reason_code`, `attempt` (integer). Shapes, a closed list: (a) `match` or `mismatch`: the three digest fields are 64 lowercase hex, `build_digest` equals `subject_sha256`, `result` is `match` exactly when `build_digest` equals `rebuild_digest`, `reason_code` is `null`, `attempt` is at least 1. (b) `not-claimed` with `reason_code` `rebuild-failed`: `rebuild_digest` is `null`, `attempt` is at least 1. (c) `not-claimed` with `not-attempted`: `rebuild_digest` is `null`, `attempt` is 0. (d) `not-claimed` with `no-built-artifact` (the release ships no built file): `subject_name` is `(none)`, `subject_sha256`, `build_digest` and `rebuild_digest` are `null`, `attempt` is 0. A rebuild that produced an output is recorded `match` or `mismatch`, never `not-claimed`. Per (`subject_sha256`, `source_commit`) the `attempt` numbers of the records with `attempt` at least 1 are exactly 1, 2, ..., n, and a record with `attempt` 0 stands alone. The rebuild is a verification rebuild run outside the promotion pipeline: its output is never shipped or promoted (§11.4.264). Differences the consumer's build declares as non-deterministic (§11.4.246) are pinned before the digests are taken; an unpinned difference is a `mismatch`. Records are append-only.
3. **One line.** Over ALL records of one (`subject_sha256`, `source_commit`) the outcome is: any `mismatch` record gives `match no`; otherwise any `match` record gives `match yes`; otherwise `not claimed (<reason_code>)` with the code of the record of the highest `attempt`. The release note carries exactly one line per such subject at the release commit, at the start of a line outside any fenced block: `Local build assurance (HLBA-2), <subject_name>: rebuild comparison: match yes`, or `...: rebuild comparison: match no`, or `...: not claimed (<reason_code>)`; when the subject has more than one record with `attempt` at least 1, the first two forms end with ` (attempts <n>)`, n being the number of those records. A line for a subject with no record at the release commit is refused. A line quoted inside a fenced block is not a line.
4. **A mismatch blocks.** While any record of the release commit, or of a commit between the previous release tag and the release commit, has `result` `mismatch`, `CM-HLBA2-MISMATCH-BLOCKS-RELEASE` refuses the release in every release class (new rule of this note). A later `match` record, at the same commit or a later one, does not erase it (§11.4.264 calls "rebuilding to get a different result" something that "launders a real failure into a pass"). The only route past it is a §11.4.271 waiver whose register `gate` column holds exactly `CM-HLBA2-MISMATCH-BLOCKS-RELEASE:<subject_sha256>:<source_commit>` of that record (for a withdrawal: `CM-HLBA2-MISMATCH-BLOCKS-RELEASE:declaration:<release commit>`) and which `cbg_validate_waiver` of `scripts/lib/critical_blocker_gate.sh` reports VALID; the gate then exits 0 and prints the waiver id.
5. **Honest boundary.** HLBA-2 detects a build whose output differs between attempts that were recorded. `not claimed` is always available to an adopter and carries no release effect: it states that no comparison is claimed, and HLBA-2 is evidence beside the open §11.4.246 gap, not a gate on shipping. It does not detect a malicious commit, a compromised dependency, a forged record, an unrecorded attempt, a rebuild that was not independent, or a record about a file that is not the shipped file; a subject whose bytes are a function of the source tree alone (an archive of the commit) yields no evidence and is not a valid subject. A consumer that adopts HLBA-2 lists in its own record of the control what it does not enforce, at least the items of the UNENFORCED table, each marked UNENFORCED.

END PROPOSED TEXT

## UNENFORCED, stated honestly

No gate checks any of these; each is a review obligation (§11.4.142) or an OWED item, and none is hidden behind a field the writer fills in:

| Not enforced | Why no gate can check it | Where it is tracked |
| --- | --- | --- |
| The verifier seam is a different account from the build | Account identity is not in the record | Review obligation; host accounts are an operator action (§12) |
| The rebuild was independent (different account, rootless build, second account) | Not in the record; the line therefore does not say "independently" (V2-06) | Q5 |
| `builder_id_declared` is trustworthy | No trust root is defined | Hosted builder identity stays with OWED-GATE-050 (D-4) |
| The rebuild used the same commit and inputs | Only `source_commit` is recorded, by the writer | Review obligation |
| Every attempt was recorded (a failed attempt left unwritten) | Gate 1 sees a gap in the numbers only when a later attempt exists; the last attempt can be dropped | Tamper evidence is §11.4.268, OWED |
| Every shipped subject has a record | No list of shipped files exists (the manifest was removed); gate 3 only refuses a line without a record | Review obligation; bindable to a published artifact list later (V2-04) |
| The record's subject is the shipped file | `subject_sha256` is writer-filled; no gate hashes the shipped file (V2-09) | Review obligation |
| A subject that is a function of the source tree alone is not declared | Cannot be told from the record | Review obligation (clause 5) |
| A record was not deleted, or relabelled `not-claimed` while the output existed | Append-only is a convention; a relabel that drops the digest is invisible | §11.4.268, OWED |
| `attempt` numbers and `source_commit` are true | Self-reported by the seam | §11.4.268, OWED |
| Signing, key custody, operator attendance | Not part of the control (below) | Q2 |
| Paraphrases of "SLSA level 2" in a note | A prose check fires on carriers; only the three spellings are refused (gate 3) | Review obligation |

## Gates

Three gates, each reading fields of machine records; gate 3 also reads the release note by one fixed line rule. Gate code is a separate work item and NOT claimed shipped (§11.4.6, §11.4.227); at landing each gets the next free `OWED-GATE-NNN` row in `scripts/gates/gate_ledger_deferrals.tsv` (212 was the last at this writing, re-read then). Exit codes, for all three: 0 PASS, 1 FAIL, 2 BLIND (an instrument that cannot see, including a declared consumer with no record of the release commit; never a pass), 3 SKIP; `BLOCKED` is not an exit state. Each gate takes the store to read as an argument: in production `records_dir` of the declaration; for its tests a separate fixture store read by the same code path. Needles, golden-TRUE and golden-FALSE fixtures live ONLY in the fixture store, never in the consumer's records (V2-07e).

| Gate | Reads | FAIL when | SKIP / BLIND | Golden-TRUE (must FAIL) | Golden-FALSE with carrier (must NOT FAIL) | Control needle |
| --- | --- | --- | --- | --- | --- | --- |
| `CM-HLBA2-RECORD-VALID` | each `*.hlba2.json` in the store | a file that does not parse; a field missing or extra, or of the wrong type; a shape outside (a) to (d) of clause 2 (including `not-claimed` with a `rebuild_digest`); `result` not equal to what the digests imply; attempt numbers per (`subject_sha256`, `source_commit`) not exactly 1..n, or `attempt` 0 beside another record | SKIP `hlba2-not-declared`; FAIL on the two declaration states of clause 1; BLIND when the store cannot be read | one record with `attempt` 2 and no attempt 1; a `match` with two different digests; a `not-claimed` that keeps a digest | a valid `not-claimed (not-attempted)` record beside a prose file `notes.md` that says "mismatch" (not selected by the file pattern) | a known-valid record in the fixture store must pass, else BLIND |
| `CM-HLBA2-MISMATCH-BLOCKS-RELEASE` | records whose `source_commit` is the release commit or lies between the previous release tag and it (`git`), the waiver register | any such record has `result` `mismatch` and no VALID waiver with its scoped `gate` value | SKIP, FAIL as above; BLIND when no record of the release commit is readable | a `mismatch` at an ancestor in the window followed by a `match` at the release commit; a waiver scoped to another subject | a `mismatch` at a commit outside the window; the same ancestor `mismatch` with its exact scoped valid waiver (exit 0) | a known `mismatch` record in the fixture store must make the gate FAIL, else BLIND |
| `CM-HLBA2-LINE-FROM-RECORD` | records of the release commit, the release note (`release_note`) outside fenced blocks | the line differs from the clause-3 rendering of its subject's outcome; two lines, or none, for a subject with records; a line for a subject with no record at the release commit; a forbidden spelling outside a fenced block | SKIP, FAIL as above; BLIND when the note is unreadable | a `mismatch` whose line says `match yes`; a line for a subject with no record; two lines for one subject; attempts 2 with no ` (attempts 2)` | a record with `result` `match` and its exact line, plus the same rendered line and the text "SLSA L2" quoted inside a fenced block | the rendering of a known record must equal the known line, else BLIND |

Paired §1.1 mutations (owed with the gate code) are fixed by the author's model: each of 16 single-construct mutations of the model (attempt contiguity, ancestor window, waiver scope, any-waiver, forbidden spelling, fence handling, line without record, withdrawal history, claim without declaration, attempts suffix, mismatch over match, `not-claimed` without digest, result implied by digests, exactly one line, record file pattern, BLIND on zero records) makes at least one of the 27 fixtures wrong ([evidence](../qa/hlba2_v2_r2/README.md)).

## Class inventory of defects seen in rounds 1 to 5

| Class | Instances (examples) | How v2 closes it |
| --- | --- | --- |
| K1. A fact a document cannot establish is made a gate input (owner or mode of a copy, a builder id, attendance) | R4-05, R5-03, R5-04, R3-21 | Removed; listed UNENFORCED |
| K2. A gate fires on the wrong subject or on non-adopters | R1-19, R3-03, R4-03, R5-05 | Gates read record fields only; SKIP when not declared |
| K3. An aggregate over an unbounded set passes vacuously | R5-01, R4-03 | No manifest; each record stands alone; a release with no artifact says so in a line |
| K4. Two copies or two definitions of one rule | R4-01, R5-06, R2-01 | One block; one record shape; cardinality stated |
| K5. Repository-specific or unrelated subjects inside universal text | R1-07, R1-09, R1-10, R3-07 | Removed; duties carried as D-1 to D-3, not closed |
| K6. Contradiction with canon | R1-01, R3-01, R3-11 | The note states it changes no canon sentence |

## Signing is not part of the control

The recorded wording mentions "provenance signed". v2 does not make signing part of the control, because every signing control proposed in rounds 1 to 5 needed a key custody rule, a no-network container recipe or an attendance rule that no gate could check, and none was ever run (UNCONFIRMED). Facts only, from `--help` of the pinned cosign `v3.1.7`, no network: `attest-blob` lists the flags `--bundle`, `--key`, `--predicate`, `--signing-config` and `--type`; `verify-blob-attestation` lists `--bundle`, `--check-claims`, `--key`, `--rekor-threshold`, `--timestamp-threshold`, `--trusted-root` and `--type`. Whether a consumer signs its record is its own choice and adds no value to the three gates; whether the operator's wording requires it is open question Q2.

## Carried duties, tracked deferrals

Duties that earlier closures (code R or T in the round 1 to 5 table) lost or left half-done. None is claimed closed here and none has a tracker id yet: each is UNFILED - owed, to be filed by the conductor through the §11.4.202 `BUG` directive at once (§11.4.302(B)); an id is minted by the engine only. Owner: the conductor, until an id exists.

| Entry | Duty | Carried where | Owner |
| --- | --- | --- | --- |
| D-1 | R3-07, R3-08, R3-09 (important, source-defect) of the server-class proposal: the table claims (D), (E), (G) unchanged though (I)(6) and (I)(3) redefine them; the canonical form compares one row against a set of images; the topology file's `config_values` column can carry passwords, tokens and connection strings (credential exposure, §11.4.10, §11.4.303(A)) | `task/server-class-proposal` `621674d3` is byte-identical to the round-3 text and references none of them: carried HERE, to be added to that document or filed | conductor |
| D-2 | R3-18 (test-instrumentation, minor) of the same document: the gate triggers on a `class` field no clause defines | same | conductor |
| D-3 | P-1: `trivy_run_scan` can PASS on zero findings when the scan did not run (§11.4.201, security surface: not minor-class); `task/scanner-proposals` `ff588d58` holds a brief that says "UNFILED - owed" | brief on that branch | conductor |
| D-4 | The OWED-GATE-050 contract (`CM-SLSA-L2-PROVENANCE-VERIFIED`) cannot tell a hosted build from a local one and has no hosting check; HLBA-2 leaves the hosted value to it | none yet | conductor |
| D-5 | OWED-GATE-063 (`CM-BUILD-ONCE-PROMOTE-DIGEST`) FAILs "a stage that re-invokes the build" and §11.4.264(A) says "Exactly ONE artifact is produced per release candidate, by ONE build". The HLBA-2 verification rebuild is a second build that is never promoted. Clause 2 states that it runs outside the promotion pipeline; whether OWED-GATE-063 as drafted would flag it is UNCONFIRMED (no gate code exists), and its contract needs an exception sentence for verification rebuilds | none yet | conductor |
| D-6 | OWED-GATE-008 (`CM-BUILD-REPRODUCIBILITY`) accepts a "diff-set fully accounted for by declared non-determinisms"; HLBA-2 compares byte equality. Clause 2 resolves it for HLBA-2 (pin first, an unpinned difference is a mismatch); the OWED-GATE-008 contract is not touched | none yet | conductor |

## Landing steps

Delivery is by pull request (`config/delivery.conf`, `mode=pr`; §11.4.297), one task id `CON-641`, from a clean branch.

1. This document, its evidence directory `docs/qa/hlba2_v2_r2/` and its README row land first, on `task/hlba2-proposal-v2`, in a pull request after review GO. Merge `main` into the branch first so no row another change added to `docs/findings/README.md` is lost (R5-12a). **Trailer route, decided:** `docs/findings/` and `docs/qa/` are outside CON-641's file-scope manifest. The route is to extend that manifest through the engine (R2-21's first option; a conductor action, owner conductor, before the pull request is opened). The reviewed commit `03985c69` has no `Out-of-scope:` trailer and is not amended (§11.4.113); no fifth reason is invented. If the engine change is refused, the pull request description records the `operator-order` reason of §11.4.293 (the operator ordered this proposal) as INTERPRETATION, and the operator decides (Q7).
2. After the operator answers Q1, Q2, Q5 and Q6 and records the decision in a tracked file (§11.4.215), a separate pull request from a fresh branch adds the text between the marker lines to `Constitution.md` as one dated note after §11.4.246, with the Constitution's revision header updated and a `CHANGELOG.md` entry (§11.4.44). The mirror carriers carry a compact §11.4.246; they receive a cross-reference sentence only, not a copy (§11.4.227(B)). Run the propagation and lockstep gates.
3. A third change adds the three `OWED-GATE` rows to `scripts/gates/gate_ledger_deferrals.tsv`; the three gate names are in the canon text (clause 4 and the first paragraph), so the ledger counts them from the corpus. Steps 2 and 3 touch shared single files and land serially (§11.4.297(B)).
4. Before step 1 is merged: run `CM-DOC-REACHABILITY` and the README link gates on the branch AND on `main`, and compare. A FAIL present on both is pre-existing (V2-14: `CM-README-DOC-LINK-FRESHNESS`, `CM-DOC-REVISION-HEADER-PRESENT`) and is filed, not judged against this change; a FAIL only on the branch blocks.
5. **Vehicles.** `task/amend-hlba2-and-server-release-gate` (7 commits not on `main`) is superseded by this proposal: keep it under the tracked item of CON-641 until step 1 merges, then preserve it as a verified `git bundle` (sha256 on the item) and retire it (§11.4.288(B)(4), §9.2); never deleted with unique commits unbundled. `task/server-class-proposal` and `task/scanner-proposals` each land as their own documentation pull request after D-1 to D-3 are carried or filed; until then they stay.

## Open questions for the operator

- **Q1.** Does a consumer that adopts HLBA-2 thereby satisfy §11.4.246's SLSA-L2 requirement for a local build, or only carry extra evidence beside an open gap? v2 decides nothing here. INTERPRETATION: the second.
- **Q2.** Is "provenance signed" in the recorded wording a requirement of the control, or descriptive? v2 treats it as descriptive.
- **Q3.** Is HLBA-2 fleet-wide in intent (a future gate could then refuse non-adopters) or opt-in permanently? v2 states opt-in; once declared, withdrawal is refused.
- **Q4.** Should the third value `not claimed` exist in the rendered line? INTERPRETATION: yes, with a closed reason code and no release effect (clause 5).
- **Q5.** The recorded wording says "independently rebuilt" and, as relayed, requires a rootless build on a separate account and an independent second-account rebuild. Nothing can check independence, so the line now says `rebuild comparison` and the three requirements are UNENFORCED. Do you accept that, or must the independence stay in the wording and the control? INTERPRETATION: accept.
- **Q6.** Clause 4 keeps a mismatch blocking for every descendant release until a waiver covers it, even after a fix commit rebuilds clean (a laundering-proof rule; a false refusal for an honestly fixed non-determinism). Accept the strictness, or allow a softer resolution (for example a tracked root-cause item plus a match at a later commit)? INTERPRETATION: strict.
- **Q7.** If the engine will not extend CON-641's file-scope manifest, may the `operator-order` reason of §11.4.293 be used for `docs/findings/` and `docs/qa/` changes of this item?

## Disposition of review round 1 of v2 (V2-01 to V2-14)

Reviewer: independent subagent, report `hlba_v2_r1` (read-only). NO-GO, nine `important` findings. Codes: **C** closed by text and proven by the model; **U** UNENFORCED, honest; **O** open or not ours.

| ID | Code | Closure in this revision |
| --- | --- | --- |
| V2-01 | C | Clause 2: one record per attempt, written before the next; `attempt` 1..n without a gap (fixture M1: one record with attempt 2 now FAILs gate 1). Clause 3: ` (attempts n)` in the line (M1d). Clause 4: a mismatch between the previous release tag and the release commit blocks (M5), only a scoped waiver releases it (M5w, M5w_wrong_scope). An unrecorded last attempt is listed UNENFORCED. |
| V2-02 | C | Clause 3 defines the outcome over all records of (`subject_sha256`, `source_commit`); gate 3 reads the release commit only (M6: failed then match passes; M1b: mismatch then match says `match no`). |
| V2-03 | C | Clause 2 shapes (a) to (d) incl. `no-built-artifact` with `(none)` and nulls (M7, M7b); types checked by gate 1; `attempt` replaces `rebuild_attempts`; gate 1's golden-FALSE is constructible (G1_carrier_prose_file). |
| V2-04 | C + U | Gate 3 refuses a line for a subject with no record (M2). Completeness of records per shipped subject listed UNENFORCED. |
| V2-05 | C | Clause 1: file `config/hlba2.conf`, keys `records_dir`, `release_note`; claim without declaration FAILs (M3), withdrawal FAILs (M4), non-adopter SKIPs (M3b). Whether git history is readable at the gate is UNCONFIRMED (no gate code). |
| V2-06 | C | "independently" removed from the line; three spellings forbidden outside fences (M9, M9b, fenced carrier G3_carrier_fenced_line); the dropped independence and rootless/second-account requirements are INTERPRETATION, Q5. |
| V2-07 | C | Fixture store separate, same code path; record pattern `*.hlba2.json`; release-note key; fence rule; real carriers (G1_carrier_prose_file, G3_carrier_fenced_line, M5x_other_branch_mismatch). |
| V2-08 | C | Waiver join on the `gate` column (scoped value), validity by `cbg_validate_waiver`; exit codes fixed, `BLOCKED` removed (M5w). Interface read; the column is only logged by the validator, so the join is the gate's own comparison. |
| V2-09 | U | Binding to the shipped file listed UNENFORCED; the element row no longer claims it; trivial subjects excluded in clause 5. M8 shows the gates cannot see it. |
| V2-10 | C + U | Clause 5: `not-claimed` has no release effect and is always available, with the reason; clause 2 binding sentence; a relabel that keeps a digest FAILs (M7c); a relabel that drops the digest is UNENFORCED. |
| V2-11 | C + O | Re-coded below; D-1 to D-6 carried, not closed; §11.4.290(G) citation replaced by "new rule of this note". |
| V2-12 | C | Landing steps 1 to 5: trailer route decided, no amend, vehicles' fate, comparison with `main`, revision header and changelog. Q7 open. |
| V2-13 | C | Canon text names the three gates (first paragraph, clause 4). Whether `gate_ledger.sh` flags a deferral whose name is absent from the corpus was not verified, but the names are now in the corpus. |
| V2-14 | O | Not ours: `CM-README-DOC-LINK-FRESHNESS` and `CM-DOC-REVISION-HEADER-PRESENT` FAIL on `main` too; to be filed as items by the conductor. |

## Disposition of the round 1 to 5 findings

Codes: **R** closed by removal (the element is gone); **T** closed by text (v2 states it); **U** UNENFORCED, honest (listed above, no gate).

| Findings | Code | Reason |
| --- | --- | --- |
| R1-02, R1-20, R2-04, R2-09, R2-10, R2-11, R3-13, R3-12, R4-11, R5-10 | R | Signing, flags, key path and no-network commands left the control. |
| R1-04, R2-06, R2-19, R3-05, R4-05, R5-04, R5-11 | R | Accounts, isolation and run record removed; the one seam rule is listed UNENFORCED. |
| R1-09, R1-10, R2-07, R1-12, R2-12 | R | Server class and v74-specific text: not this subject, parked on `task/server-class-proposal`; referenced there. |
| R1-07 | R + O | The v74 text is gone; the subject for a commit-plus-documents repository is now defined (clause 2 shape (d)). |
| R3-07, R3-08, R3-09, R3-18 | O | NOT closed: carried as D-1 and D-2; the parked document does not reference them. |
| R2-08, R3-10, R3-17 | O | NOT closed: R2-08/R3-10 are P-1, carried as D-3 (still UNFILED); R3-17 is a scanner-proposal text point on its branch. |
| R2-21 | T | Landing step 1 decides the route. |
| R1-19, R2-05, R2-17, R3-04 | R | Hosted-claim and `Current assurance` gates removed; the forbidden spellings are now three and enforced in gate 3. |
| R4-04, R5-03 | O | NOT closed by removal: the hosted value is left to OWED-GATE-050, whose hosting gap is carried as D-4. |
| R1-03 | U | The record has `source_commit`, `build_type` and `external_parameters` but no source URI or invocation field: a smaller record than the SLSA provenance fields; not claimed to carry them. |
| R1-06, R1-13, R1-14, R1-15, R1-16, R1-17, R1-18, R2-13, R2-14, R2-15, R2-16, R2-20, R2-24, R3-19, R3-20, R3-22, R4-07, R4-08, R4-14, R4-15, R4-16, R5-12, R5-13 | T | Header, ToC, links, trailers, delivery and citation hygiene: this document is new and checked by the doc gates; one rendered line replaces the clashing strings. R2-13 and R2-16 are server-class findings, carried with D-1. |
| R1-01, R3-01 | T | The note changes no canon sentence; clause 2 now states how a declared non-determinism is treated (pin first, an unpinned difference is a mismatch); the OWED-GATE-008 contract is carried as D-6. The sentence the previous revision claimed was not in the text. |
| R1-05, R4-06, R5-06 | T | One record per attempt, the outcome over all records, a mismatch that no later record erases (see V2-01, V2-02). |
| R5-07 | T | Effect of `rebuild-failed` and `not-attempted` stated: none, with the reason (clause 5; V2-10). |
| R1-08, R3-11 | T + O | The rebuild is stated to be a verification rebuild outside the promotion pipeline that ships nothing; the OWED-GATE-063 conflict is carried as D-5, not closed. |
| R1-11, R2-22 | T | The Marks section says what is RECORDED and what is not. |
| R1-01 (citation) | T | The previous revision cited §11.4.290(G) for "every release class"; that anchor concerns PROVISIONAL-DONE release duty and says no such thing; the rule is now marked a new rule of this note. |
| R2-01, R3-15, R3-16, R4-10 | R | The reading rule, `Current assurance` set and the mismatch-wording clause are gone. |
| R2-02, R3-02, R4-02, R4-01, R5-02 | T | One block; mismatch blocks every class (gate 2, new rule of this note); `result` is computed from the digests by gate 1; every record of the window is read. R4-02 is closed only to the extent records are truthful (UNENFORCED). |
| R2-18, R2-25, R3-14, R4-09, R5-08 | R | One subject, one digest, one line per subject; OCI extras and builder-id equality removed. |
| R2-03 | U | The trivial-subject class is excluded in clause 5; whether a declared subject is one is a review obligation. |
| R3-03, R4-03, R5-01 | R | The manifest and its vacuous aggregate are gone. |
| R5-05 | T | Opt-in with SKIP `hlba2-not-declared` (clause 1), without a silent evasion (V2-05). |
| R2-23 | R | No invocation identity field. |
| R3-06, R4-12, R5-09, R3-21, R4-13 | U / T | R4-12 and R5-09: waiver-to-record join is UNENFORCED. R3-21: attendance is UNENFORCED. R3-06 and R4-13: the document is self-contained and every gate has fixtures and a needle. |

## Not verified

Not run: any build, rebuild, signing or verification; the three gates (they do not exist, only the author's model of them does: 27 fixtures, 16 mutations, all in `docs/qa/hlba2_v2_r2/`; the model encodes this document's text and proves the rules are decidable and the fixtures discriminate, not that gate code will match it). Whether git history and tag ancestry (clause 1 withdrawal, clause 4 window) are readable by a gate at release time, and how the "previous release tag" is found in a repository with no tag, was not verified. `cbg_validate_waiver` was read, not run against a scoped `gate` value. Canon was checked verbatim only for the four quotations of the previous revision; other canon sections are cited by number. Whether the three exit codes match each gate's wrapper convention, and whether `gate_ledger.sh` accepts the new rows, was not checked. Findings of rounds 1 to 5 are mapped from one-line summaries, so a mapping may be coarser than the finding. Whether the §11.4.293 `operator-order` reason applies is the operator's decision (Q7).
