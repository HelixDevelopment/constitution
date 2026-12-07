# gates / cm_docs_composite_sync.sh

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:40Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/gates/cm_docs_composite_sync.sh` is the §11.4.60 composite-sync gate.
It asserts that every §11.4.60 documentation class instance carries `.html` and
`.pdf` siblings no OLDER than its `.md`.

§11.4.60 exists so the failure mode "one per-class gate is silently bypassed
while the operator reads a divergent HTML/PDF" cannot happen. The per-class gates
(`CM-ISSUES-SUMMARY-SYNC`, `CM-DOCS-EXPORT-SYNC`, `CM-FIXED-SUMMARY-SYNC`,
`CM-CONTINUATION-DOC-INSYNC`, `CM-README-EXPORT-SYNC`) each cover one class; this
gate is the belt-and-suspenders layer over all eight.

## Prerequisites

* `bash`, `find`, `git` (optional, to locate the superproject).
* The class enumeration (`scripts/lib/doc_class_set.sh`) and the formats switch
  reader (`scripts/formats_export_lib.sh`) — both sourced from this constitution.
  Either missing is exit 2, never a silent PASS.

## Usage examples

```bash
# check this repository
bash scripts/gates/cm_docs_composite_sync.sh --root .

# check a fixture tree (what the paired mutation test does)
bash scripts/gates/cm_docs_composite_sync.sh --root /tmp/fixture

# the paired §1.1 mutation test
bash scripts/gates/cm_docs_composite_sync_mutation_test.sh
```

Exit codes: `0` PASS · `1` FAIL (a sibling is missing, or older than its `.md`) ·
`2` **SKIPPED / UNVERIFIED** (the formats switch is OFF, or there are no class
instances at all — deliberately NOT 0) · `64` usage error.

## Edge cases

* **The switch is OFF** (the constitution-wide default, operator order
  2026-10-26). The gate prints an announced skip and exits **2**. This is the
  defect it was written to close: the old `sync_issues_docs.sh --check` exited 0
  while the whole format stage was skipped, so a green run meant "nothing was
  checked". A disabled switch is not compliance (§11.4.201(1)).
* **Zero class instances.** Also exit 2: an empty fleet and a clean fleet must
  not be reported identically (§11.4.201(6)).
* **SAME mtime is compliant.** The invariant is "not older", not "strictly
  newer" — a golden-FALSE case in the mutation test stops the gate demanding
  spurious regenerations.
* **A stale `Status_Summary.md` is a FAIL (since 2026-12-05).** §11.4.56 requires
  the summary to be no older than its `Status.md`. Until 2026-12-05 this leg was a
  WARN, honestly labelled: this repository had NO in-tree summary generator, so a
  FAIL would have refused a defect whose remedy did not exist (the §11.4.201(1)
  false-positive refusal a gate must never be).
  `scripts/testing/generate_status_summary.sh` now exists (it closes the F1 row of
  `docs/qa/mandated_artefact_audit_2026-12-05/AUDIT.md`), so a stale summary is a
  `SUMMARY-STALE` FAIL and the message names the command that fixes it.
* **Read-only.** The gate never exports, never touches an mtime; it only
  compares. Regeneration is `scripts/testing/export_docs_formats.sh`.

## Internal behaviour

1. Resolve the root; source the class-set library and the switch library.
2. If the switch is not ON → announced skip, exit 2.
3. For each class instance: report MISSING (no `.html` / no `.pdf`) and STALE
   (`[ sibling -ot md ]`).
4. Walk `docs/**/Status.md` and compare each existing `Status_Summary.md` —
   `SUMMARY-STALE` FAIL when it is older than its `Status.md`, naming
   `scripts/testing/generate_status_summary.sh` as the remedy.
5. Print the fleet summary, then `✅ PASS` (exit 0) or `❌ FAIL` (exit 1) naming
   the violation count.

## Related scripts

* `scripts/gates/cm_docs_composite_sync_mutation_test.sh` — §1.1 paired
  mutation: 6 mutations (backdated HTML, backdated PDF, missing HTML, missing
  PDF, backdated nested `Status.html`, and a backdated `Status_Summary.md` whose
  message must name its remedy) MUST FAIL, and 3 golden-FALSE/unverified
  cases (same-mtime, switch OFF, empty tree) MUST NOT report PASS.
* `scripts/testing/export_docs_formats.sh` — produces what this gate checks.
* `scripts/lib/doc_class_set.sh`, `scripts/formats_export_lib.sh` — the shared
  owners of the class list and the switch.
* `docs/scripts/export_docs_formats.md`, `docs/notes/export-toolchain.md`.

## Last verified

2026-12-05 — PASS on this repository (9 checks, 0 violations) after
`scripts/testing/generate_status_summary.sh docs/codegraph/Status.md` regenerated the
previously un-regenerable `docs/codegraph/Status_Summary.md`; paired mutation test
10/10 PASS, including the new `SUMMARY-STALE` case and its remedy-naming assertion.
