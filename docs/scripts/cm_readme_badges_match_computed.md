# cm_readme_badges_match_computed.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T19:30:35Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)

Asserts that the README badge row **is** the row the badge computer derives, and
that no generated artifact records a stale source digest.

## Overview

`README.md` opens with a derived badge row (§11.4.259). One badge in it, the
**Readiness** gauge, is the project's production-release signal (§11.4.260): it
summarises whether the machine's own view of the tree is green.

The row is *derived*, but nothing forced it to stay derived. Measured on
2026-12-05 (CON-707): every derived badge in `README.md` was green — including
`readiness: ready` — while `scripts/badges/compute_badges.sh` computed five of
them otherwise (`anchors` red, `gates` amber, `progressive` red, `twins` red,
`readiness: blocked`). The computer was correct and already exited non-zero from
`--check`; **no seam ran it**. A check reached by no seam is a file, not
enforcement (§11.4.227(A)).

This gate is that seam. It asserts three conditions:

| # | Condition | Why it matters |
| --- | --- | --- |
| C1 | `source_sha256` in `constitution_index.yaml` **and** `progressive/catalog.json` equals `sha256(Constitution.md)` | A stale digest is the *root cause* form of the drift: both artifacts are generated from `Constitution.md`, so once the digest lags, the Anchors/Progressive badges go red and the Readiness gauge cascades to blocked |
| C2 | `README.md`'s badge row equals `compute_badges.sh --print` | The row must be the machine's row, byte for byte |
| C3 | The computer must *answer* | A missing computer or source is `BLIND` (exit 2), never a pass (§11.4.201(6)) |

## Prerequisites

- `scripts/badges/compute_badges.sh` (the one implementation of "what is the
  source digest" and "what is the row" — this gate never re-implements either,
  §11.4.251)
- `scripts/formats_export_lib.sh` beside it (the computer needs it)
- `Constitution.md`, `constitution_index.yaml`, `progressive/catalog.json`,
  `README.md`, `.gitmodules`, `CHANGELOG.md`

## Usage

```bash
bash scripts/gates/cm_readme_badges_match_computed.sh
bash scripts/gates/cm_readme_badges_match_computed.sh --root /path/to/project
bash scripts/gates/cm_readme_badges_match_computed.sh --quiet
```

Exit codes: `0` in agreement · `1` drift (C1 and/or C2, each named with the
resolved digests) · `2` BLIND · `64` usage.

## Edge cases

- **The truth is red.** If `compute_badges.sh` computes `readiness: blocked`,
  this gate demands README say `blocked`. It never repairs a row and never
  relaxes a colour — a gate that auto-fixes its own subject can never fail
  (§11.4.249, the gate==verifier collapse).
- **Twins look stale right after a badge fix.** Twin freshness is compared on
  **git commit times**, not filesystem mtimes. Rewrite `README.md` and its
  `.html`/`.pdf` twins and commit them in the **same commit** so they share a
  commit time; otherwise the Twins badge reads stale.
- **Missing tooling** (a consumer tree without `scripts/badges/`) is BLIND, not
  a pass.

## Internal behaviour

1. Runs `compute_badges.sh --facts`; a non-zero exit is BLIND (`2`).
2. Compares `CANON_SHA` against `INDEX_SHA` and `CATALOG_SHA`, naming the stale
   artifact and printing the exact regeneration command.
3. Delegates row equality to `compute_badges.sh --check`.
4. Prints the resolved digest on PASS so a reviewer can see the value it
   asserted, not just the word "PASS".

## Related

- `scripts/badges/compute_badges.sh` — the computer (source of both the row and
  the digests)
- `scripts/testing/update_readme_badges.sh` — the writer (this gate never writes)
- `scripts/testing/sync_issues_docs.sh` — docs-sync stage 0 refreshes and
  verifies the row
- `config/constitution_rules_sweep.tsv` — the declared check set that runs this
  gate in the §11.4.32 pull sweep
- `scripts/gates/cm_readme_badges_match_computed_mutation_test.sh` — the paired
  §1.1 mutation (7 mutants, each asserted to fail for its intended reason)
- `docs/PRODUCTION_READINESS.md` — the readiness gauge's source of truth

**Last verified:** 2026-12-05, paired mutation 7/7 mutants detected.
