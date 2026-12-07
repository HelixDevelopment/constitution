# cm_design_doc_provenance_markers — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |
| Anchor | §11.4.223 |
| Script | `scripts/gates/cm_design_doc_provenance_markers` |

## Overview

Asserts §11.4.223 provenance discipline: every design document carries markers from the closed vocabulary, and the area index registry is TREE-VERIFIED in BOTH directions.

## Checks

- **M1** every design document uses at least one marker from the declared vocabulary\n- **M2** the area open-item registry exists\n- **M3** NO GHOSTS: every registry id appears in the design tree\n- **M4** NO ORPHANS: every `[OPEN: id]` in the tree appears in the registry\n- **M5** every registry row names an id, an OWNER and a STATE

## Edge cases

- M1 is a VOCABULARY check: it proves a document DECLARES its provenance, not that a `[VERIFIED]` marker is true.\n- M3/M4 are set equality over an id family; an open decision a document never wrote down at all is invisible to them.\n- A project with no design area SKIPs (exit 3) rather than PASSing: §11.4.223 binds latently (§11.4.96).

## Honest boundary

Proves the markers and the registry agree. It does not prove the registry is COMPLETE against the decisions the project actually faces — that is review work.

## Verdict contract

**0** PASS, **1** FAIL, **2** BLIND (an input the instrument cannot read — never PASS, §11.4.201(4)), **3** SKIP (the subject is genuinely absent — latent binding §11.4.96).

The gate prints a single machine-readable verdict line so a caller parses that rather than an exit code alone.

## Usage

```
bash scripts/gates/cm_design_doc_provenance_markers [--root <dir>] [--help]
```

`--help` prints the in-source header. Every path is consumer DATA (§11.4.35).

## Prerequisites

bash; the files the declaration names. No network, no device, read-only.

## Related

- Paired §1.1 mutation test: `scripts/gates/cm_design_doc_provenance_markers_mutation_test.sh`
- §11.4.223 (the anchor enforced)
- §11.4.201(1)/(4)/(6) (dual guard, conservative default, no FALSE-NULL)

