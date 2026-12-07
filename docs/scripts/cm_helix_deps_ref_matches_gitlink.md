# cm_helix_deps_ref_matches_gitlink.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:24:30Z |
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
Asserts **§11.4.31 / §11.4.201**: the `ref:` each `helix-deps.yaml` entry records is **exactly** the commit the git
index actually pins. When the two disagree the manifest **lies about the dependency graph** — the recorded forensic
case was a merge that kept `ref: d88a007` for continuum while the gitlink was `4639347`.

Resolution rules per `deps[]` entry:
- find the gitlink whose `.gitmodules` URL equals the entry's `ssh_url`;
- a **hex ref** (7–40 chars) must be a **prefix** of the gitlink sha;
- any other ref (a **tag**) is resolved inside the checked-out submodule
  (`git -C <path> rev-parse <ref>^{commit}`) and must equal the gitlink;
- an entry with a nested `path:` (a gitlink recorded *inside* a root submodule, e.g.
  `submodules/llmctl/submodules/colibri`) is resolved through its parent: the longest path prefix that is a root
  gitlink is the parent, and the nested gitlink is read with
  `git -C <parent> ls-tree <parent-gitlink> -- <rest>`.

A dep with **no matching gitlink**, or a tag that cannot be resolved (submodule not checked out, tag absent locally),
is **BLIND** — never a PASS.

## Prerequisites
- `bash`, `git`, `awk`, `python3` + PyYAML (via `scripts/deps_manifest/helix_deps_tsv.py`).
- `<root>/helix-deps.yaml`, `<root>/.gitmodules`, and the index of `<root>`.
- `--root` — constitution root (default: two directories above this script).
- Read-only git plumbing; **no network**.

## Usage examples
```bash
# the release-gating check
bash scripts/gates/cm_helix_deps_ref_matches_gitlink.sh

# an explicit root
bash scripts/gates/cm_helix_deps_ref_matches_gitlink.sh --root /path/to/constitution
```
The only flag is `--root`. **There is no `--quiet`** — `unknown arg '--quiet'` exits `2`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every ref matches its gitlink. |
| `1` | At least one **DRIFT**, or one resolution reported `BLIND`. |
| `2` | BLIND — cannot determine at all (including a usage error). Never a pass. |

Read the per-dependency lines, not only the code: a run can print several `❓ BLIND` lines and still exit `1` with a
`FAIL — helix-deps.yaml disagrees with the index` banner (measured below).

## Edge cases
- **Submodule not checked out / local tag absent** → that dependency is `BLIND`. Measured 2026-12-04:
  ```text
  ❓ BLIND  llama.cpp: no gitlink at submodules/llmctl/submodules/llama.cpp
  ❌ CM-HELIX-DEPS-REF-MATCHES-GITLINK: FAIL — helix-deps.yaml disagrees with the index (27 deps)
  ```
  exit `1`. The banner reports a disagreement over the whole manifest set; the individual BLIND lines are the ones
  that tell you *which* dependency could not be resolved.
- **BLIND is never folded into a pass**: an unresolvable nested gitlink is not treated as "no drift".
- **A hex ref shorter than the gitlink is legal** (prefix comparison), which allows a 7-char short sha in the
  manifest without demanding a full 40-char rewrite.
- **A tag is resolved inside the submodule**, so a moved tag is caught — a tag that no longer points at the pinned
  commit is a DRIFT, not a PASS.

## Internal behaviour
1. Parses `--root`; an unknown argument exits `2`.
2. Loads `helix-deps.yaml` (via the shared `helix_deps_tsv.py` helper) and `.gitmodules`.
3. Reads the index's gitlink shas for every submodule path.
4. Per `deps[]` entry: matches by `ssh_url`, then compares hex-prefix or resolves the tag inside the submodule;
   nested paths resolve through the parent gitlink's tree.
5. Prints one `✅ MATCH` / `❌ DRIFT` / `❓ BLIND` line per dependency, then the verdict line.

## Paired mutation
`scripts/gates/cm_helix_deps_ref_matches_gitlink_mutation_test.sh` is the §1.1 paired mutation and the file the
release suite invokes. It rewrites one `ref:` to an ancestor of the pinned gitlink in a scratch tree (must DRIFT),
and removes a gitlink so one entry cannot resolve (must BLIND, never PASS) — proving the resolution actually
compares rather than merely parsing.

## Related scripts
- `scripts/gates/cm_helix_deps_manifest_present.sh` — whether the manifest exists and is well-formed at all.
- `scripts/gates/cm_submodule_pin_not_downgraded.sh` — whether a **staged** gitlink change moves a pin backwards.
- `scripts/deps_manifest/helix_deps_tsv.py` — the shared YAML→TSV reader.
- `scripts/deps_manifest/verify_helix_deps_manifests.sh` — the manifest verifier this gate's inputs come from.
- `Constitution.md` §11.4.31, §11.4.201, §11.4.6 — the anchors.

## Last verified
2026-12-04T19:24:30Z — `bash scripts/gates/cm_helix_deps_ref_matches_gitlink.sh` → exit `1` on this worktree (most
nested submodules are not checked out, so several entries cannot resolve):

```text
❓ BLIND  llama.cpp: no gitlink at submodules/llmctl/submodules/llama.cpp
❌ CM-HELIX-DEPS-REF-MATCHES-GITLINK: FAIL — helix-deps.yaml disagrees with the index (27 deps)
```
