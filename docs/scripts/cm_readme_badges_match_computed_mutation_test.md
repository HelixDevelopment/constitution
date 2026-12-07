# cm_readme_badges_match_computed_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T19:30:36Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)

The §1.1 paired mutation test for `cm_readme_badges_match_computed.sh`.

## Overview

A gate whose condition no mutation can destroy is decoration (§1.1). This test
builds one internally consistent fixture tree, produces its badge row **with the
real computer** (never typed by hand), and then applies one mutation per
invariant, asserting that each is detected **for its intended reason**
(§11.4.115(F) — a mutant that breaks for an unrelated cause proves nothing).

| Mutant | Shape | Required outcome |
| --- | --- | --- |
| M7 | unmutated fixture (golden-FALSE) | PASS — a gate that refuses everything is a deadlock, not a fix (§11.4.201(1)) |
| M1 | hand-edited badge **colour** (`green` → `red`) | FAIL on **C2 only** |
| M2 | hand-typed badge **value** (`anchors-1` → `anchors-999`) | FAIL on **C2 only** |
| M3 | stale `progressive/catalog.json` `source_sha256` | FAIL naming **C1 + catalog** |
| M4 | stale `constitution_index.yaml` `source_sha256` | FAIL naming **C1 + index** |
| M5 | badge computer removed | BLIND (`2`), never a pass |
| M6 | `Constitution.md` removed | BLIND (`2`), never a pass |

M1/M2 must **not** trip C1, and M3/M4 must **not** report C2-only — that is the
discrimination assertion (§11.4.201(7)(a)): a gate that emits the same verdict
for every cause names nothing.

## Prerequisites

`bash`, `python3` (used only to edit fixtures precisely), `sha256sum`, `git`.

## Usage

```bash
bash scripts/gates/cm_readme_badges_match_computed_mutation_test.sh
```

Exit `0` = every mutant detected for its intended reason; `1` = a mutant
survived, failed for the wrong reason, or the golden-FALSE fired.

## Edge cases

- The fixture must copy **both** `compute_badges.sh` and
  `formats_export_lib.sh` into `fixture/scripts/badges/` and
  `fixture/scripts/`, because the computer resolves its sibling reader as
  `$HERE/../formats_export_lib.sh`. A fixture that copies only the computer
  goes BLIND for a *path* reason and every mutant "passes" for the wrong cause —
  the exact footgun this test's own first draft hit.
- Fixtures live in a `mktemp -d` tree and are removed by an `EXIT` trap; the real
  tree is never touched.

## Internal behaviour

`make_fixture()` writes the minimal tree the computer accepts (source, changelog,
index, catalog, `.gitmodules`, one paired gate, twins) and then writes
`README.md` from `compute_badges.sh --print`. `run_gate()` captures the gate's
output and exit status; each mutant asserts on both the exit code and the
specific condition named in the output.

## Related

- `scripts/gates/cm_readme_badges_match_computed.sh` — the gate under test
- `scripts/badges/compute_badges.sh` — whose `--selftest` covers the badge
  pairing/digest derivation itself
- `docs/scripts/cm_readme_badges_match_computed.md`

**Last verified:** 2026-12-05, 7/7 mutants detected.
