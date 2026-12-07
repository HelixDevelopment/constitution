# cm_production_readiness_tracker_present.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T19:21:10Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Honest boundary](#honest-boundary)

## Overview
The `CM-PRODUCTION-READINESS-TRACKER-PRESENT` gate for **§11.4.260**. The anchor makes
`docs/PRODUCTION_READINESS.md` the source of truth for the §11.4.259 production-readiness
badge: a per-component × invariant × evidence table over a **closed** invariant set (the
anchor's ten clauses: functional completeness, observability, resilience, security,
performance, maintainability, deployability, documentability, testability, operational
runbook). The gate is registered because the tracker existed with **no gate over it**
(`CON-647`): a document nothing checks silently rots, and a rotted tracker is worse than
none because the badge reads from it.

| Id | Class | Asserts |
| --- | --- | --- |
| `C1` | structural | the tracker exists at its declared path (default `docs/PRODUCTION_READINESS.md`) |
| `C2` | structural | it is tracked in the git index (§11.4.215) |
| `C3` | structural | it carries the §11.4.44 revision header — `**Revision:** N` **or** `| Revision | N |`, plus a last-modified field |
| `C4` | structural | it declares the **closed** invariant set — all ten legend markers `**F** … **U**` |
| `C5` | structural | it carries at least one **multi-column** matrix data row after a `|---|` separator |
| `C0` | instrument | invariant-token, revision-header and matrix-row instruments are certified, including a false-positive carrier |

Both §11.4.44 header spellings are read because the canonical engine
`scripts/testing/doc_header_scaffold.py` accepts both (`REV_BOLD`/`REV_TABLE`,
`LM_BOLD`/`LM_TABLE`); reading only one would be a §11.4.201(1) false refusal on a
document that engine accepts.

## Prerequisites
- `git` (for the tracked-ness check); the caller's repository-locating `GIT_*` variables
  are scrubbed first.
- `grep`, `awk`, `mktemp`.

## Usage examples
```bash
# this repository
scripts/gates/cm_production_readiness_tracker_present.sh

# a consumer that declares the tracker elsewhere (consumer DATA, §11.4.35)
scripts/gates/cm_production_readiness_tracker_present.sh --root ../myproject \
    --path docs/quality/PRODUCTION_READINESS.md --quiet
```
Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `64` usage.

## Edge cases
- **A tracker reduced to its `| Field | Value |` metadata pair** is caught: the matrix
  check requires a row of **three or more columns**, and the control needle proves the
  instrument rejects a two-column table (this was a real false PASS during development —
  the gate's first version accepted any table at all).
- **One invariant token missing** ⇒ `C4` FAIL naming the letter. The set is closed: an
  undeclared invariant is invisible in the matrix and absent from the badge.
- **A `**Revision:** N` header in one document and a `| Revision | N |` row in another**
  are both accepted; the gate prints which form it found.
- **A tracker present but untracked** ⇒ `C2` FAIL: no diff, no history, no authorship.
- **A non-git root** ⇒ `BLIND`, exit 2, never a PASS.

## Internal behaviour
1. Three instruments are certified on a synthetic sample: every invariant token of the
   closed set must be found, a fabricated token must not, a planted revision header must
   be seen, and a planted multi-column data row must be seen.
2. A **false-positive carrier** is also planted: a document consisting only of a
   `| Field | Value |` table must NOT satisfy the matrix check. An instrument that
   accepted it would fire on metadata alone.
3. `C4` then walks the closed invariant set against the real document; `C5` runs the
   certified multi-column matrix predicate.

**Measured on this tree (2026-12-06):** PASS — the tracker declares all ten invariants and
carries its per-component matrix.

## Related scripts
- `scripts/badges/compute_badges.sh` — computes the §11.4.259 badge row from the tracker.
- `scripts/gates/cm_readme_badges_match_computed.sh` — the README badge row must equal the
  computed row (CON-707).
- `scripts/testing/doc_header_scaffold.py` — the canonical §11.4.44 header engine whose two
  accepted spellings this gate mirrors.
- `scripts/gates/cm_production_readiness_tracker_present_mutation_test.sh` — the paired
  §1.1 mutation test (6 cases + 5 mutants).

## Honest boundary
This proves the tracker **exists, is tracked, is header-ed, declares the closed set and
carries a matrix**. It does NOT prove any cell's claim is TRUE: a green cell citing
evidence that does not exist, or a stale cell, is a §11.4.262 / §11.4.226 matter and is
explicitly **not** caught here (this gate's declared NOT-CHECKED gap). It also does not
read the §11.4.259 badge — the badge computer and
`CM-README-BADGE-ROW-AT-TOP` own that.

**Last verified:** 2026-12-06 (gate exit 0; mutation pair `pass=11 fail=0`).
