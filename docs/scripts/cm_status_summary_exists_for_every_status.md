# cm_status_summary_exists_for_every_status.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T19:23:12Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)

## Overview
The `CM-STATUS-SUMMARY-EXISTS-FOR-EVERY-STATUS` gate for **§11.4.56**, which gives every integration
`Status.md` a two-audience `Status_Summary.md` companion so the non-developer view can never diverge from
the engineering view. The anchor states the gate verbatim: *"for every `docs/**/Status.md`, the sibling
`Status_Summary.md` MUST exist (+ HTML + PDF) with mtime ≥ Status.md mtime − tolerance"*.

| Id | Class | Asserts |
| --- | --- | --- |
| `C0` | instrument | control needle: a synthetic tree with one complete integration (`alpha`) and one bare one (`beta`) must flag `beta` and only `beta` |
| `C1` | structural | at least one `Status.md` exists under `--scope`; zero is SKIP (exit 3), the §11.4.96 latent binding |
| `C2` | structural | the sibling `Status_Summary.md` exists |
| `C3` | structural | the sibling `Status_Summary.html` exists |
| `C4` | structural | the sibling `Status_Summary.pdf` exists |
| `C5` | freshness | the summary markdown is not older than its `Status.md` beyond `--tolerance` (default 0) |

## Prerequisites
- `bash`, `find`, `stat`, `mktemp`.
- A project that maintains domain-scoped integration docs under `docs/` (or another `--scope`). A project
  with none is honestly SKIPped, never green-washed.

## Usage examples
```bash
# the pre-build check
bash scripts/gates/cm_status_summary_exists_for_every_status.sh

# a different scan root and scope
bash scripts/gates/cm_status_summary_exists_for_every_status.sh --root /path/to/project --scope docs

# allow a generator that writes the summary a minute before the source mtime settles
bash scripts/gates/cm_status_summary_exists_for_every_status.sh --tolerance 60

# quiet
bash scripts/gates/cm_status_summary_exists_for_every_status.sh --quiet
```

## Edge cases
- **Deleted `Status_Summary.md`** → `C2` FAILs. This is §11.4.56's own stated mutation.
- **Markdown present, `.html` or `.pdf` missing** → `C3`/`C4` FAIL. The anchor requires the exports to
  "travel with the markdown"; a markdown-only summary is the parity drift §11.4.12/§11.4.53 forbid.
- **Summary older than its source** → `C5` FAILs, naming both epoch values. The comparison is
  `mtime_summary + tolerance >= mtime_status`.
- **A summary that is older but within `--tolerance`** → PASSes. Tolerance is consumer DATA (§11.4.35):
  the anchor itself says "− tolerance" without fixing a number.
- **No `Status.md` anywhere in scope** → SKIP (exit 3) with a reason; a project that has not adopted
  §11.4.45 has nothing owed here.
- **An unreadable mtime** → reported as "summary freshness unproven" and FAILable, never silently skipped.
- **Hand-touched mtimes** → this gate cannot detect them. mtime ordering is the anchor's own stated proof;
  content freshness stays with the sync wrapper (§11.4.45 `sync_integration_status.sh`).

## Internal behaviour
1. Builds the needle tree and audits it with the SAME `audit_one` used on the project; a complaint about the
   complete integration, or a silent bare one, makes the gate BLIND.
2. `find <root>/<scope> -type f -name 'Status.md' | sort` — sorted so the report is deterministic.
3. Each hit is audited for the three sibling files, then the two mtimes are compared with the tolerance.
4. All complaints accumulate into one FAIL line listing every offending integration.

**Regression this gate caught in itself:** the control needle exists because the first revision tested the
`.html`/`.pdf` siblings with a `$dir`-relative `-f` (resolving against `$PWD`, not the root) and therefore
reported the COMPLETE `alpha` integration as bare — a §11.4.201(1) false refusal that a tree-only run would
have produced against this corpus. The fix prefixes `$base/`, and mutant `GM6` drops the prefix again to
prove the regression stays caught.

## Related scripts
- `scripts/gates/cm_status_summary_exists_for_every_status_mutation_test.sh` — the paired §1.1 meta-test
  (8 golden cases including a tolerance golden-FALSE, 6 mutants, all caught; `SUMMARY pass=15 fail=0`).
- `scripts/testing/generate_status_summary.sh` — the §11.4.56 generator that produces both pages.
- `scripts/testing/sync_integration_status.sh` — the §11.4.45 wrapper that regenerates and exports.
- `scripts/gates/cm_status_summary_two_audience.sh` / `..._revision_header.sh` — the sibling content gates.
- `scripts/verify-all-constitution-rules.sh` + `config/constitution_rules_sweep.tsv` — the §11.4.32 sweep.

**Last verified:** 2026-12-06 — gate exit 0 on this repository (1 `Status.md` under `docs/`, companion trio
current); mutation test `SUMMARY pass=15 fail=0`, `MUTATION PAIR VALID`.
