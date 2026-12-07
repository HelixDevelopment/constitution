# cm_dependency_pointer_preflight_fail_closed.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview
The `CM-DEPENDENCY-POINTER-PREFLIGHT-FAIL-CLOSED` gate for **§11.4.233(G)**. The anchor extends the anti-mess
dependency-pointer preflight from ONE mess class to FOUR and requires it to fail closed on each:

| Class | Condition |
| --- | --- |
| `absent` | declared in `.gitmodules` but no `160000` gitlink recorded in the parent index |
| `uninitialised` | gitlink recorded but the working-tree path is missing, empty, or is not its OWN checkout |
| `drifted` | the checked-out submodule `HEAD` differs from the recorded gitlink |
| `unfetchable` | the recorded gitlink commit does not resolve in the submodule's object store |

Classes 3 and 4 are the two a `[ -d ]` check cannot see — "the fix is in the submodule but the parent ships a
different commit" and the `not our ref` clone failure.

> **Status of this gate in this repository: IMPLEMENTED, NOT WIRED.** It is deliberately absent from the
> pre-build sweep because it correctly FAILS on this checkout: 27 of 29 declared submodule paths carry content
> but are **not their own git checkout** (no `.git`), so their recorded gitlinks cannot be verified. That is a
> real §11.4.233(G) finding in the working tree, not a defect in the gate — wiring the gate red would be a
> symptom fix. Its registered deferral row therefore stays in `gate_ledger_deferrals.tsv`.

## Prerequisites
- `bash`, `git`. No network access is used or required.
- The root must be a git work-tree.

## Usage examples
```bash
scripts/gates/cm_dependency_pointer_preflight_fail_closed.sh
scripts/gates/cm_dependency_pointer_preflight_fail_closed.sh --root /path/to/project
scripts/gates/cm_dependency_pointer_preflight_fail_closed.sh --gitmodules .gitmodules --verbose
```

## Exit codes
| Code | Meaning |
| --- | --- |
| 0 | PASS — every pointer recorded, initialised, aligned and fetchable |
| 1 | FAIL — at least one pointer absent / uninitialised / drifted / unfetchable, each cited by class |
| 2 | BLIND — unusable root, not a git work-tree, or the control needle could not be seen |
| 3 | SKIP — no `.gitmodules`, or it declares zero submodule paths |

## Edge cases
- **The upward-resolution footgun, fixed deliberately.** A plain directory inside a git work-tree still answers
  `git rev-parse --git-dir` — git walks UP to the enclosing repository — so a naive probe reports the PARENT's
  `HEAD` and misclassifies every un-checked-out directory as `drifted`. The gate therefore requires
  `git rev-parse --show-toplevel` inside the submodule to equal the submodule path itself; anything else is
  `uninitialised`, which is what it actually is.
- **Control needle (§11.4.273):** before any fetchability verdict, `git cat-file -e HEAD^{commit}` must succeed
  inside a submodule — proving the same instrument can see a commit that is known present. If it cannot, the
  gate reports BLIND rather than a FALSE-NULL "nothing resolves".
- **`--gitmodules`** lets a consumer point at a non-default declaration file.

## Internal behaviour
1. Resolve root, require a git work-tree; absent `.gitmodules` → SKIP.
2. Declared paths are read with `git config -f` — git's own parser, so a quoted or oddly-spaced declaration is
   read the way git reads it (§11.4.199: drive the real tool, not an approximation).
3. Per path: gitlink in index → non-empty directory → own-checkout test → `HEAD` equality → `cat-file -e`.
4. Control needle on the first submodule that reaches it, then summary + `VERDICT:`.

## Honest boundary
The gate proves the pointer is **recorded, present, aligned with the checkout and resolvable in the LOCAL
object store**. It does NOT prove the commit exists on any REMOTE — that needs `git ls-remote`, and a hermetic
pre-build has no guaranteed network reach. The network half of the `unfetchable` class stays owed to a
network-capable seam.

## Related scripts
- `scripts/gates/cm_gate_ledger_ratchet.sh` — the ledger that keeps this gate's debt visible while unwired.
- `scripts/gates/cm_helix_deps_manifest_present.sh` — the manifest-presence sibling for the same dependency set.
- `docs/guides/dependency_manifest_user_guide.md` — the consumer bootstrap for the declaration side.

## Last verified date
2026-12-07 — executed against this repository: 29 declared pointers, 27 `uninitialised` (real working-tree
finding), 2 OK, needle seen. No paired mutation test exists yet **because the gate is not wired**; a mutation
test must land in the same change that wires it (§1.1).
