# cm_helix_deps_manifest_present.sh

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
Asserts the **§11.4.31 EXTENSION of 2026-10-21**: every **own-org** repository of a project carries a tracked,
well-formed `helix-deps.yaml` at its root — the project root, the `constitution` hub, every repository under
`<root>/submodules/*` and `<root>/constitution/submodules/*`.

This is a **thin seam wrapper** around the canonical engine `scripts/deps_manifest/verify_helix_deps_manifests.sh`
(§11.4.28/§11.4.177: consumed by reference, re-implementing nothing) and only maps the engine's verdict.

Directions that matter:
- A **third-party** repository without a manifest is `SKIP(third_party)` inside the engine and **never** makes this
  gate FAIL (golden-FALSE, §11.4.201(1)).
- An **own-org** repository that is **not checked out** is **BLIND**, never PASS — an unverifiable dependency is not
  a satisfied one.
- An **untracked** manifest does not count (§11.4.215: binding documents must be tracked).

## Prerequisites
- `bash`, `git`, `python3` **+ PyYAML** (the engine parses YAML).
- `--root` — project root. Default: the superproject that vendors this constitution, else the constitution root
  itself.
- `--own-orgs` — comma-separated own-org list (consumer data per §11.4.35; default is the engine's list).
- Read-only. No network.

## Usage examples
```bash
# the release-gating check with the default root and own-org list
bash scripts/gates/cm_helix_deps_manifest_present.sh

# an explicit project root
bash scripts/gates/cm_helix_deps_manifest_present.sh --root /path/to/project

# an explicit own-org list
bash scripts/gates/cm_helix_deps_manifest_present.sh --root /path/to/project \
  --own-orgs vasic-digital,HelixDevelopment
```
Flags are `--root` and `--own-orgs`. **There is no `--quiet`** — passing one exits `64` (`unknown argument
--quiet`), verified.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — every in-scope own-org repository carries a tracked, well-formed manifest. |
| `1` | FAIL — an own-org repository's manifest is missing, untracked, or malformed. |
| `2` | BLIND — the engine is missing, the instrument failed its needles, or an own-org repository is unreadable. |
| `64` | Usage error (unknown argument). |

Note `64` for usage is not the `2` most gates use — a caller that treats every non-zero as "product defect" will
misread a usage error here.

## Edge cases
- **Submodules not checked out** → each such own-org repository reports `BLIND` and the gate exits `2` with
  `this is not a PASS`. Measured 2026-12-04 in this worktree:
  ```text
  VERDICT: BLIND (pass=1 fail=0 blind=10 skip_third_party=17 known=0)
  ⚠ CM-HELIX-DEPS-MANIFEST-PRESENT: BLIND (exit 2) — something could not be verified (see BLIND lines); this is not a PASS
  ```
- **Third-party repositories** → `SKIP(third_party)`, e.g.
  `SKIP(third_party) submodules/superspec leaf WangX0111/superspec is not in the own-org list; no manifest required`.
  These never make the gate FAIL.
- **The engine is the authority.** This wrapper adds no policy. Its verdict vocabulary follows the engine's
  `pass / fail / blind / skip_third_party / known` counters, which is why the summary line is the most reliable
  thing to read.
- **Named-but-not-present is not PASS.** The gate reports `known=0` today; a `known` count reflects the engine's
  `KNOWN` disposition for a repository whose nesting is reported but owned by a different check.

## Internal behaviour
1. Parses `--root` and `--own-orgs`; an unknown argument is exit `64`.
2. Resolves the root (superproject that vendors this constitution, else the constitution root).
3. Invokes `scripts/deps_manifest/verify_helix_deps_manifests.sh` against that root.
4. Relays the engine's per-repository lines (`PASS` / `FAIL` / `BLIND` / `SKIP(third_party)` / `KNOWN`) unchanged.
5. Prints the engine's `VERDICT:` line and a mapped banner, then exits with the mapped code.

## Paired mutation
`scripts/gates/cm_helix_deps_manifest_present_mutation_test.sh` is the §1.1 paired mutation and the file the release
suite invokes. It removes an own-org manifest from a scratch tree (must FAIL), makes one untracked (must FAIL), and
adds a third-party repository without a manifest (must `SKIP(third_party)`, not FAIL) — proving the own-org vs
third-party boundary is the one the gate actually enforces.

## Related scripts
- `scripts/deps_manifest/verify_helix_deps_manifests.sh` — the canonical engine (`--root`, `--validate-file`,
  `--scaffold`, `--selftest`); this gate is a wrapper.
- `scripts/gates/cm_helix_deps_ref_matches_gitlink.sh` — whether a manifest's `ref:` equals the pinned gitlink.
- `scripts/gates/cm_hub_engine_no_ownorg_nesting.sh` — whether a hub engine nests own-org repositories at all.
- `docs/guides/dependency_manifest_user_guide.md` — the operator-facing guide.
- `Constitution.md` §11.4.31, §11.4.28, §11.4.35, §11.4.215 — the anchors.

## Last verified
2026-12-04T19:24:30Z — `bash scripts/gates/cm_helix_deps_manifest_present.sh` → exit `2` (BLIND) in this worktree
because most own-org submodules are not checked out:

```text
VERDICT: BLIND (pass=1 fail=0 blind=10 skip_third_party=17 known=0)
⚠ CM-HELIX-DEPS-MANIFEST-PRESENT: BLIND (exit 2) — something could not be verified (see BLIND lines); this is not a PASS
```

Also verified: `--quiet` is rejected with exit `64`.
