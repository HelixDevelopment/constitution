# deps_manifest/verify_helix_deps_manifests.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Output](#output)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The canonical §11.4.31 dependency-manifest **verifier and skeleton generator**. Every own-org repository of a project
must carry a **tracked, well-formed** `helix-deps.yaml` at its root; this tool walks the tree and reports one verdict
per repository.

The walk covers: the project root, every submodule the root declares in `.gitmodules` (the `constitution` hub
included), every submodule the hub declares, and any checked-out repository found under `<root>/submodules/*` or
`<hub>/submodules/*` that `.gitmodules` does not declare. The hub is found in **both** layouts (standard
`submodules/constitution` first, legacy `constitution`) and at any other `.gitmodules` path whose checkout is a
constitution tree (`Constitution.md` + `scripts/`).

Verdict vocabulary — five values, and the two "not a problem here" ones are deliberately **not** `PASS`:

| Verdict | Meaning |
| --- | --- |
| `PASS` | own-org repository with a tracked, well-formed manifest |
| `FAIL` | manifest missing, untracked, malformed, incomplete, or an own-org nesting violation |
| `SKIP(third_party)` | third-party repository: not required, and **never reported as PASS** |
| `KNOWN` | a leaf nests an own-org repository and its parent entry carries `recursive_init: false`; that debt is owned by `CM-HUB-ENGINE-NO-OWNORG-NESTING`, not hidden here |
| `BLIND` | cannot determine — own-org repository not checked out, unreadable root, or a broken instrument |

## Prerequisites
- `bash`, `git`, `python3` **with PyYAML**.
- The engine `helix_deps_manifest.py` beside this script (the schema rules, the walk and the scaffold heuristics all
  live there).
- Consumed **by reference** (§11.4.28 / §11.4.177): no project literal is baked in — the project root is an argument.

## Usage examples
```bash
# verify a whole project tree
bash scripts/deps_manifest/verify_helix_deps_manifests.sh --root /path/to/project

# verify ONE manifest file
bash scripts/deps_manifest/verify_helix_deps_manifests.sh --validate-file helix-deps.yaml

# print a correct skeleton (never overwrites; prints to stdout by default)
bash scripts/deps_manifest/verify_helix_deps_manifests.sh --scaffold submodules/newdep
bash scripts/deps_manifest/verify_helix_deps_manifests.sh --scaffold submodules/newdep --write

# prove the verifier's own control needles
bash scripts/deps_manifest/verify_helix_deps_manifests.sh --selftest
```

Own-org list resolution order: `--own-orgs`, else `$HELIX_OWN_ORGS`, else `vasic-digital,HelixDevelopment`. The
**project root is always required to carry a manifest whatever its organisation**, so a personal-account root is still
checked.

## Output
One line per repository — `STATUS<TAB>path<TAB>role<TAB>detail` — then a machine-readable verdict line:

```text
VERDICT: BLIND (pass=1 fail=0 blind=10 skip_third_party=17 known=0)
```

Parse the `VERDICT:` line; the per-repository lines are the evidence behind it.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — no `FAIL` and no `BLIND` |
| `1` | FAIL |
| `2` | BLIND — nothing failed but something could not be verified, **or** the instrument failed its own control needles |
| `64` | usage error |

Mode-specific: `--scaffold` → `0` printed/written, `1` **refused because the file exists**, `2` directory unreadable,
`64` usage. `--validate-file` → `0`/`1`, `2` unreadable. `--selftest` → `0`/`1`.

## Edge cases
- **`BLIND` is not a soft failure — it exits `2`.** A repository that is own-org but **not checked out** cannot be
  verified, and "not checked out" must never read as "verified". Measured 2026-12-05 on this checkout:
  `--root .` → exit `2`, `VERDICT: BLIND (pass=1 fail=0 blind=10 skip_third_party=17 known=0)`, with lines such as
  `BLIND  submodules/containers  leaf  own-org repository not checked out (git submodule update --init --
  submodules/containers); cannot verify`.
- **`SKIP(third_party)` is never a `PASS`.** Measured in the same run:
  `SKIP(third_party)  submodules/superspec  leaf  WangX0111/superspec is not in the own-org list; no manifest
  required`. Counting it as a pass would inflate coverage with repositories the rule does not apply to.
- **`--scaffold` never overwrites.** It exits `1` when `helix-deps.yaml` already exists, which is the safe default: a
  regeneration that clobbered a filled-in manifest would destroy work. Without `--write` it only prints.
- **`--selftest` carries the control needles**: a golden-good manifest, a golden-bad (missing leaf) manifest and a
  negative control (uninitialised). Measured 2026-12-05 → exit `0`, `SELFTEST PASS (6/6)`.
- **The `KNOWN` verdict is a deliberate redirect, not a pass.** It exists so the hub-engine nesting debt is *visible*
  and owned by a different gate rather than absorbed here.
- **PyYAML absent is a hard failure, not a fallback parse.** The engine refuses rather than reading a manifest with a
  weaker reader — the whole point of §11.4.31's structural parsing is that hand-rolled line parsers got the shape
  wrong.

## Internal behaviour
1. Resolve the own-org list and the project root.
2. Discover candidate repositories per the walk above.
3. For each: determine role (root / leaf / hub), resolve organisation from the `.gitmodules` URL (or the checkout's
   `origin` as a fallback), then check manifest presence, tracked-ness and schema shape via the engine.
4. Print one `STATUS<TAB>path<TAB>role<TAB>detail` line per repository.
5. Aggregate into the `VERDICT:` line and exit with the code above.

## Related scripts
- `scripts/deps_manifest/helix_deps_manifest.py` — the engine (walk, schema rules, scaffold heuristics).
- `scripts/deps_manifest/helix_deps_tsv.py`, `helix_deps_tsv.sh`, `helix_deps_field.py` — the structural readers other
  bash tools use instead of hand-written parsers.
- `scripts/deps_manifest/override_guard.sh` — production-safe test-override resolution.
- `scripts/gates/cm_helix_deps_manifest_present.sh` — the gate that consumes the verifier.
- `docs/manuals/dependency_manifest_manual.md`, `docs/guides/dependency_manifest_user_guide.md`,
  `docs/faq/dependency_manifest_faq.md` — the §11.4.257 documentation trio.
- `Constitution.md` §11.4.31, §11.4.28, §11.4.177.

## Last verified
2026-12-05T09:00:00Z — `--selftest` → exit `0`, `SELFTEST PASS (6/6)` (`golden-good`, `golden-bad-missing-leaf`,
`negative-control-uninit`). `--root .` on this checkout → exit `2`,
`VERDICT: BLIND (pass=1 fail=0 blind=10 skip_third_party=17 known=0)` — BLIND because ten own-org submodules are not
checked out in this worktree; that is the documented, honest outcome, not a `PASS`.
