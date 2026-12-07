# cm_no_narrative_only_pass.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:18:50Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts **§11.4.262(C)**: a claimed PASS/success must cite a **machine-created** evidence artefact. A free-text
report claiming `PASS` with no nearby `evidence:` citation is the narrative-only-PASS bluff the anchor forbids —
and §11.4.262 strengthens the covenant preamble from *captured* to *captured-and-machine-verifiable* evidence.

The gate audits a declared manifest of report/verdict files:
1. A report whose extension is `.json` or `.jsonl` is **auto-OK** — already machine-structured; this gate does not
   re-parse its schema.
2. A declared path that does not exist is a **FAIL** — the manifest names a report that was never produced.
3. Every other (free-text `.md`/`.txt`/`.log`/…) report is scanned line-by-line for a **standalone word-boundary**
   `PASS` token (never a substring match — `PASSWORD` must not false-match), and each such claim needs a nearby
   (same line, or within the following proximity window) case-insensitive `evidence:` citation.

## Prerequisites
- `bash`, `grep`, `sed`, `awk`.
- `--root` — project root (default `$CONSUMER_ROOT`, else `.`).
- `--manifest` — TSV of `<report_id>\t<report_path>`, `#` comments and blank lines tolerated, relative to `--root`
  unless absolute. Default `docs/evidence/narrative_reports_manifest.tsv`.
- Read-only; nothing is written.

## Usage examples
```bash
# the release-gating check
bash scripts/gates/cm_no_narrative_only_pass.sh

# a different project root
bash scripts/gates/cm_no_narrative_only_pass.sh --root /path/to/project

# an explicit manifest
bash scripts/gates/cm_no_narrative_only_pass.sh --root /path/to/project \
  --manifest docs/evidence/narrative_reports_manifest.tsv
```
Flags are `--root` and `--manifest`. No `--quiet`, no `--selftest`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every declared report is JSON/JSONL (auto-OK), or every narrative PASS claim cites a nearby `evidence:` reference. |
| `1` | A declared report is missing, **or** contains a narrative PASS claim with no nearby `evidence:` citation. |
| `2` | Environment error — root not found. |

## Edge cases
- **No manifest at all** → vacuous PASS with an explicit `OK ... absent — no declared reports (vacuous PASS)` line,
  measured 2026-12-04 on this checkout. The gate targets narrative bluffing, not the mere absence of the word PASS:
  a manifest with zero entries, or a report with zero standalone PASS claims, is a legitimate vacuous pass.
- **A report with zero PASS claims** → vacuous PASS. Absence of the token is not the defect.
- **`PASSWORD`, `BYPASS`, `PASSING`** do not match: the token test is a standalone word-boundary match.
- **A `PASS` in a JSON report is not scanned** — the extension check short-circuits before the word scan, so a
  machine-structured report is trusted structurally rather than textually.
- **Honest boundary (§11.4.6):** this proves **presence** of an `evidence:` citation near a narrative PASS claim via
  static text scan. It does **not** verify the cited path is real, non-empty, or genuinely supports the claim —
  that is `cm_evidence_analyzer_self_validated.sh`'s and `cm_machine_evidence_at_every_gate.sh`'s deeper job. A proxy
  word-scan is not truth verification.

## Internal behaviour
1. Resolves `--root` and `--manifest`; a missing root is exit `2`.
2. Reads the manifest rows (`#`/blank tolerated). Absent manifest ⇒ vacuous PASS.
3. Per report: `.json`/`.jsonl` ⇒ auto-OK; a missing declared path ⇒ FAIL.
4. For free-text reports: line-by-line standalone-word `PASS` detection, then a nearby case-insensitive `evidence:`
   lookup within the proximity window.
5. Prints one `OK`/`FAIL` line per report (naming file + line for a FAIL), then the banner.

## Paired mutation
`scripts/gates/cm_no_narrative_only_pass_mutation_test.sh` is the §1.1 paired mutation and the file the release suite
invokes. It plants a report containing `PASS` with no evidence citation (must FAIL) and a clean report plus a JSON
report (must both PASS) — proving the gate neither misses the bluff nor refuses the legitimate cases.

## Related scripts
- `scripts/gates/cm_machine_evidence_at_every_gate.sh` — the content-addressed evidence-chain gate this complements.
- `scripts/gates/cm_evidence_analyzer_self_validated.sh` — whether the *analyzer* behind an evidence file can bluff.
- `scripts/gates/cm_control_needle_required.sh` — the absence discipline underneath the word scan.
- `Constitution.md` §11.4.262, §11.4, §11.4.6 — the anchors.

## Last verified
2026-12-04T19:18:50Z — `bash scripts/gates/cm_no_narrative_only_pass.sh` → exit `0` on this checkout (no manifest
declared):

```text
CM-NO-NARRATIVE-ONLY-PASS: OK manifest='.../docs/evidence/narrative_reports_manifest.tsv' absent — no declared reports (vacuous PASS)
CM-NO-NARRATIVE-ONLY-PASS: PASS — no reports declared (§11.4.262)
```
