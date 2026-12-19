# Proposal v2 — HLBA-2 local build assurance, reduced to one record (amendment note to §11.4.246)

**Revision:** 3
**Last modified:** 2026-12-19T20:30:00Z

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19T20:30:00Z |
| Status | draft |
| Status summary | PROPOSAL, not landed: `Constitution.md` is NOT edited. A structural replacement of `hlba2_proposal.md` (revision 5 on the branch `task/amend-hlba2-and-server-release-gate`, five NO-GO rounds). Revision 3 answers review round 2 of the fresh budget (HR2-01 to HR2-14, NO-GO) by REMOVING constructs, not by adding them: every git-history construct is gone and the control reads one input, the tree of the release commit. The gate model is now generated from one decision table and checked by a mechanical mutation set ([evidence](../qa/hlba2_v2_r3/README.md)). Needs independent review (§11.4.142, §11.4.209) and operator sight before any edit to `Constitution.md`. |
| Issues | Roadmap-Item: CON-641 (the tracker row for the SLSA-L2 gap; this is its proposal text, not its closure) |
| Issues summary | CON-641 stays open: nothing here builds, rebuilds or compares anything. Eight duties lost by earlier closures or found by review are carried as entries D-1 to D-8, each UNFILED - owed, none claimed closed. |
| Fixed | — |
| Fixed summary | — |
| Continuation | Review round 3 of the fresh budget (§11.4.276, `R_max` 5). On GO, land by the [Landing steps](#landing-steps), then the operator answers the [Open questions](#open-questions-for-the-operator). |

## Table of contents

- [Why a replacement](#why-a-replacement)
- [Element-by-element: kept and removed](#element-by-element-kept-and-removed)
- [Marks](#marks)
- [Proposed text](#proposed-text)
- [The decision table](#the-decision-table)
- [UNENFORCED, stated honestly](#unenforced-stated-honestly)
- [Gates](#gates)
- [Class inventory of defects seen in rounds 1 to 5](#class-inventory-of-defects-seen-in-rounds-1-to-5)
- [Signing is not part of the control](#signing-is-not-part-of-the-control)
- [Carried duties, tracked deferrals](#carried-duties-tracked-deferrals)
- [Landing steps](#landing-steps)
- [Open questions for the operator](#open-questions-for-the-operator)
- [Disposition of review round 2 of v2 (HR2-01 to HR2-14)](#disposition-of-review-round-2-of-v2-hr2-01-to-hr2-14)
- [Disposition of review round 1 of v2 (V2-01 to V2-14)](#disposition-of-review-round-1-of-v2-v2-01-to-v2-14)
- [Disposition of the round 1 to 5 findings](#disposition-of-the-round-1-to-5-findings)
- [Not verified](#not-verified)

## Why a replacement

Revision 5 of the first proposal used its five rounds and every round returned NO-GO (`hlba_r1` to `hlba_r5` under the review scratch directory, read-only). Each revision added records, gates and terms to close the last round's findings, and the next round found holes in the new surface. The replacement is smaller on purpose.

Round 2 of the replacement (HR2-01 to HR2-14) showed the same pattern at a smaller scale. Diagnosis, from the round-2 report: each round the text grew constructs that the next review proved undecidable (a window over git history, a "previous release tag", withdrawal detected through history, attempt-gap detection, rules about commits that no tree could hold, an unstated tracked-or-hosted reading), and the author's model drifted from the text (12 of 12 reviewer mutations of the model survived). Revision 3 therefore does two things. (1) It defines the control over ONE well-defined input, the tree of the release commit, and deletes every construct that needs git history, tags, ancestry or a host directory; what that gives up is listed in [UNENFORCED](#unenforced-stated-honestly) with the exact evasion each permits. (2) It writes the gate rules once, as a decision table, and generates the model's fixtures and expected outcomes from that table.

## Element-by-element: kept and removed

Test applied to each element: what can a reviewer check from this document alone, using only the files tracked in one commit? An element that needs git history, a tag, a trust root, the owner or mode of a copied file, or a location the document does not define was removed. Revision 3 changes only the rows marked CHANGED.

| Element | Checkable from the document and the tree alone? | Verdict | Why |
| --- | --- | --- | --- |
| One comparison record per rebuild, one tracked file each (10 fields, below) — CHANGED: the `attempt` field is gone | Yes: closed sets, 64-hex digests, equality of digests against `result` | KEPT | The control itself. The number of records of a subject is the number of recorded rebuilds; whether every rebuild was recorded is UNENFORCED. |
| Verifier seam that is not the build account writes the record | No: who ran what is not in the record | KEPT as a requirement, listed UNENFORCED | The rule is the point of the control; no gate pretends to check it. |
| `build_digest` equals `subject_sha256` | Yes, but both are writer-filled | KEPT, NOT claimed to bind the record to the shipped file | The binding to the shipped file is UNENFORCED. |
| `builder_id_declared`, `build_type`, `external_parameters` | Presence and type only | KEPT as declared values | Their truth is UNENFORCED; no gate gives them weight. |
| One rendered line per subject the note claims, from ALL records of the subject — CHANGED | Yes: re-render and compare | KEPT | The release-note carrier. |
| Mismatch blocks every release class, wherever its record is tracked — CHANGED: no window, no tag, no ancestry | Yes: reads `result` of tracked records | KEPT | New rule of this note (no canon sentence says it). A mismatch is per `subject_sha256`: a rebuilt, different file is a different subject. |
| §11.4.271 waiver as the only route past a FAIL that has a scope — CHANGED: covers gates 1 to 3 | Yes: the scoped value is compared to the register's `gate` column | KEPT, with a stated precondition on `cbg` (D-7) | One exit per waivable row. |
| `not-claimed` with a closed reason code, shapes defined | Yes | KEPT, three codes | `no-built-artifact`, `not-attempted`, `rebuild-failed`. |
| Opt-in by a tracked declaration file; a claim line without a declaration is refused — CHANGED: no withdrawal rule | Yes: a tracked path and the claim rule | KEPT | Withdrawal by deleting the declaration is UNENFORCED. |
| Previous-release-tag window, ancestry, shallow-clone handling, git-history withdrawal test, attempt numbering and gap detection | No: undecidable from the text alone (HR2-02, HR2-03) | REMOVED | Each is listed UNENFORCED with the evasion it permits. |
| `records_dir` and `release_note` keys of a configuration file | Needed a location the text did not fix (HR2-01) | REMOVED | Records are every tracked file named `*.hlba2.json`; the release note and heading are arguments of the release tooling. |
| Three OS accounts, run record, owner/mode/ACL facts | No: false on any copy | REMOVED | R4-05, R5-04. |
| Release subject manifest | No: an empty or incomplete manifest passes vacuously | REMOVED | R4-03, R5-01. Completeness is UNENFORCED. |
| Hosted verification verdict and hosted builder-id set | No: needs a trust root | REMOVED | Left to OWED-GATE-050, with its hosting gap carried as D-4. |
| Signing and verification commands, no-network containers, mount lists | No: first run never captured | REMOVED from the control | See [Signing is not part of the control](#signing-is-not-part-of-the-control). |
| Key custody, passphrase, operator attendance; `independence_tier`; OCI digests | No | REMOVED | Listed UNENFORCED where relevant. |
| `Current assurance` closed set and the reading rule for §11.4.246 | Yes, but it rewrites an anchor | REMOVED | Whether the record satisfies §11.4.246 is an operator question (Q1). |
| The word "independently" in the rendered line | The rebuild's independence is not checkable | REMOVED | Q5. |
| Server-software class, scanner text | Not this subject | REMOVED, duties carried as D-1 to D-3 | Parked on their own branches. |

## Marks

- **RECORDED** — an operator decision whose record exists. The decision of 2026-12-18 that CON-641 is redefined as a local build assurance control with the wording "local build, provenance signed, independently rebuilt: match yes/no" lives only in the conductor's session memory, relayed, not verbatim; no tracked file holds it (§11.4.215: not binding until tracked; a tracked decision record is OWED). Nothing in this document is marked RECORDED beyond the name HLBA-2 and the two values `match yes` and `match no`.
- **INTERPRETATION (UNCONFIRMED)** — the author's reading; binds nothing until the operator confirms (§11.4.66). Each is an open question: Q2 to Q8 below.
- **UNCONFIRMED** — a fact not established by a captured read or run.
- **MEASURED** — read in this session. Canon quotations below were matched verbatim against `Constitution.md` at `main` `289c137b` (by the round-2 reviewer); cosign facts were read from `--help` of the pinned v3.1.7 binary, no network; the waiver validator was read in `scripts/lib/critical_blocker_gate.sh` and run by the round-2 reviewer in a sandbox (blank producer: PASS, source line 400).

## Proposed text

Only the text between the two marker lines is proposed for `Constitution.md`, as one dated amendment note placed after the §11.4.246 block. No new anchor number is proposed (extend, never restate, §11.4.227). It adds a new rule of its own (the mismatch rule, clause 4); it changes no canon sentence. §11.4.246 says "SLSA-L2 = signed provenance describing source URI + commit hash + builder identity + invocation + artifact hash, on hosted tamper-resistant build platform" and "CURRENT below L2 without tracked item is violation"; HLBA-2 does not change either sentence. The clauses define terms; the [decision table](#the-decision-table) is normative for every outcome of a gate.

BEGIN PROPOSED TEXT

**Amendment note (date at landing, §11.4.246): HLBA-2, an opt-in local build comparison record.** HLBA-2 (Helix Local Build Assurance, level 2) is a project-defined control. It is NOT SLSA-conformant and no external party verifies it. It does not change §11.4.246, does not relax REPRODUCIBLE or HERMETIC, and does not decide whether a local build meets the SLSA-L2 requirement (that stays an operator decision, §11.4.66). A hosted-platform build is outside this note. In the section of a release note that a gate reads (clause 3), outside fenced blocks, the spellings "SLSA", then optionally a space or hyphen, optionally "Build" and a space or hyphen, then "L" or "Level", optionally a space or hyphen, then "2" (any case; for example "SLSA L2", "SLSA-L2", "SLSA Build L2", "SLSA Level 2") are never used, not even to negate them; the lawful wording is "HLBA-2 is not a SLSA conformance claim". Gates: `CM-HLBA2-RECORD-VALID`, `CM-HLBA2-MISMATCH-BLOCKS-RELEASE`, `CM-HLBA2-LINE-FROM-RECORD`.

0. **Input.** Every gate reads one input: the files TRACKED in the tree of the release commit (read from that commit's tree, `git ls-tree` and `git show`; the working directory, untracked files and git history are never read), and two arguments from the release tooling: the path of the release note, and optionally a heading line (clause 3). A record never names the commit being released: its `source_commit` names the commit that was built. Records written for earlier releases are tracked files carried forward in the tree, so no record has to refer to the commit that contains it and no regress arises. The waiver register is read through `cbg_validate_waiver` of `scripts/lib/critical_blocker_gate.sh`, with the consumer's own `cbg` binding; the gates receive from it only the list of `gate` values it reports VALID.
1. **Opt-in and claims.** A consumer declares HLBA-2 by tracking the file `config/hlba2.conf` (its content is reserved and ignored). A claim line is a line that, after the normalisation of clause 3, starts with `Local build assurance (HLBA-2), `. A consumer with no declaration and no claim line in the section is neither passed nor failed: its three gates SKIP. A consumer with no declaration and a claim line FAILs all three gates. Only a line that matches the claim rule is a claim: a note that says "this project does not adopt HLBA-2" is not one. The declaration is made only where the waiver precondition of clause 4 holds.
2. **The record.** A verifier seam that is not the account that ran the build writes one record per rebuild of a subject (a file the consumer ships, labelled, with its sha256), before the next rebuild starts, never edited afterwards. A record is one tracked file whose name ends `.hlba2.json` (anywhere in the tree; a consumer's own test fixtures use another suffix), holding one JSON object with exactly these 10 fields: `subject_name`, `subject_sha256`, `source_commit` (40 or 64 lowercase hex, for a SHA-1 or a SHA-256 object format; upper case is refused), `build_type` (non-empty string), `external_parameters` (JSON object), `builder_id_declared` (non-empty string; no gate gives it weight), `build_digest`, `rebuild_digest`, `result` (`match`, `mismatch` or `not-claimed`), `reason_code`. `subject_name` is a label chosen by the writer, not a file name: 1 to 128 characters of `A-Z a-z 0-9 _ . / -`, or the literal `(none)`, and it never matches the spelling rule above. All digests are 64 LOWERCASE hex. Shapes, a closed list: (a) `match` or `mismatch`: the three digest fields are set, `build_digest` equals `subject_sha256`, `result` is `match` exactly when `build_digest` equals `rebuild_digest`, `reason_code` is `null`. (b) `not-claimed` with `rebuild-failed`: `subject_sha256` and `build_digest` set and equal, `rebuild_digest` `null`. (c) `not-claimed` with `not-attempted`: as (b). (d) `not-claimed` with `no-built-artifact` (the release ships no built file): `subject_name` is `(none)`, the three digest fields are `null`. The name `(none)` is used only in shape (d). A rebuild that produced an output is recorded `match` or `mismatch`, never `not-claimed`. One `subject_name` has one `subject_sha256` and the reverse. A shape (d) record and a record of another shape never share a `source_commit`. The rebuild is a verification rebuild run outside the promotion pipeline: its output is never shipped or promoted (§11.4.264). Differences the consumer's build declares as non-deterministic (§11.4.246) are pinned before the digests are taken; an unpinned difference is a `mismatch`. Records are append-only.
3. **One line.** Over ALL records of one `subject_name` the outcome is: any `mismatch` gives `match no`; otherwise any `match` gives `match yes`; otherwise `not claimed (<code>)`, with the first of `rebuild-failed`, `not-attempted`, `no-built-artifact` that any record carries. The gate reads the SECTION of the release note given by the heading argument: with a heading, the single line equal to it and the lines after it up to the next line that starts with the same or fewer `#` characters and a space (a heading that is absent, occurs twice or does not start with `#` is BLIND); without a heading, the whole file. Fenced blocks (lines between lines that start with three backticks, after any indentation) are not read. ONE claim rule serves clause 1 and this clause: a line is normalised by removing leading white space, then one list marker (`-`, `*`, `+`, `>`, or digits followed by `.` or `)`), then white space; a claim line starts, once normalised, with `Local build assurance (HLBA-2), `, then the subject name, then `: `, then `rebuild comparison: match yes`, or `rebuild comparison: match no`, or `not claimed (<code>)`; the first two forms end with ` (records <n>)` when n, the number of records of that subject name, is more than 1. A claim line is refused when it has no `: ` after its name, when its name has no record, when it is repeated, or when its text is not the rendering. A note may omit the line of a subject: no claim is made.
4. **A mismatch blocks.** While any tracked record has `result` `mismatch`, `CM-HLBA2-MISMATCH-BLOCKS-RELEASE` refuses the release in every release class (new rule of this note). A later `match` record of the same `subject_sha256` does not erase it (§11.4.264 calls "rebuilding to get a different result" something that "launders a real failure into a pass"); a rebuilt different file has a different `subject_sha256` and is not blocked. A FAIL that has a waiver scope in the table is passed only by a §11.4.271 waiver whose register `gate` column holds exactly `<gate name>:<scope>` and which `cbg_validate_waiver` reports VALID; the gate then exits 0 for that scope and prints the waiver id. Precondition, stated: a waiver is accepted only where `cbg` rejects a waiver with an empty producer column, rejects an authoriser equal to the producer, and resolves the tracked item in a bound store (§11.4.271(B)/(D), §11.4.240). The shipped `cbg` does not do the first and the last of these (D-7); until D-7 is closed no waiver is honoured, no FAIL with a scope has an exit, and a consumer does not declare HLBA-2.
5. **Effect and honest boundary.** For a declared consumer a release proceeds only when each of the three gates exits 0; an exit of 1 or 2 refuses it in every release class, and the table gives the lawful exit of every FAIL (a waiver, or, for a claim without a declaration, declaring or removing the line; a BLIND is cured by fixing the input). HLBA-2 never obliges a build comparison: `not claimed` is always writable and the line then says so; it obliges that what is recorded, what is claimed and what mismatched agree. It detects only what the tracked records of the commit show. It does not detect a malicious commit, a compromised dependency, a forged or deleted record, an unrecorded rebuild, a rebuild that was not independent, or a record about a file that is not the shipped file; a subject whose bytes are a function of the source tree alone (an archive of the commit) yields no evidence and is not a valid subject. A consumer that adopts HLBA-2 lists in its own record of the control what it does not enforce, at least the items of the UNENFORCED table, each marked UNENFORCED.

END PROPOSED TEXT

## The decision table

This table is the one place where the outcome of each gate is written. `decision_table.tsv` in the evidence directory is its source; the model implements exactly these rows, the fixtures and expected exit triples are generated from it (fixture file names are the row id in lower case with `_`, two underscores, and the recipe name), and `render_table.py --check` verifies that this section equals the rendering. Exit codes: 0 PASS, 1 FAIL, 2 BLIND (an instrument that cannot see; never a pass), 3 SKIP. Gate `all` is a preamble row: the first of P1a, P1b, P2, P3 that fires sets all three gates; otherwise gates 1, 2 and 3 are evaluated, and a gate exits 2 if a BLIND row of it fires, else 1 if a FAIL row fires for a scope that no VALID waiver covers (`<gate name>:<scope>`, scope kinds: `path` the tracked path of the record file, `sha` the `subject_sha256`, `name` the `subject_name`, `note` the word `note`, `store` the word `store`; `none` means not waivable), else 0. "Claim line" and "forbidden spelling" are the rules of the proposed text. Decisions made once: digests are lowercase only; `source_commit` is 40 or 64 lowercase hex; the spelling rule is refused in every use including negation; a name has one digest and a digest has one name.

<!-- DECISION-TABLE BEGIN -->
| Row | Gate | Exit | Waiver scope | Fires when | Trigger fixtures | Near-miss fixtures (must not fire) | Also fires |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P1a | all | 2 | none | the release note file is not tracked in the release commit's tree | `note_missing` | `note_no_heading_arg` | - |
| P1b | all | 2 | none | a heading argument is given and it does not start with `#`, or its exact line occurs zero times or more than once in the note | `heading_missing`, `heading_dup`, `heading_not_hash` | `heading_picks_other_section` | - |
| P2 | all | 1 | none | no `config/hlba2.conf` is tracked and the section holds a claim line | `undeclared_claim`, `undeclared_claim_bullet` | `undeclared_negation_carrier`, `undeclared_claim_fenced` | - |
| P3 | all | 3 | none | no `config/hlba2.conf` is tracked and the section holds no claim line | `undeclared_silent` | `declared_base` | - |
| R1-01 | 1 | 1 | path | a record file is not a JSON object | `rec_unparsable`, `rec_array` | `prose_file_not_suffix` | - |
| R1-02 | 1 | 1 | path | a record's key set is not exactly the 10 fields | `rec_missing_field`, `rec_extra_field` | - | - |
| R1-03 | 1 | 1 | path | `build_type` is not a non-empty string | `build_type_empty` | - | - |
| R1-04 | 1 | 1 | path | `external_parameters` is not a JSON object | `ext_params_string` | - | - |
| R1-05 | 1 | 1 | path | `builder_id_declared` is not a non-empty string | `builder_empty` | - | - |
| R1-06 | 1 | 1 | path | `source_commit` is not 40 or 64 lowercase hex | `commit_upper`, `commit_41` | `commit_64_lower` | - |
| R1-07 | 1 | 1 | path | `subject_name` is neither `(none)` nor 1 to 128 characters of `[A-Za-z0-9_./-]` | `name_space`, `name_star` | `name_dir_dot` | - |
| R1-08 | 1 | 1 | path | `subject_name` matches the forbidden-spelling rule | `name_slsa` | `name_conformance` | - |
| R1-09 | 1 | 1 | path | `result` is not `match`, `mismatch` or `not-claimed` | `result_pass` | - | - |
| R1-10 | 1 | 1 | path | result is match/mismatch and a digest field is not 64 lowercase hex | `digest_malformed`, `digest_upper` | - | - |
| R1-11 | 1 | 1 | path | result is match/mismatch, digests well formed, and `build_digest` differs from `subject_sha256` | `build_ne_subject` | - | - |
| R1-12 | 1 | 1 | path | result is match/mismatch, digests well formed, and `result` is not `match` exactly when `build_digest` equals `rebuild_digest` | `result_ne_digests` | - | - |
| R1-13 | 1 | 1 | path | result is match/mismatch and `reason_code` is not null | `reason_on_match` | - | - |
| R1-14 | 1 | 1 | path | result is `not-claimed` and `reason_code` is not one of the three codes | `code_unknown` | - | - |
| R1-15 | 1 | 1 | path | `not-claimed` with `rebuild-failed` or `not-attempted`: `subject_sha256` or `build_digest` is not 64 lowercase hex, or they differ | `nc_digest_bad` | - | - |
| R1-16 | 1 | 1 | path | `not-claimed` with `rebuild-failed` or `not-attempted`: `rebuild_digest` is not null | `nc_rebuild_set` | - | - |
| R1-17 | 1 | 1 | path | `not-claimed` with `no-built-artifact`: `subject_name` is not `(none)` or one of the three digest fields is not null | `d_name_a`, `d_digest_set` | - | - |
| R1-18 | 1 | 1 | path | `subject_name` is `(none)` in a shape other than `no-built-artifact` | `none_name_on_b` | - | - |
| R1-19 | 1 | 1 | store | one `subject_name` has two `subject_sha256` values, or one `subject_sha256` has two names | `one_name_two_sha`, `one_sha_two_names` | `same_sha_two_files` | - |
| R1-20 | 1 | 1 | store | a `no-built-artifact` record and a match/mismatch/rebuild-failed/not-attempted record share a `source_commit` | `d_beside_match` | `d_other_commit` | - |
| R2-01 | 2 | 2 | none | no tracked file name ends in `.hlba2.json` | `no_records` | - | - |
| R2-02 | 2 | 1 | sha | a `subject_sha256` has at least one record with `result` `mismatch` | `mismatch_alone`, `mismatch_then_match` | `other_subject_match` | - |
| R3-01 | 3 | 1 | note | an unfenced line of the section matches the forbidden-spelling rule | `slsa_l2`, `slsa_level_2`, `slsa_dash`, `slsa_build`, `slsa_negation` | `slsa_fenced`, `slsa_paraphrase` | - |
| R3-02 | 3 | 1 | note | a claim line has no `: ` after its name | `claim_no_colon` | - | - |
| R3-03 | 3 | 1 | name | a claim line names a `subject_name` that no record carries | `forged_plain`, `forged_bullet`, `forged_indented`, `forged_indented_bullet`, `forged_numbered`, `forged_quote` | `forged_fenced`, `forged_other_section`, `omit_line`, `prose_mentions_hlba2` | - |
| R3-04 | 3 | 1 | name | two claim lines name the same subject | `two_lines` | - | - |
| R3-05 | 3 | 1 | name | a claim line's text after the name differs from the rendering of that subject's outcome | `line_lies`, `line_no_records_suffix`, `line_wrong_code` | `line_equals_rendering` | - |
<!-- DECISION-TABLE END -->

## UNENFORCED, stated honestly

No gate checks any of these; each is a review obligation (§11.4.142) or an OWED item, and none is hidden behind a field the writer fills in. The first block is what revision 3 gave up by reading only the tree, each with the exact evasion it permits.

| Not enforced | Why no gate can check it; the evasion it permits | Where it is tracked |
| --- | --- | --- |
| A record file is not deleted, moved or renamed away from the `.hlba2.json` suffix | Gates read the tree at one commit and no history. EVASION: delete the mismatch record (or rename it `a.hlba2.json.bak`) in the release commit; gate 2 then sees nothing | §11.4.268, OWED; review of the diff of the records |
| History is not rewritten (amend, rebase, force) | History is never read. A rewrite that keeps the tree the same changes no gate result, so it is NOT an evasion by itself; it matters only together with the deletion above (§11.4.113 forbids force-push) | §11.4.113 |
| The declaration is not withdrawn | EVASION: delete `config/hlba2.conf` and write no claim line: all three gates SKIP. Writing a claim line without the declaration FAILs (P2) | Review obligation; Q3 |
| The heading passed by the release tooling is the release being cut | The gate cannot tell which release the tooling meant. EVASION: tooling that passes another release's heading (or none, reading the whole file) reads another section | Review obligation of the release tooling |
| The release tooling calls the three gates on the release commit's tree | No gate sees its own invocation | Wiring, owed with the gate code |
| A claim line may be absent | A note that omits a subject makes no claim; completeness of lines is not required (a recorded mismatch still blocks) | Review obligation |
| The verifier seam is a different account from the build | Account identity is not in the record | Review obligation; host accounts are an operator action (§12) |
| The rebuild was independent (different account, rootless build, second account) | Not in the record; the line therefore does not say "independently" | Q5 |
| `builder_id_declared` is trustworthy | No trust root is defined | Hosted builder identity stays with OWED-GATE-050 (D-4) |
| `source_commit` is the commit that was built, and the rebuild used the same inputs | It is writer-filled and never compared with the release commit | Review obligation |
| Every rebuild was recorded (an attempt left unwritten) | The count of records is the count of recorded rebuilds; there is no numbering to show a gap | §11.4.268, OWED |
| Every shipped subject has a record | No list of shipped files exists (the manifest was removed) | Review obligation |
| The record's subject is the shipped file | `subject_sha256` is writer-filled; no gate hashes the shipped file | Review obligation |
| A subject that is a function of the source tree alone is not declared | Cannot be told from the record | Review obligation (clause 5) |
| A rebuild that produced output is not relabelled `not-claimed` with its digests dropped | The record is valid; EVASION: write `rebuild-failed` instead of `mismatch`. A relabel that keeps a rebuild digest FAILs (R1-16) | §11.4.268, OWED |
| Record fields are true | Self-reported | §11.4.268, OWED |
| Signing, key custody, operator attendance | Not part of the control (below) | Q2 |
| Paraphrases of "SLSA level 2" in a note, other than the refused spellings | A prose check fires on carriers | Review obligation |
| A tracked file named `*.hlba2.json` that is not a record (a consumer's test fixture) | It is read as a record; use another suffix | Clause 2 |

## Gates

Three gates, each reading the tracked tree of the release commit and, for gate 3, the release-note section by the one claim rule. Gate code is a separate work item and NOT claimed shipped (§11.4.6, §11.4.227); at landing each gets the next free `OWED-GATE-NNN` row in `scripts/gates/gate_ledger_deferrals.tsv` (212 was the last at the round-2 review, re-read then). The outcome of each gate is the [decision table](#the-decision-table); this section adds only the test arrangement. Each gate takes the tree to read as an argument: in production the release commit's tree; for its tests a separate fixture tree read by the same code path. Needles, golden-TRUE and golden-FALSE fixtures live ONLY in a fixture tree, never in the consumer's tracked records (a fixture record in the consumer's tree would be read as a record). Each gate's control needle: a known-valid record in the fixture tree must pass gate 1 (else BLIND); a known `mismatch` record must make gate 2 FAIL (else BLIND); the rendering of a known record must equal the known line (else BLIND).

| Gate | Row ids | Golden-TRUE (must FAIL) | Golden-FALSE with carrier (must NOT FAIL) |
| --- | --- | --- | --- |
| `CM-HLBA2-RECORD-VALID` | R1-01 to R1-20 | a record that does not parse, a `match` with two different digests, a `not-claimed` that keeps a rebuild digest, one name with two digests | a prose file and a `.json` file that is not a record suffix (`prose_file_not_suffix`); a 64-hex lowercase `source_commit` (`commit_64_lower`); a label with a dot and a slash (`name_dir_dot`) |
| `CM-HLBA2-MISMATCH-BLOCKS-RELEASE` | R2-01, R2-02 | a `mismatch` followed by a `match` of the same digest; a waiver scoped to another digest | a `match` of another subject beside the declared one (`other_subject_match`); a mismatch with its exact scoped valid waiver (exit 0) |
| `CM-HLBA2-LINE-FROM-RECORD` | R3-01 to R3-05 | a `mismatch` whose line says `match yes`; a forged line for a subject with no record in each of six decorations (plain, bullet, indented, indented bullet, numbered, quote); two lines for one subject | the same forged line inside a fenced block, in another release's section, or a prose mention of HLBA-2; the text "SLSA L2" quoted inside a fence |

Mutation checks (owed with the gate code) are fixed by the model in the evidence directory. The set that is claimed, and only that set: for each of the 31 rows of the table, one mutant in which the row never fires and one in which it always fires (62), plus nine named construct mutants (no list-marker strip, no indent strip, fence handling off, section by heading off, record suffix `.json`, waiver never honoured, waiver always honoured, waiver of any scope of the gate, BLIND reported as FAIL). All 71 are killed by the 124 generated fixtures ([results](../qa/hlba2_v2_r3/mutation_results.txt)). NOT claimed: that every sub-condition inside a row is killed by a mutation. Eight hand-picked sub-condition mutants were run separately; two survived the first fixtures, two fixtures were added for them, and all eight are now killed ([results](../qa/hlba2_v2_r3/mutation_sub_results.txt)); that list is not exhaustive and the unlisted sub-conditions were not tried.

## Class inventory of defects seen in rounds 1 to 5

| Class | Instances (examples) | How v2 closes it |
| --- | --- | --- |
| K1. A fact a document cannot establish is made a gate input (owner or mode of a copy, a builder id, attendance) | R4-05, R5-03, R5-04, R3-21 | Removed; listed UNENFORCED |
| K2. A gate fires on the wrong subject or on non-adopters | R1-19, R3-03, R4-03, R5-05, HR2-08 | Gates read record fields only; one claim rule; SKIP when not declared |
| K3. An aggregate over an unbounded set passes vacuously | R5-01, R4-03 | No manifest; each claim stands on its record |
| K4. Two copies or two definitions of one rule | R4-01, R5-06, R2-01, HR2-05 | One block; one record shape; one claim rule applied to detection and to rendering |
| K5. Repository-specific or unrelated subjects inside universal text | R1-07, R1-09, R1-10, R3-07 | Removed; duties carried as D-1 to D-3 |
| K6. Contradiction with canon | R1-01, R3-01, R3-11 | The note states it changes no canon sentence |
| K7. A rule that needs git history, tags, ancestry or a host directory | HR2-01, HR2-02, HR2-03 | Removed; the input is the tracked tree of one commit; the evasions are listed UNENFORCED |
| K8. The author's model drifts from the text, and the claim "every rule is proven" is false | HR2-07 | The model implements one decision table; fixtures and expected outcomes are generated from it; the claim is limited to the mechanical set |

## Signing is not part of the control

The recorded wording mentions "provenance signed". v2 does not make signing part of the control, because every signing control proposed in rounds 1 to 5 needed a key custody rule, a no-network container recipe or an attendance rule that no gate could check, and none was ever run (UNCONFIRMED). Facts only, from `--help` of the pinned cosign `v3.1.7`, no network: `attest-blob` lists the flags `--bundle`, `--key`, `--predicate`, `--signing-config` and `--type`; `verify-blob-attestation` lists `--bundle`, `--check-claims`, `--key`, `--rekor-threshold`, `--timestamp-threshold`, `--trusted-root` and `--type`. Whether a consumer signs its record is its own choice and adds no value to the three gates; whether the operator's wording requires it is open question Q2.

## Carried duties, tracked deferrals

Duties that earlier closures (code R or T in the round 1 to 5 table) lost or left half-done, or that review found. None is claimed closed here and none has a tracker id yet (checked by the round-2 reviewer at `8a95adf3` and at `main` `289c137b`: 0 hits): each is UNFILED - owed, to be filed by the conductor through the §11.4.202 `BUG` directive at once (§11.4.302(B)); an id is minted by the engine only. Owner: the conductor, until an id exists.

| Entry | Duty | Carried where | Owner |
| --- | --- | --- | --- |
| D-1 | R3-07, R3-08, R3-09 (important, source-defect) of the server-class proposal: the table claims (D), (E), (G) unchanged though (I)(6) and (I)(3) redefine them; the canonical form compares one row against a set of images; the topology file's `config_values` column can carry passwords, tokens and connection strings (credential exposure, §11.4.10, §11.4.303(A)) | `task/server-class-proposal` `621674d3` is byte-identical to the round-3 text and references none of them: carried HERE, to be added to that document or filed | conductor |
| D-2 | R3-18 (test-instrumentation, minor) of the same document: the gate triggers on a `class` field no clause defines | same | conductor |
| D-3 | P-1: `trivy_run_scan` can PASS on zero findings when the scan did not run (§11.4.201, security surface: not minor-class). Also carried with it: R1-12 (the Trivy, §11.4.184 point) and R3-17 (a scanner-proposal text point), neither of which the parked documents mention by id (round-2 review, HR2-12); where each belongs is UNCONFIRMED | `task/scanner-proposals` `ff588d58` holds a brief that says "UNFILED - owed" | conductor |
| D-4 | The OWED-GATE-050 contract (`CM-SLSA-L2-PROVENANCE-VERIFIED`) cannot tell a hosted build from a local one and has no hosting check; HLBA-2 leaves the hosted value to it | none yet | conductor |
| D-5 | OWED-GATE-063 (`CM-BUILD-ONCE-PROMOTE-DIGEST`) FAILs "a stage that re-invokes the build" and §11.4.264(A) says "Exactly ONE artifact is produced per release candidate, by ONE build". The HLBA-2 verification rebuild is a second build that is never promoted. Clause 2 states that it runs outside the promotion pipeline; whether OWED-GATE-063 as drafted would flag it is UNCONFIRMED (no gate code exists), and its contract needs an exception sentence for verification rebuilds | none yet | conductor |
| D-6 | OWED-GATE-008 (`CM-BUILD-REPRODUCIBILITY`) accepts a "diff-set fully accounted for by declared non-determinisms"; HLBA-2 compares byte equality. Clause 2 resolves it for HLBA-2 (pin first, an unpinned difference is a mismatch); the OWED-GATE-008 contract is not touched | none yet | conductor |
| D-7 | `cbg_validate_waiver` (`scripts/lib/critical_blocker_gate.sh`) accepts a waiver whose `producer` column is blank (the authoriser-equals-producer test is guarded by `[ -n "$producer" ] && …`, line 400; measured by the round-2 reviewer: `VERDICT: PASS`, with the evidence line "each rostered to a non-producer authoriser" although no producer was compared), and with no tracked-item store bound it accepts any well-formed id (`tracked-item-resolution=unverified`). Both are weaker than §11.4.271(B)/(D) and §11.4.240. A defect of an already-shipped component, to be filed in its own right (§11.4.302); HLBA-2 states the dependence in clause 4 | none yet | conductor |
| D-8 | Two doc gates FAIL on `main` `289c137b` and on this branch with identical lists, so pre-existing (V2-14): `CM-README-DOC-LINK-FRESHNESS` (CONTINUATION row 21 vs document 22) and `CM-DOC-REVISION-HEADER-PRESENT` (6 files) | none yet | conductor |

## Landing steps

Delivery is by pull request (`config/delivery.conf`, `mode=pr`; §11.4.297), one task id `CON-641`, from a clean branch. New commits only: no commit of this branch is amended (§11.4.113).

1. This document, its evidence directory `docs/qa/hlba2_v2_r3/` and its README row land first, on `task/hlba2-proposal-v2`, in a pull request after review GO. Merge `main` into the branch first so no row another change added to `docs/findings/README.md` is lost (R5-12a). **Trailer route, decided:** `docs/findings/` and `docs/qa/` are outside CON-641's file-scope manifest (tracker copy: "docs/security/SLSA_LEVEL.md; scripts/release/release_all.sh; new hosted pipeline; a provenance gate in scripts/gates/"). The route is to extend that manifest through the engine: a conductor action (owner conductor), done before the pull request is opened, and not performed by this document's author. If the engine change is refused, the pull request description records, for each such path, an `Out-of-scope: <path> — operator-order — <justification>` trailer line with the reason `operator-order` of §11.4.293 (the operator ordered this proposal) as INTERPRETATION, and the operator decides (Q7). The commits `03985c69` and `8a95adf3` have no `Out-of-scope:` trailer and are not amended; no fifth reason is invented. Every commit of this branch carries the trailer block `Roadmap-Item: CON-641` immediately followed by the attribution line, after one blank line.
2. After the operator answers Q1, Q2, Q5 and Q6 and records the decision in a tracked file (§11.4.215), a separate pull request from a fresh branch adds the text between the marker lines to `Constitution.md` as one dated note after §11.4.246, with the Constitution's revision header updated and a `CHANGELOG.md` entry (§11.4.44). The mirror carriers carry a compact §11.4.246; they receive a cross-reference sentence only, not a copy (§11.4.227(B)). Run the propagation and lockstep gates.
3. A third change adds the three `OWED-GATE` rows to `scripts/gates/gate_ledger_deferrals.tsv`; the three gate names are in the canon text (the first paragraph and the table), so the ledger counts them from the corpus. Steps 2 and 3 touch shared single files and land serially (§11.4.297(B)).
4. Before step 1 is merged: run `CM-DOC-REACHABILITY` and the README link gates on the branch AND on `main`, and compare. A FAIL present on both is pre-existing (D-8) and is filed, not judged against this change; a FAIL only on the branch blocks.
5. **Vehicles.** `task/amend-hlba2-and-server-release-gate` (7 commits not on `main`) is superseded by this proposal: keep it under the tracked item of CON-641 until step 1 merges, then preserve it as a verified `git bundle` (sha256 on the item) and retire it (§11.4.288(B)(4), §9.2); never deleted with unique commits unbundled. The backup branches `backup/hlba-r1-pre`, `backup/hlba-r2-pre`, `backup/hlba-r3-pre`, `backup/hlba-r4-pre`, `backup/hlba-v2-r1-pre` and `backup/hlba-v2-r2-pre` are retired with it: the round-2 reviewer measured r1 to r4 as ancestors of that branch, with `hlba-r4-pre` holding 2 commits found only there and in that branch, so they are included in the same bundle (all refs named in one `git bundle create`, then `git bundle verify`, sha256 on the item) before any of them is deleted. `task/server-class-proposal` and `task/scanner-proposals` each land as their own documentation pull request after D-1 to D-3 are carried or filed; until then they stay.

## Open questions for the operator

- **Q1.** Does a consumer that adopts HLBA-2 thereby satisfy §11.4.246's SLSA-L2 requirement for a local build, or only carry extra evidence beside an open gap? v2 decides nothing here. INTERPRETATION: the second.
- **Q2.** Is "provenance signed" in the recorded wording a requirement of the control, or descriptive? v2 treats it as descriptive.
- **Q3.** Is HLBA-2 fleet-wide in intent (a future gate could then refuse non-adopters) or opt-in permanently? v2 states opt-in; withdrawal by deleting the declaration is UNENFORCED.
- **Q4.** Should the third value `not claimed` exist in the rendered line? INTERPRETATION: yes, with a closed reason code.
- **Q5.** The recorded wording says "independently rebuilt" and, as relayed, requires a rootless build on a separate account and an independent second-account rebuild. Nothing can check independence, so the line says `rebuild comparison` and the three requirements are UNENFORCED. Do you accept that, or must the independence stay in the wording and the control? INTERPRETATION: accept.
- **Q6.** Clause 4 keeps a mismatch of a `subject_sha256` blocking every later release that tracks the record, even after a later rebuild of the same bytes matches (a laundering-proof rule; a false refusal for an honestly fixed non-determinism, passed only by a waiver). Accept the strictness, or allow a softer resolution? INTERPRETATION: strict.
- **Q7.** If the engine will not extend CON-641's file-scope manifest, may the `operator-order` reason of §11.4.293 be used for `docs/findings/` and `docs/qa/` changes of this item?
- **Q8.** Until D-7 is closed no waiver is honoured, so HLBA-2 should not be declared by any consumer. Accept that HLBA-2 waits for D-7, or accept waivers on the shipped `cbg` with the blank-producer weakness recorded?

## Disposition of review round 2 of v2 (HR2-01 to HR2-14)

Reviewer: independent subagent, report `hlba_v2_r2` (read-only), at head `8a95adf3`. NO-GO: nine `important`, five minor. Codes: **T** closed by text and covered by the generated model; **R** closed by removal of the construct; **U** UNENFORCED, honest; **O** open or not ours.

| ID | Code | Closure in this revision |
| --- | --- | --- |
| HR2-01 | T | Clause 0: one input, the tracked tree of the release commit, read with `git ls-tree`/`git show`; no host directory, no history. A record names the commit that was BUILT (`source_commit`), not the one that contains it, and earlier records are tracked files carried forward, so there is no self-reference regress. The `records_dir` and `release_note` keys are gone: records are every tracked `*.hlba2.json`; the note and heading are arguments. The waiver register is read through `cbg` with the consumer's binding (the shipped default binding file does not exist in this repository, so no waiver is honoured there). |
| HR2-02 | R | The previous-release-tag window, tag definitions, pre-release tags, first release, merge ancestry, shallow-clone narrowing and the git-history withdrawal test are deleted; nothing reads git history. (g) The note path of an undeclared consumer is the release tooling's argument, the same for every consumer. |
| HR2-03 | U | R1 (amend or rebase), R2 (records location) and R6 (case of `source_commit`): R2 is closed (no `records_dir`; every tracked `*.hlba2.json` is read; reviewer fixture `r2_records_dir_switch`); R6 is closed (lower case only, row R1-06; fixture `r6_uppercase_source_commit`); R1 is closed for a rewrite that keeps the tree and OPEN for a deletion of the record, which is listed first in UNENFORCED with its exact evasion. The element-row claim "a hidden retry is a visible gap" and the V2-01 closure wording are deleted. |
| HR2-04 | T | The note section is read by heading (clause 3, rows P1b and R3-01 to R3-05); the base fixture holds a different line for the same subject in the other release's section, and the near-miss `heading_picks_other_section` selects the older section; reviewer fixture R9 gives the wanted result. |
| HR2-05 | T | One claim rule (normalise, then prefix) serves clause 1 and clause 3; six decorated forgeries (plain, bullet, indented, indented bullet, numbered, quote) all FAIL R3-03, and a decorated line without a declaration FAILs P2 (`undeclared_claim_bullet`); reviewer fixtures R5 and R5b give the wanted result. |
| HR2-06 | T | Clause 5 and the table state the effect: exit 1 or 2 of any gate refuses the release of a declared consumer; the contradiction "not a gate on shipping" is deleted ("HLBA-2 never obliges a comparison"). Every FAIL has a lawful exit: rows of gates 1 to 3 have waiver scopes (`path`, `store`, `sha`, `note`, `name`), so a lost or invalid old record is waived by its path; the attempt-gap rule that made R4 unfixable no longer exists (reviewer fixture R4). P2 is cured by declaring or removing the line; BLIND by fixing the input. The waivers depend on D-7 (HR2-09). |
| HR2-07 | T | The model implements `decision_table.tsv` row by row; fixtures and expected exit triples are generated from the table (124 fixtures); a mechanical mutation set (every row never and always, plus nine construct mutants, 71) is all killed. Lower-case versus case-insensitive hex, the SHA-256 object format and the spelling rule are decided once in the text and by row. The status summary and the proof sentence are reworded: nothing is claimed beyond the mechanical set. 17 reviewer fixtures plus one added (`r10b`) all give the revision-3 result; seven differ from the reviewer's wanted triple for a stated reason ([results](../qa/hlba2_v2_r3/reviewer_results.txt)). The model's JSON-array crash is fixed (row R1-01). |
| HR2-08 | T | Only a line that matches the claim rule counts (clause 1, rows P2, P3); golden-FALSE-with-carrier fixtures `undeclared_negation_carrier` and `undeclared_claim_fenced` give SKIP-class results with P3. Reviewer fixture R8 gives the wanted result. |
| HR2-09 | O | The waiver route has a stated precondition (clause 4): honoured only where `cbg` rejects a blank producer, an authoriser equal to the producer, and an unbound tracked-item store. The shipped `cbg` fails the first and the last: carried as D-7 (unfiled, owner conductor); until D-7 closes no waiver is honoured and HLBA-2 is not declared (Q8). |
| HR2-10 | T | Rows R1-06 to R1-20: digests constrained in every shape, `subject_name` charset and label rule, `(none)` only in shape (d), one name per digest and one digest per name, a no-built-artifact record never shares a `source_commit` with another shape, `source_commit` 40 or 64 lowercase hex. A name with the refused spelling is refused (R1-08) and a different label is lawful (reviewer fixture `r10b`). |
| HR2-11 | T | Decided once: the refused spellings are refused in every use including a negation; the lawful wording is stated in the first paragraph of the note; the near-miss fixtures are a fenced quote and a paraphrase. "SLSA Level 2" is now one of the refused spellings (the reviewer's R11b result changes accordingly). |
| HR2-12 | T | The four rows are corrected in the [round 1 to 5 table](#disposition-of-the-round-1-to-5-findings): R4-12 and R5-09, R1-07, R1-12, R3-17. |
| HR2-13 | O | D-1 to D-6 and P-1 (inside D-3), the cbg blank producer (D-7) and the two pre-existing doc-gate FAILs (D-8) are listed in [Carried duties](#carried-duties-tracked-deferrals), each UNFILED, owner conductor. Filing is not done by this document. |
| HR2-14 | T | Landing step 5 names the six backup branches and bundles them with the vehicle; the fixture file names are lower case (§11.4.29), and the old evidence directory `docs/qa/hlba2_v2_r2/`, which held upper-case names and the superseded model, is removed in this revision. |

## Disposition of review round 1 of v2 (V2-01 to V2-14)

Reviewer: independent subagent, report `hlba_v2_r1` (read-only). NO-GO, nine `important` findings. Codes: **T** closed by text and covered by the generated model; **U** UNENFORCED, honest; **O** open or not ours. Rows are re-coded for revision 3: the `attempt` field and the window are gone.

| ID | Code | Closure in this revision |
| --- | --- | --- |
| V2-01 | T + U | One file per rebuild; outcome over all records of the subject; a `mismatch` of a digest blocks wherever it is tracked (R2-02, `mismatch_then_match`). An unrecorded rebuild, a deleted record and a relocated record are UNENFORCED (listed with their evasions). |
| V2-02 | T | The outcome is defined over all records of the subject name; failed-then-match renders `match yes (records 2)`; mismatch-then-match renders `match no (records 2)` (R3-05 fixtures). |
| V2-03 | T | Shapes (a) to (d) as rows R1-01 to R1-20; types and digests checked by gate 1. |
| V2-04 | T + U | R3-03 refuses a line for a subject with no record in every decoration; completeness of lines UNENFORCED. |
| V2-05 | T | Declaration file `config/hlba2.conf` (tracked), P2 and P3; withdrawal is UNENFORCED (listed). |
| V2-06 | T | "independently" removed; the spelling rule is in row R3-01; Q5. |
| V2-07 | T | Separate fixture tree, same code path; carriers are fixtures. |
| V2-08 | T + O | Scoped waiver join on the `gate` column for all three gates, validity by `cbg_validate_waiver`, with the D-7 precondition. |
| V2-09 | U | Binding to the shipped file is UNENFORCED. |
| V2-10 | T + U | Clause 5 and rows R1-14 to R1-17; a relabel that keeps a rebuild digest FAILs (R1-16); a relabel that drops it is UNENFORCED. |
| V2-11 | T + O | Re-coded below; D-1 to D-8 carried, not closed. |
| V2-12 | T | Landing steps 1 to 5. Q7 open. |
| V2-13 | T | Canon text names the three gates; whether `gate_ledger.sh` counts them was not run. |
| V2-14 | O | Carried as D-8. |

## Disposition of the round 1 to 5 findings

Codes: **R** closed by removal (the element is gone); **T** closed by text (v2 states it); **U** UNENFORCED, honest (listed above, no gate); **O** open or not ours.

| Findings | Code | Reason |
| --- | --- | --- |
| R1-02, R1-20, R2-04, R2-09, R2-10, R2-11, R3-13, R3-12, R4-11, R5-10 | R | Signing, flags, key path and no-network commands left the control. |
| R1-04, R2-06, R2-19, R3-05, R4-05, R5-04, R5-11 | R | Accounts, isolation and run record removed; the one seam rule is listed UNENFORCED. |
| R1-09, R1-10, R2-07, R2-12 | R | Server class and v74-specific text: not this subject, parked on `task/server-class-proposal`, where the round-2 reviewer found the content of each (3, 2, 3 and 2 hits). |
| R1-12 | O | NOT closed: the Trivy / §11.4.184 point is not mentioned by id on either parked branch (0 hits, round-2 review); carried with D-3, where it belongs is UNCONFIRMED. |
| R1-07 | R | The v74-specific text is gone; how a documents-only release is recorded is shape (d) (`no-built-artifact`, name `(none)`). No open part remains. |
| R3-07, R3-08, R3-09, R3-18 | O | NOT closed: carried as D-1 and D-2; the parked document does not reference them. |
| R2-08, R3-10 | O | NOT closed: P-1, carried inside D-3 (still UNFILED). |
| R3-17 | O | NOT closed: a scanner-proposal text point whose id the scanner documents do not carry (0 hits); carried inside D-3, location UNCONFIRMED. |
| R2-21 | T | Landing step 1 decides the route. |
| R1-19, R2-05, R2-17, R3-04 | R | Hosted-claim and `Current assurance` gates removed; the spelling rule is enforced in gate 3. |
| R4-04, R5-03 | O | NOT closed by removal: the hosted value is left to OWED-GATE-050, whose hosting gap is carried as D-4. |
| R1-03 | U | The record has `source_commit`, `build_type` and `external_parameters` but no source URI or invocation field: a smaller record than the SLSA provenance fields; not claimed to carry them. |
| R1-06, R1-13, R1-14, R1-15, R1-16, R1-17, R1-18, R2-13, R2-14, R2-15, R2-16, R2-20, R2-24, R3-19, R3-20, R3-22, R4-07, R4-08, R4-14, R4-15, R4-16, R5-12, R5-13 | T | Header, ToC, links, trailers, delivery and citation hygiene: this document is new and checked by the doc gates. R2-13 and R2-16 are server-class findings, carried with D-1. |
| R1-01, R3-01 | T | The note changes no canon sentence; clause 2 states how a declared non-determinism is treated (pin first, an unpinned difference is a mismatch); the OWED-GATE-008 contract is carried as D-6. |
| R1-05, R4-06, R5-06 | T | One record per rebuild, the outcome over all records, a mismatch that no later record erases (clause 4). |
| R5-07 | T | The effect of `rebuild-failed` and `not-attempted`: the line says `not claimed (code)`; nothing else is claimed. |
| R1-08, R3-11 | T + O | The rebuild is stated to be a verification rebuild outside the promotion pipeline that ships nothing; the OWED-GATE-063 conflict is carried as D-5, not closed. |
| R1-11, R2-22 | T | The Marks section says what is RECORDED and what is not. |
| R1-01 (citation) | T | The first proposal cited §11.4.290(G) for "every release class"; that anchor concerns PROVISIONAL-DONE release duty and says no such thing; the rule is marked a new rule of this note. |
| R2-01, R3-15, R3-16, R4-10 | R | The reading rule, `Current assurance` set and the mismatch-wording clause are gone. |
| R2-02, R3-02, R4-02, R4-01, R5-02 | T | One block; mismatch blocks every class (gate 2, new rule of this note); `result` is computed from the digests by gate 1; every tracked record is read. R4-02 is closed only to the extent records are truthful (UNENFORCED). |
| R2-18, R2-25, R3-14, R4-09, R5-08 | R | One subject, one digest, one line per subject; OCI extras and builder-id equality removed. |
| R2-03 | U | The trivial-subject class is excluded in clause 5; whether a declared subject is one is a review obligation. |
| R3-03, R4-03, R5-01 | R | The manifest and its vacuous aggregate are gone. |
| R5-05 | T | Opt-in with SKIP when not declared and no claim line (clause 1); a note that mentions HLBA-2 without a claim line does not fail (HR2-08). |
| R2-23 | R | No invocation identity field. |
| R4-12, R5-09 | T | The waiver-to-record join is now on the scoped `gate` column value (clause 4), with the D-7 precondition; the "join is UNENFORCED" statement of the earlier revision is withdrawn. |
| R3-06, R4-13 | T | The document is self-contained and every gate row has fixtures and a needle. |
| R3-21 | U | Attendance is UNENFORCED. |

## Not verified

Not run: any build, rebuild, signing or verification; the three gates (they do not exist, only the author's model of them does: 124 generated fixtures, 18 ported reviewer fixtures, 71 mechanical mutants, all in `docs/qa/hlba2_v2_r3/`; the model implements the decision table and shows the rules are decidable and the fixtures discriminate, not that gate code will match it). Whether a gate can read the tracked tree of the release commit (`git ls-tree`, `git show`) in the release environment was not run. The `cbg` blank-producer facts are the round-2 reviewer's sandbox measurement plus the source line, read again here (line 400); no register binding for this repository was created. Canon was checked verbatim by the round-2 reviewer for the quotations in the proposal and the carried rows; nothing new is quoted. Whether the three exit codes match each gate's wrapper convention, and whether `gate_ledger.sh` counts the three names, was not checked. Findings of rounds 1 to 5 are mapped from one-line summaries, so a mapping may be coarser than the finding. Whether the §11.4.293 `operator-order` reason applies is the operator's decision (Q7). The reviewer's mutations R-A1 to R-A12 of the round-2 model were not re-run: that model is replaced.
