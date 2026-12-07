# cm_helix_deps_ref_matches_gitlink_mutation_test.sh — the §1.1 proof that manifest refs and gitlinks agree, including nested entries

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:18:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_helix_deps_ref_matches_gitlink.sh` (`CM-HELIX-DEPS-REF-MATCHES-GITLINK`).
The gate asserts that the `ref:` recorded in a `helix-deps.yaml` (or `helix-deps.yml`) entry agrees
with the gitlink actually recorded in the index — the drift engine the §11.4.31 manifest otherwise
cannot see, because a manifest and a gitlink are two independent records of the same dependency.

The fixture is a disposable repo with two gitlinks recorded via
`git update-index --cacheinfo`, a `.gitmodules`, and a manifest whose refs match. Fresh copies are
then mutated, and each must produce the stated gate code:

| # | Mutation | Gate code |
| --- | --- | --- |
| 1 | a hex ref that disagrees with its gitlink | `1` DRIFT |
| 2 | a dep whose url is in no `.gitmodules` entry | `2` BLIND |
| 3 | a tag ref that cannot be resolved (no checkout) | `2` BLIND |
| 4 | an **empty** deps list — the instrument sees nothing | `2` BLIND |
| 5 | control: a tag ref resolving to the gitlink | `0` |
| 6 | nested `path:` entry (a gitlink inside a root submodule) matching | `0` |
| 7 | nested entry whose ref disagrees with the nested gitlink | `1` DRIFT |
| 8 | nested entry whose parent submodule has no gitlink in the root | `2` BLIND |

Plus order-independence cases (`ordered "$TMP/o2" v9`) proving that a reordered manifest still
BLINDs on an unresolvable tag rather than passing.

Cases 4 and 8 are the false-null half: an empty deps list and a missing parent gitlink both mean the
instrument cannot see, and `2` is the only honest answer.

## Prerequisites

`bash`, `git`, `mktemp -d`. Clears the caller's repository-locating git variables first
(`CL_GIT_SCRUB_VARS`). Fixtures live under `$TMPDIR` and are removed on `EXIT`.

## Usage examples

```bash
bash scripts/gates/cm_helix_deps_ref_matches_gitlink_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every expectation held |
| `1` | an expectation was violated |
| `2` | the gate is missing |

Note the collision that is easy to misread in logs: `2` is **the gate's** BLIND verdict in cases 2,
3, 4 and 8, and **this test's** "gate missing" code. The `expect <name> <want-rc> <got-rc>` lines are
the only unambiguous record.

## What a FAIL means, and the top three causes

1. **Case 4 or 8 passed** — an empty deps list, or a nested entry with no parent gitlink, is reported
   as agreement. The gate is asserting equality between two things one of which it never read.
2. **Case 7 passed** — nested entries are compared against the **root** gitlink rather than the nested
   one, so nested drift is invisible.
3. **Case 5 or 6 failed** — a legitimate tag ref or a correct nested entry is refused. That false
   refusal blocks a compliant manifest.

## Related scripts

- `scripts/gates/cm_helix_deps_ref_matches_gitlink.sh` — the gate.
- `scripts/gates/cm_helix_deps_manifest_present_mutation_test.sh` — the schema/presence sibling.
- `scripts/gates/cm_gitlink_on_remote_mutation_test.sh` — the publishedness half of the same gitlink surface.
- `Constitution.md` §1.1, §11.4.31, §11.4.201.

## Last verified

2026-12-05T04:18:00Z — read directly from
`scripts/gates/cm_helix_deps_ref_matches_gitlink_mutation_test.sh` (lines 1–28 and the tail). Not
executed here.
