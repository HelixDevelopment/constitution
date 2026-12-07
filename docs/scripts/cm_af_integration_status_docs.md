# cm_af_integration_status_docs.sh

| Field | Value |
| --- | --- |
| Gate | `CM-AF-INTEGRATION-STATUS-DOCS` |
| Anchor | §11.4.45 |
| Script | `scripts/gates/cm_af_integration_status_docs.sh` |
| Paired mutation test | `scripts/gates/cm_af_integration_status_docs_mutation_test.sh` |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:43:39Z |
| Status | implemented |
| Last verified | 2026-12-07 |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)


## Overview

§11.4.45 requires every non-trivial domain integration to carry a
`docs/<domain>/<integration>/Status.md` with the §11.4.44 revision header, the
closed status vocabulary (PASS / FAIL / SKIP / PENDING_FORENSICS /
OPERATOR-BLOCKED), a captured-evidence table (every claim cites its artefact) and
— through §11.4.56 — its `Status_Summary.md` pair, both reachable from the README
(§11.4.212). This gate asserts those four obligations for every `Status.md` it
discovers under the declared docs tree.

## Prerequisites

- `bash` 4+, `git`, `find`, `grep`.
- A `docs/` tree; `README.md` when status documents exist.

## Usage examples

```bash
# default: <work-tree>/docs
scripts/gates/cm_af_integration_status_docs.sh

# an explicit consumer root or docs directory
scripts/gates/cm_af_integration_status_docs.sh --root /path/to/project
scripts/gates/cm_af_integration_status_docs.sh --root /path/to/project --docs docs
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `3` SKIP (no `docs/` directory, or
no `Status.md` under it).

## Edge cases

- **No `docs/` directory, or no `Status.md` under it** → SKIP, never a vacuous
  PASS: a project with no integration status documents is distinguishable from one
  whose documents are healthy.
- **The vocabulary leg requires at least one member of the closed set**, not
  three: a real status document may legitimately report only `FAIL` entries during
  an incident, and demanding three distinct members was measured to be stricter
  than the anchor (it refused `docs/codegraph/Status.md`, a correct document) —
  the §11.4.201(1) false refusal the anchor's own wording does not license.
- **The evidence leg accepts a file reference or a digest** (`*.log`, `*.tsv`,
  `*.json`, a 40–64 hex sha256, …), matching the anchor's "every claim cites the
  test log / recording / sink-probe path".
- **Reachability is satisfied by either document of the pair** appearing in
  `README.md`: the anchor forbids an orphan, and a pair linked through either
  member is reachable.
- **A pair summary with no §11.4.44 header** is a FAIL
  (`reason=NO_REVISION_HEADER`) — §11.4.56's header discipline applies to the
  summary, not only to the status document.

## Internal behaviour

1. Control needles before any verdict (§11.4.201(6), §11.4.273): the header
   reader must separate headed from header-less fixtures, the vocabulary reader
   must separate a three-member fixture from a zero-member one, the
   captured-evidence reader must separate an evidence-citing fixture from an
   unbacked one, and the discoverer must see a `Status.md` it is known to contain.
   Any blind instrument exits 2 rather than reporting "no integrations".
2. Discovers `docs/**/Status.md`, then for each: header → vocabulary → evidence →
   summary pair presence and header → README reachability.
3. Emits `OK`/`FAIL` lines with a machine-readable `reason=`, a `SUMMARY` line and
   a `VERDICT:` line; the exit code mirrors the verdict.

## Related scripts

- `scripts/gates/cm_readme_doc_link_freshness.sh` — the README rows that must point
  at these documents.
- `scripts/gates/cm_readme_export_sync.sh` — the §11.4.59 export-parity sibling.
- `scripts/gates/cm_doc_revision_header_present.sh` — the corpus-wide §11.4.44 sweep.
