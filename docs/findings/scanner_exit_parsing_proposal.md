# Proposal — scanner exit status is not a verdict (extension of §11.4.184(I))

**Revision:** 1
**Last modified:** 2026-12-19

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19 |
| Status | draft |
| Status summary | PROPOSAL, not landed: `Constitution.md` is NOT edited by this document. Split out of the HLBA-2 proposal (revision 2) so it can be reviewed and landed on its own. INTERPRETATION (UNCONFIRMED): no operator decision asked for this text. Needs independent review (§11.4.142, §11.4.209) and operator sight. |
| Issues | Roadmap-Item: CON-PENDING-SLSA-HOSTED-GAP (placeholder: no tracker item exists for this text; one is to be filed through §11.4.202 before landing, §11.4.302(B)) |
| Issues summary | No item yet; filing is a landing precondition. |
| Fixed | — |
| Fixed summary | — |
| Continuation | File the item; review; land the text between the marker lines. The defect that motivates clause 1 in this repository is a separate fix brief, `p1_trivy_run_scan_false_pass_fix_brief.md`. |

## Table of contents

- [Why this exists](#why-this-exists)
- [Proposed text: extension of §11.4.184(I)](#proposed-text-extension-of-114184i)
- [Proposed gate row](#proposed-gate-row)
- [Landing steps](#landing-steps)
- [Open questions for the operator](#open-questions-for-the-operator)

## Why this exists

§11.4.184(I) mandates Trivy (and gitleaks, ZAP, HawkScan) as local security tooling. Round 1 of the shared proposal found that the text says nothing about the exit status of a scanner not being its verdict, and asserts, without a source, that Trivy's database is "cacheable, refreshable offline". Only the new content is proposed; the rest of the earlier draft restated §11.4.273 (control needles), §11.4.201(6) (a null is not clean) and §11.4.271 (waivers) and is dropped.

## Proposed text: extension of §11.4.184(I)

BEGIN PROPOSED TEXT

**Extension to §11.4.184(I) — a scanner's exit status is not its verdict (dated 2026-12-19).**

1. **Exit status is not a verdict.** govulncheck with `-format json`, `-format sarif` or `-format openvex` exits 0 whatever it finds (source of `golang.org/x/vuln` v1.10.0, `cmd/govulncheck/doc.go` lines 77-80, read in review round 1: read in source, not a live run). A gate that runs a scanner decides from the PARSED findings, with a control needle proving the parser sees a known finding (§11.4.273), and treats empty or unparsable output as BLIND (§11.4.201(6)), never as clean. Valid output that records zero findings is clean only when the control needle of the same parser has seen a finding.
2. **Offline databases.** A scan in offline mode uses a pre-downloaded database whose download date is recorded and bounded by a declared staleness limit; an older database is BLIND. Source-level confirmed in round 1 (not a live run): govulncheck supports a `file://` database URL (`internal/client/client.go` lines 55-56, `case "file"`); osv-scanner has `--offline` against a previously downloaded database (`--download-offline-databases`, environment variable `OSV_SCANNER_LOCAL_DB_CACHE_DIRECTORY`, google.github.io/osv-scanner/usage/offline-mode). Trivy: the offline procedure is UNCONFIRMED (its air-gap documentation describes `--offline-scan` for Maven lookups and self-hosted database images; no pre-download procedure was read). The parenthetical of §11.4.184(I) item 2, "(cacheable, refreshable offline)", is replaced by "(offline use UNCONFIRMED until one offline run is captured)".
3. **Honest boundary.** Parsing output cannot make a scanner find what its database lacks.

END PROPOSED TEXT

## Proposed gate row

| Gate name | Contract |
| --- | --- |
| `CM-VULN-SCAN-OUTPUT-PARSED-NOT-EXIT-STATUS` | Reads the scanner gate's own record fields (`parsed_findings_count`, `parse_status`, `control_needle_seen`, `db_date`, `db_staleness_limit`). FAIL when `parse_status` is not `parsed` yet the verdict is clean; when the verdict is clean and `control_needle_seen` is false; when the offline database has no `db_date` or is older than `db_staleness_limit`; or when the record shows the verdict was derived from the exit status alone. Golden-FALSE: a scanner gate with a parsed record and a seen needle. Golden-FALSE-with-carrier: a gate whose log text contains the word "exit status" in a comment. |

Paired §1.1 mutation: make the parser return an empty list for a known finding; delete the findings file; drop the database date. Gate code is a separate work item and is not claimed shipped (§11.4.6, §11.4.227). The id is the next free OWED-GATE row at landing.

## Landing steps

1. File an item through §11.4.202; replace the placeholder trailer; publish through `scripts/release/land_vehicle.sh prepare --item-id <new id>`; no history rewrite, no force-push.
2. Edit the §11.4.184(I) block of `Constitution.md` and every mirror carrier in lockstep (§11.4.157, §11.4.227(B)); register the gate row.
3. Run the block-integrity and lockstep gates, `CM-DOC-REACHABILITY` and the README link gates.

## Open questions for the operator

1. Is this an extension of §11.4.184(I), as proposed, or its own anchor? INTERPRETATION.
2. Is the replacement of the Trivy "refreshable offline" claim wanted before a captured offline run exists?

Not verified by this revision: nothing about Trivy offline behaviour; the govulncheck and osv-scanner facts are source or documentation reads from round 1, not runs.
