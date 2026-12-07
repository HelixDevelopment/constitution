# test_mutation_anchor_census.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

Tests of tests: this file exercises `tests/check_mutation_anchors.py` (carry review round 1, finding **F2**),
the census that verifies every mutation's anchor text still applies to the file it mutates.

A mutation is expressed as an `old` → `new` text pair. When the `old` text drifts out of the target file, the
mutation becomes a **silent no-op** — the mutant is never applied, the suite goes green, and the "mutation
killed" claim is decoration. This census is the instrument that makes that visible, so the census itself
needs a tested oracle.

## Prerequisites

- `bash`, `python3`.
- `tests/check_mutation_anchors.py` and `tests/check_mutation_anchors.py`'s inputs (a `MUTS` pair set plus
  the runner).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_mutation_anchor_census.sh
```

## Exit codes

| Code | Emitted by | Meaning |
| --- | --- | --- |
| `0` | suite | Every case held — `[ "$FAIL" = 0 ]`. |
| `1` | suite | Any case failed. |
| `0` | **the census**, asserted | `[AC-real]`: the real tree, every anchor matches exactly once, `drift=0`, `needle=ok`. |
| `1` | **the census**, asserted | `[AC-drift-r6]` → `DRIFT R5-F2c`; `[AC-drift-cl]` → `DRIFT cleanup-B`. |
| `2` | **the census**, asserted | `BLIND` — a missing runner (`[AC-blind]`) or an absent-anchor needle (`[AC-needle]`). |

**Flagged as a cross-tool inconsistency.** `check_mutation_anchors.py` uses **`2` for `BLIND`**, whereas
C-001 (and `fc_common.py`, and `io_trace_build_map.py`) reserve `2` for usage/config error and use **`4`**
for `BLIND`. The tool's own guide documents the `2`, so this is an established house variant rather than an
undocumented slip — but a caller that maps `2` → "bad invocation" will treat an honest blindness as a usage
error. `docs/scripts/check_mutation_anchors.md` records the reasoning for the `2` (a census that cannot find
its own input must never report a clean zero).

## Internal behaviour

- Four declared case classes, each with a golden-bad replica built under `mktemp`:
  - `[AC-real]` — the real tree, read only.
  - `[AC-drift-r6]` — golden-bad replica whose `baseline_replay.sh` no longer carries **R5-F2c**'s anchor →
    `exit 1`, `DRIFT R5-F2c` (the exact drift the round-1 review found).
  - `[AC-drift-cl]` — golden-bad replica whose `fc_supervisor.py` no longer carries the cleanup test's
    **mutation-B** anchor → `exit 1`, `DRIFT cleanup-B`.
  - `[AC-blind]` — a replica with **no runner** → `exit 2` (`BLIND`), never `0` or `1`.
  - `[AC-needle]` — a census whose anchor test **accepts everything** is `BLIND` via the **absent-anchor
    needle**, matching the `^BLIND:` prefix.
- The `[AC-needle]` case is the C-004 self-validation: an instrument that can never report drift must report
  blindness instead of zero.
- **git-env-hermetic preamble.** Before anything else the script unsets 14 `GIT_*` locating variables
  (`GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_PREFIX`, `GIT_COMMON_DIR`,
  `GIT_OBJECT_DIRECTORY`, `GIT_ALTERNATE_OBJECT_DIRECTORIES`, `GIT_NAMESPACE`, `GIT_SHALLOW_FILE`,
  `GIT_GRAFT_FILE`, `GIT_REPLACE_REF_BASE`, `GIT_NO_REPLACE_OBJECTS`, `GIT_QUARANTINE_PATH`,
  `GIT_INTERNAL_SUPER_PREFIX`). The list is `CL_GIT_SCRUB_VARS` from `scripts/lib/constitution_layout.sh`
  and is checked by `scripts/validation/git_env_class_census.py`. This matters because a caller's
  `GIT_DIR` would silently redirect every git read in the replicas.

## Edge cases

- **One mutant recorded as observationally EQUIVALENT, not killed.** `RW5` (the needle SKIPPED while the
  anchor test still works) is declared equivalent on a healthy instrument: the needle only changes the
  outcome when the instrument is already blind, which `[AC-needle]` exercises. It is **recorded, not claimed
  killed** — the honest form, and the reason not to "fix" it into a kill.
- **Replicas only, real tree read-only.** Every drift case is a copy; the real tree is never mutated.
- **`BLIND` is `2` here.** See Exit codes — reading `2` as usage error is the trap.
- **No `4` anywhere.** Unlike C-001-conformant tools, this one never emits `4`.

## Related scripts

- `docs/scripts/check_mutation_anchors.md` — the census under test and its own exit-code reasoning.
- `docs/scripts/mutation_harness.md`, `docs/scripts/prove_mutations.md` — the mutation machinery whose
  anchors this census guards.
- `docs/scripts/test_mutation_harness.md` — the harness's own test.
