# tests/test_type_coverage.sh — user guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-04 |
| Last modified | 2026-12-06T19:31:58Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
  - [The `PROOF` column and `UNPROVEN` (added 2026-12-06)](#the-proof-column-and-unproven-added-2026-12-06)
  - [Known false-positive guard (§11.4.201(7)(a))](#known-false-positive-guard-1142017a)
- [Internal behaviour](#internal-behaviour)
- [Related documents and scripts](#related-documents-and-scripts)
- [Last verified date](#last-verified-date)

**Script:** `tests/test_type_coverage.sh`
**Companion record:** [`docs/notes/test-type-coverage.md`](../notes/test-type-coverage.md)

## Overview

This gate makes the §11.4.27 test-type breadth requirement *checkable*. §11.4.27 requires the
codebase to be covered by every supported test type (unit, integration, e2e, full-automation,
security, ddos, scaling, chaos, stress, performance, benchmarking, ui, ux, Challenges, HelixQA).
Before this gate, a type with **zero** declared rows looked identical to a type with coverage: the
only artefact was a 1133-row manifest nobody cross-referenced against the type list, so the honest
gap was invisible.

The script recomputes, from `config/full_suite_manifest.tsv` alone, how many rows exist per type, and
compares that against the disposition table recorded in `docs/notes/test-type-coverage.md`. It FAILs
when the two disagree in either direction — a type that lost its rows, a type that gained rows while
documented SKIPPED, or a recorded row count that no longer matches.

It is a **measurement gate**, not a test runner: it never executes the tests it counts (§11.4.289 —
it makes no claim that any counted test passes).

## Prerequisites

- `bash` ≥ 4.0 (associative arrays), `awk`, `grep`, `sed`, `sort`, `mktemp`.
- `git` is **optional**; the dependency-submodule probe falls back to a `.gitmodules` text scan.
- `scripts/lib/safe_rm.sh` is used for scratch removal when present, otherwise a plain `rm -rf` of the
  validated scratch path.

## Usage examples

```bash
# Verify (exit 0 when the recorded matrix matches the measured reality)
tests/test_type_coverage.sh

# Print the measured matrix without asserting (useful when re-measuring after a manifest change)
tests/test_type_coverage.sh --matrix

# Verify an out-of-tree copy (used by the paired mutation tests)
TEST_TYPE_COVERAGE_ROOT=/tmp/scratch-root tests/test_type_coverage.sh

# Show the in-source documentation block
tests/test_type_coverage.sh --help
```

Representative output — the real shape, measured 2026-12-06 (the live matrix and its per-type proofs
are recorded in [`docs/notes/test-type-coverage.md`](../notes/test-type-coverage.md); the `PROOF`
column and the `(unproven=N)` count on the TOTALS line landed the same day, so any example without
them predates the contract):

```text
TYPE             MEASURED RECORDED  VERDICT        PROOF
unit                    7  COVERED  ok             mutation:tests/toon/test_mutation.py
...
ddos                    2  COVERED  ok             mutation:tests/security/test_ddos_resilience_mutations.sh
...
full-automation        14  PARTIAL  ok             -
...
  submodule             -  present  NOTE
TOTALS: rows=1287 runall=14  COVERED=13 (unproven=0) PARTIAL=2 SKIPPED=0 types=15
OK: measured reality matches the recorded §11.4.27 test-type matrix (every manifest path exists; every COVERED type is proven by a mutation test or an observed-RED record)
```

## Edge cases

| Situation | Behaviour | Exit |
| --- | --- | --- |
| Manifest or doc missing/unreadable | `CONFIG ERROR:` on stderr, no partial verdict | 2 |
| **A manifest row names a path that does not exist** | `CONFIG ERROR:` naming **every** offending path — a row count never proves an entry point exists (2026-12-06: a manifest of ghost paths used to read as full coverage) | 2 |
| A manifest row has fewer than 7 TAB fields | `CONFIG ERROR:` naming the offending rows | 2 |
| Manifest has no data rows | `CONFIG ERROR:` | 2 |
| **Recorded COVERED but no proving mutation test and no observed-RED record** | `UNPROVEN` for that type plus `DRIFT` — a row count proves rows exist, never that the test can FAIL. The reader is offered three honest exits: register a `<type>_mutations` test, name an observed-RED record, or record the type PARTIAL | 1 |
| A type is missing from the doc table | `DOC-MISSING` for that type, listed under `DRIFT:` | 1 |
| Recorded disposition is not COVERED/PARTIAL/SKIPPED | `BAD-DISPOSITION` + drift entry | 1 |
| Recorded row count ≠ measured row count | `DRIFT` naming both numbers | 1 |
| Documented COVERED but 0 measured rows | `DRIFT` (coverage was lost or never existed) | 1 |
| Documented SKIPPED but rows now exist | `DRIFT` (re-measure and update the matrix) | 1 |
| `challenges`/`helixqa` submodule appears under `submodules/` or `.gitmodules` **while the matrix still records that type SKIPPED** | drift note: the type can and must move off SKIPPED | 1 |
| `challenges`/`helixqa` submodule appears while the type is already recorded off SKIPPED (rows registered) | `NOTE` beside the probe line, **no drift** — the incorporation the probe asks for has happened (§11.4.201(1): a present submodule is the expected state, not a defect) | 0 |
| Unknown argument | `unknown argument:` on stderr | 2 |

A **PARTIAL** disposition asserts nothing beyond being recorded; it is the honest middle for a type
with real but non-hermetic or unregistered coverage, and the document itself carries the reason.

### The `PROOF` column and `UNPROVEN` (added 2026-12-06)

The table carries a `PROOF` column reading `mutation:<path>`, `red-record:<path>` or `-`, and the
`TOTALS` line appends `(unproven=N)`. A type may read **COVERED** only when that proof is found **and
opened** — a registered type-attributed `<type>_mutations` test, or a matrix-named observed-RED
record. Otherwise the verdict is **UNPROVEN** and the type contributes to the drift count.

This closed the gate's own bluff: before it, the assertions were `doc_count == manifest_count` and
`COVERED ⇒ count > 0`, so a manifest naming `tests/ddos/test_ghost.sh` (a file that has never
existed) printed `ddos 1 COVERED ok`. A path substring is a carrier, not a test (§11.4.201(7)(a)).

One control case worth keeping when you edit the existence guard: it is `[ -e ] || [ -L ]`, not
`[ -e ]` alone. `scripts/fastcycle/tests/fixtures/resume_revalidate/rr_r6_dangling_symlink_dep/tree_current/dep_a/broken_link`
is a deliberate dangling symlink **and a real manifest row** — `[ -e ]` alone refuses a healthy row.

### Known false-positive guard (§11.4.201(7)(a))

The `challeng` token matches the substring in `cm_unchallenged_capability_blocks_release_mutation_test.sh`
("un**challeng**ed"). The gate therefore counts Challenges rows with a path-segment/stem pattern
(`(^|/)(challenges?)(/|$)|test_challenge|challenges_`) rather than a bare substring, so the carrier
word can never manufacture coverage. Likewise `full-automation` is measured as `kind=runall` rows
plus the runner, not by a path token, because the aggregating runner *is* the full-automation layer.

## Internal behaviour

1. Validates `TEST_TYPE_COVERAGE_ROOT` (default: the repo above this script); dies with exit 2 on a
   missing root, manifest, or doc.
2. Creates a `mktemp -d` scratch, asserts it is non-empty and under the temp root before any removal,
   and removes it via an `EXIT` trap (§11.4.287).
3. Strips `#` comment lines; refuses (exit 2) any data row with fewer than 7 TAB fields.
4. Counts rows per type by lowercased **path-column** token match; `full-automation` and `Challenges`
   use their own corrected rules (above).
5. Parses the doc's matrix table (`-F'|'`: `$3` type, `$4` rows, `$5` disposition) and asserts both the
   recorded row count and the disposition/measurement consistency.
6. Probes `submodules/<name>` and `.gitmodules` for the two dependency types so their SKIP reasons stay
   truthful. The drift fires **only while the matrix still records that type SKIPPED** — once the type has
   rows and a recorded disposition off SKIPPED, a present submodule is the expected state and the probe
   reports it as `NOTE` without a drift (added 2026-12-06; before that the drift was unconditional and
   failed the gate on a healthy tree the moment `submodules/helixqa` was really incorporated — measured
   `HelixQA 1 SKIPPED DRIFT` + `submodule - present NOTE`, exit 1. Paired mutation:
   `tests/gates/test_type_coverage_probe_mutation_test.sh`, 3/3 cases, which also removes the conditional
   from a copy of this gate and proves the guard case then fails).
   The `.gitmodules` fallback is a text scan; `git` is not needed.
7. Prints the matrix, a `TOTALS:` line, and — on any disagreement — a `DRIFT:` block, then exits
   1. On full agreement prints `OK:` and exits 0.

Determinism (§11.4.50): the census is pure text over two tracked files with `LC_ALL=C` and explicit
ordering; two consecutive runs produce byte-identical stdout (verified).

## Related documents and scripts

- [`docs/notes/test-type-coverage.md`](../notes/test-type-coverage.md) — the recorded matrix this gate binds (the authoritative disposition record)
- `config/full_suite_manifest.tsv` — the census of test entry points (read only; owned by the manifest owner)
- `scripts/run_full_suite.sh` — the runner the manifest feeds (§11.4.40)
- [`tests/jev_live/MATRIX.md`](../../tests/jev_live/MATRIX.md) — the existing per-type LIVE evidence matrix with its own honest limits
- §11.4.27, §11.4.289, §11.4.201, §11.4.287, §11.4.18, §11.4.50

## Last verified date

2026-12-06 (PROOF column + UNPROVEN + exit-2-on-absent-path documented after the gate gained its existence and proof guards)
PARTIAL ok`, `submodule - present NOTE`); paired mutations live in
`tests/gates/test_type_coverage_probe_mutation_test.sh` (present submodule + still-SKIPPED matrix exit 1;
present submodule + registered PARTIAL exit 0; the same fixture against a copy of the gate with the
conditional removed exit 1 — 3/3). Two consecutive runs byte-identical (verified 2026-12-06); no scratch
residue left under the temp root. The 2026-12-04 records below are lineage:

2026-12-04 — golden-good run exit 0; paired mutations (doc claims `ddos` COVERED, doc records 7
`unit` rows vs 6 measured, a `ddos` row appended to the manifest, manifest removed) exit 1, 1, 1, 2
respectively; two consecutive runs byte-identical; no scratch residue left under the temp root.
