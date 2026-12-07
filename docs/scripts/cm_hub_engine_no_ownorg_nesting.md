# cm_hub_engine_no_ownorg_nesting.sh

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
Asserts the **§11.4.28(C) EXTENSION of 2026-10-21**: an owned **hub engine** must not declare, as a nested
submodule, the constitution, the hub, any other hub engine, or any owned repository the parent already provides flat.
A nested `constitution` inside a hub engine is the canonical forbidden case — a mutual reference plus a second
drifting copy of the canon. The engine finds the canon and its siblings through **one documented resolver**
(`lib/resolve_deps.sh`), and **fails loudly** when nothing resolves.

Third-party repositories an engine genuinely builds against **remain legal** as nested submodules (third-party, never
initialised recursively).

How it decides (§11.4.201(7)(a) — match structure, not substring): the gate reads each checked-out engine's
`.gitmodules` **at the recorded (or staged) gitlink** and FAILs by **NAME MATCHING** on nested URLs — owner
`vasic-digital` / `HelixDevelopment`, or a repository named `constitution` / `HelixConstitution` under any owner.

## Prerequisites
- `bash`, `git`, `grep`, `sed`.
- A consumer project root with the hub engines checked out under `submodules/` or `constitution/submodules/`.
- No `--root` flag: the root is derived from the script location, as with the rest of this gate family.
- Read-only; no network.

## Usage examples
```bash
# the release-gating check
bash scripts/gates/cm_hub_engine_no_ownorg_nesting.sh
```
**There is no flag at all** — no `--root`, no `--quiet`. `unknown argument --quiet` exits `2` (verified). The gate is
also invoked automatically from `scripts/post_update_hook.sh` on every constitution pull.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — every inspected engine is free of own-org nesting. |
| `1` | FAIL — an engine nests an own-org repository (named in the output). |
| `2` | BLIND — an engine could not be inspected (unreadable `.gitmodules`, unresolvable gitlink). |
| `3` | SKIP — **no hub engine is checked out; nothing was inspected** (explicitly *not* a PASS). |

`3` is the important one for a fresh worktree: an un-inspected tree must never read as green.

## Edge cases
- **No hub engine checked out** → one `SKIP <path> — not checked out; nothing to inspect` line per engine, then
  `SKIP (exit 3) — no hub engine is checked out; nothing was inspected (not a PASS)`. Measured 2026-12-04 in this
  worktree, where `submodules/containers`, `submodules/superspec` and the rest are empty.
- **A third-party nested submodule** (for example another project's `llama.cpp`) is **legal** and does not FAIL.
- **Name matching, not URL parsing**: an owned repository re-homed under a new owner is still caught because the
  repository *name* `constitution` / `HelixConstitution` is matched under any owner.
- **Honest boundary (§11.4.6):** this proves the *declaration* has no own-org nesting. It does not prove a
  hand-vendored copy of the canon is absent from an engine's tree; that would be a content-level scan, not a
  `.gitmodules` read.

## Internal behaviour
1. Derives the project root from the script location.
2. Enumerates the hub engines that are actually checked out.
3. For each, reads `.gitmodules` at the recorded (or staged) gitlink.
4. Matches each nested URL against the own-org owner list and the reserved repository names.
5. Prints one `PASS` / `FAIL` / `SKIP` line per engine plus the verdict and exit code.

## Paired mutation
`scripts/gates/cm_hub_engine_no_ownorg_nesting_mutation_test.sh` is the §1.1 paired mutation and the file the release
suite invokes. It plants an engine whose `.gitmodules` nests `constitution` (must FAIL), one that nests an owned
repository by name under a foreign owner (must FAIL), and one that nests only a third-party project (must PASS) —
proving the boundary is name-based and third-party nesting is not false-refused.

## Related scripts
- `scripts/gates/cm_llmctl_submodule_nonrecursive.sh` — the narrower re-entry check for one engine.
- `scripts/gates/cm_helix_deps_manifest_present.sh` — the manifest duty for the same repositories.
- `scripts/gates/cm_helix_deps_ref_matches_gitlink.sh` — pin/`ref:` agreement.
- `scripts/post_update_hook.sh` — invokes this gate on every constitution pull.
- `Constitution.md` §11.4.28(C), §11.4.31, §11.4.201 — the anchors.

## Last verified
2026-12-04T19:27:00Z — `bash scripts/gates/cm_hub_engine_no_ownorg_nesting.sh` → exit `3` (SKIP, not PASS) in this
worktree:

```text
CM-HUB-ENGINE-NO-OWNORG-NESTING: SKIP submodules/superspec — not checked out; nothing to inspect
⚠ CM-HUB-ENGINE-NO-OWNORG-NESTING: SKIP (exit 3) — no hub engine is checked out; nothing was inspected (not a PASS)
```
