# cm_extension_catalog_documented.sh — user guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [What this gate does NOT assert (honest boundary, §11.4.6)](#what-this-gate-does-not-assert-honest-boundary-1146)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Implements the `CM-EXTENSION-CATALOG-DOCUMENTED` gate named by §11.4.228(C).
That clause makes the extensions catalog a documented artifact whose
per-platform compatibility matrix is machine-readable, and names the gate:
*"the extensions catalog exists, carries a per-platform compatibility matrix …;
a stale catalog with extension drift → FAIL"*.

The gate asserts the STRUCTURAL half — the part a machine can decide without
trusting a probe:

* **C1** the catalog exists at the declared path;
* **C2** a `Per-platform compatibility matrix` section exists **and** holds a
  readable header row (one fact, one check);
* **C3** the header declares all four §11.4.228(A)(1) GOVERNED platforms —
  Claude Code, OpenCode, Gemini CLI, Qwen Code. Extra columns are allowed: the
  anchor's list is a MINIMUM;
* **C4** every data row carries exactly one cell per column (a short row
  silently drops a platform);
* **C5** every data cell is in the §11.4.228(A)(1) CLOSED vocabulary
  `{SUPPORTED, UNTESTED, UNSUPPORTED, CONFIG-ONLY}`;
* **C6** a `Liveness evidence` section exists (clause (C)(3)).

Verdicts: `0` PASS · `1` FAIL · `2` BLIND · `64` usage.

## Prerequisites

`bash`, `python3` (the inline matrix parser), `awk`, `mktemp`. Read-only.

## Usage examples

```bash
# audit this repository's catalog
scripts/gates/cm_extension_catalog_documented.sh

# audit another project, or a catalog at another declared path
scripts/gates/cm_extension_catalog_documented.sh --root /path/to/project \
    --catalog docs/extensions/EXTENSIONS_CATALOG.md --quiet
```

Failure output names the cause, never a number alone:

```
❌ FAIL  C4 matrix row(s) do not match the 7 header columns: (row 4 has 6 of 7)
         — a short row silently drops a platform
❌ FAIL  C5 cell(s) outside the closed vocabulary {SUPPORTED UNTESTED UNSUPPORTED CONFIG-ONLY}:
         (row 2: yes) — an invented status is not a §11.4.228(A)(1) classification
```

## Edge cases

* **An invented status is a FAIL.** `yes`, `ok`, `partial` are not §11.4.228(A)(1)
  classifications; the closed set is the anchor's, not the author's.
* **No matrix and an empty matrix are one failure.** A missing section, a section
  with no table, and a table with no data rows all fail — but only ONCE, at C2.
  Checks C4 and C5 report "not judged: no readable matrix (owned by C2)" rather
  than failing again for the same cause, because a second check failing on
  another check's inputs is unreachable on its own and is exactly what the
  paired mutation exposes (measured: the first version of this gate had three
  checks surviving their own mutants for this reason).
* **Extra platform columns are welcome.** The anchor names a MINIMUM; a catalog
  with `Kimi` and `pi` columns passes.
* **An absent catalog is a FAIL, not a SKIP.** §11.4.228(B)(3) makes the catalog
  the single source of truth for "what extensions exist"; its absence is the
  gap the clause closes.
* **`CM_EXTENSION_CATALOG`** (env) or `--catalog` selects the file; both mean the
  same thing and the harness uses the env form so a mutant gate is judged
  against the same real catalog.

## Internal behaviour

1. **Needle first (§11.4.201(6)/(7)(b)).** A synthetic catalog plants two data
   rows, one valid and one carrying an invented status, plus a liveness section.
   The parser must report two rows, exactly one out-of-vocabulary cell and the
   liveness section; any miss → BLIND, exit 2.
2. **Matrix parse.** The first markdown table after a heading containing
   "per-platform compatibility matrix" (case-insensitive): row 0 = header,
   row 1 = the `---` separator, rows 2+ = data. Cells are trimmed.
3. **Checks** run in the order above; the count of columns comes from the header
   row so a widened matrix needs no gate change.

## What this gate does NOT assert (honest boundary, §11.4.6)

It does not prove any cell TRUE. §11.4.228(A)(1) requires a `SUPPORTED` cell to
rest on a recorded per-platform liveness probe, and §11.4.228(C)(2)/(4) require
the four-format export (§11.4.65) and the §11.4.86 fingerprint freshness. Those
are different seams with different evidence classes (§11.4.226): cell truth
belongs to `CM-EXTENSION-PER-PLATFORM-COMPAT`, export/freshness to the
export-freshness family. Claiming them here would be a metadata-only PASS, which
§11.4 forbids.

## Related scripts

* `scripts/gates/cm_extension_catalog_documented_mutation_test.sh` — the paired
  §1.1 mutation test (8 golden cases + identity control + 6 one-place mutants).
* `docs/extensions/EXTENSIONS_CATALOG.md` — the catalog this gate audits.
* `scripts/agent_extensions/` — the wiring seam the catalog documents.

## Last verified

2026-12-06 — real tree: PASS (matrix at line 273 with 7 columns, 25 data rows,
every cell in the closed vocabulary; liveness section at line 407).
Mutation harness: `SUMMARY pass=15 fail=0`, `MUTATION PAIR VALID`
(G1 valid 0 · G2 absent catalog 1 · G3 no matrix section 1 · G4 missing governed
column 1 · G5 short row 1 · G6 invented status 1 · G7 no liveness section 1 ·
G8 section without a table 1).
