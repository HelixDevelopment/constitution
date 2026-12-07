# cm_owned_submodule_layout.sh — user guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What it does NOT check](#what-it-does-not-check)
- [Edge cases](#edge-cases)
- [Related](#related)
- [Last verified](#last-verified)

## Overview
`CM-OWNED-SUBMODULE-LAYOUT` enforces §11.4.28(C): every dependency consumed lives at
`<root>/<name>/` or `<root>/submodules/<name>/`. For every block in the measured `.gitmodules`
the gate requires a sanctioned depth, no duplicated `path`, no recorded path that is a PREFIX of
another recorded path (the nesting signature, caught even if the depth rule were relaxed), and a
block that carries both `path` and `url`.

## Prerequisites
`bash`, `python3`, `mktemp`.

## Usage
```bash
bash scripts/gates/cm_owned_submodule_layout.sh [--repo DIR] [--gitmodules FILE] [--quiet]
```
Exit `0` PASS, `1` FAIL (each offender printed as `FAIL: line N path: reason`), `2` BLIND.

## What it does NOT check
* **The NAME axis.** §11.4.29 lowercase-snake_case naming is owned by the sweep's
  `CONST-052-case` audit; a second instrument judging the same property would drift from the
  first (§11.4.251). MEASURED 2026-12-07: this tree carries kebab-case (`repo-qa`,
  `skill-doctor`) and uppercase (`MVT`) submodule paths — that is §11.4.29 debt for CONST-052,
  not for this gate.
* **Ref resolution.** That each pinned ref exists on some remote is
  `CM-DEPENDENCY-POINTER-PREFLIGHT-FAIL-CLOSED`'s condition (§11.4.233(G)).
* **URL ownership.** `cm_hub_engine_no_ownorg_nesting.sh` matches by URL owner inside a
  checked-out engine; this gate judges the recorded layout of *this* repository.

## Edge cases
* An **absent** `.gitmodules` is BLIND, never PASS: an absent manifest and a compliant flat tree
  are indistinguishable (§11.4.201(6)). So is a manifest with zero `[submodule]` blocks.
* A deep path that does not nest inside another recorded path (`vendor/deep/thing`) is a pure
  depth violation — the paired suite uses exactly that shape to isolate the depth axis from the
  prefix check.
* The needle requires a nested fixture to FAIL and a flat compliant one to PASS.

## Related
`cm_hub_engine_no_ownorg_nesting.sh`, `verify_helix_deps_manifests.sh` (§11.4.31).
Paired suite: `cm_owned_submodule_layout_mutation_test.sh`.

## Last verified
2026-12-07 — `PASS` on this tree (29 recorded submodules, needle PASS); paired suite 11/11.
