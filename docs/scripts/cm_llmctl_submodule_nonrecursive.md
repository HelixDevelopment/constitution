# cm_llmctl_submodule_nonrecursive.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:27:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts **§11.4.277(B) / §11.4.28(C)**: the `submodules/llmctl` entry must not re-enter this constitution
recursively. Two facts are checked, in order:

1. the parent `helix-deps.yaml` entry carries the `recursive_init: false` marker;
2. `submodules/llmctl`'s own `.gitmodules` names no repository that would pull this constitution back in.

The broader rule lives in `cm_hub_engine_no_ownorg_nesting.sh`; this gate is the **narrower re-entry check** for one
engine, kept separate because §11.4.277 names llmctl explicitly and because the marker check is decidable even when
the submodule is not checked out.

Honest boundary (§11.4.6): with the submodule **not checked out**, only the marker can be asserted — the gate then
reports `SKIP (2)` for the second fact while the overall verdict is still PASS, because a tree that cannot re-enter
cannot re-enter silently. The banner says so explicitly.

## Prerequisites
- `bash`, `grep`, `sed`.
- `<root>/helix-deps.yaml` — the parent manifest declaring the llmctl entry.
- `submodules/llmctl/.gitmodules` — only read when the submodule is present.
- No `--root` flag: the root is derived from the script location.
- Read-only; no network.

## Usage examples
```bash
# the release-gating check
bash scripts/gates/cm_llmctl_submodule_nonrecursive.sh
```
**There is no flag at all.** `unknown argument --quiet` exits `2` (verified).

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — the `recursive_init: false` marker is present, and either the submodule is absent or its `.gitmodules` names nothing re-entering. |
| `1` | FAIL — the marker is missing, or the submodule's `.gitmodules` names a re-entering repository. |
| `2` | BLIND — an input could not be read (e.g. no `helix-deps.yaml`), or a usage error. |

Note the inner `SKIP (2)` text is a **fact-level** disposition, not the process exit code: measured 2026-12-04 the
gate printed `SKIP (2) — submodules/llmctl is not checked out` and still exited `0`.

## Edge cases
- **Submodule not checked out** → `SKIP (2)` for the `.gitmodules` fact, overall `PASS`. Measured:
  ```text
  CM-LLMCTL-SUBMODULE-NONRECURSIVE: marker recursive_init: false present
  CM-LLMCTL-SUBMODULE-NONRECURSIVE: SKIP (2) — submodules/llmctl is not checked out; nothing can re-enter this constitution through it
  ✅ CM-LLMCTL-SUBMODULE-NONRECURSIVE: PASS
  ```
- **Marker missing from the manifest** → FAIL. The marker is what stops a recursive `submodule update --init` from
  pulling a second copy of the canon into the engine.
- **The submodule IS checked out and nests the canon** → FAIL, and the broader
  `cm_hub_engine_no_ownorg_nesting.sh` will also fire.
- **BLIND is never a PASS** for the manifest itself: an unreadable `helix-deps.yaml` exits `2`.

## Internal behaviour
1. Derives the root from the script location.
2. Reads `<root>/helix-deps.yaml` and requires the llmctl entry to carry `recursive_init: false`.
3. If `submodules/llmctl` is present, reads its `.gitmodules` and checks for a re-entering repository by owner and by
   reserved repository name.
4. Prints one line per fact plus the verdict banner.

## Paired mutation
`scripts/gates/cm_llmctl_submodule_nonrecursive_mutation_test.sh` is the §1.1 paired mutation and the file the release
suite invokes. It removes the marker (must FAIL) and adds a `constitution` submodule to a fixture llmctl
`.gitmodules` (must FAIL) — proving both facts are load-bearing.

## Related scripts
- `scripts/gates/cm_hub_engine_no_ownorg_nesting.sh` — the general own-org nesting check (this gate's broader sibling).
- `scripts/gates/cm_helix_deps_manifest_present.sh` — the manifest-presence duty.
- `submodules/llmctl` — the engine whose pin and dependencies are the subject (see `helix-deps.yaml`).
- `Constitution.md` §11.4.277, §11.4.28(C) — the anchors.

## Last verified
2026-12-04T19:27:00Z — `bash scripts/gates/cm_llmctl_submodule_nonrecursive.sh` → exit `0`:

```text
CM-LLMCTL-SUBMODULE-NONRECURSIVE: marker recursive_init: false present
CM-LLMCTL-SUBMODULE-NONRECURSIVE: SKIP (2) — submodules/llmctl is not checked out; nothing can re-enter this constitution through it
✅ CM-LLMCTL-SUBMODULE-NONRECURSIVE: PASS
```
