# deps_manifest/helix_deps_manifest.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Own-org determination](#own-org-determination)
- [Walk order](#walk-order)
- [Usage examples](#usage-examples)
- [Verdicts](#verdicts)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The canonical engine behind `verify_helix_deps_manifests.sh` (constitution §11.4.31). It verifies that every own-org
repository of a project carries a well-formed, **tracked** `helix-deps.yaml` at its root, and it generates a correct
skeleton for a repository that has none.

This is a **library/engine with CLI modes**, not primarily a CLI: the shell verifier is the documented entry point, and
the schema rules, tree walk and scaffold heuristics live here so there is exactly one implementation.

## Prerequisites
- `python3` (stdlib) **plus PyYAML**, and `git`.
- A project root (an argument), never a hardcoded path — §11.4.28 / §11.4.177.
- No network access is used.

## Own-org determination
The organisation of a repository's remote URL — the `.gitmodules` URL, with the checkout's `origin` as a fallback —
matched **case-insensitively** against the own-org list: `--own-orgs`, else `$HELIX_OWN_ORGS`, else
`vasic-digital,HelixDevelopment`. The **project root is always required** to carry a manifest whatever its
organisation.

## Walk order
1. The project root.
2. Every submodule the root declares in `.gitmodules` (including the constitution hub).
3. Every submodule the hub declares.
4. Any checked-out repository under `<root>/submodules/*` or `<hub>/submodules/*` that `.gitmodules` does not declare.

The hub is located in both layouts — standard `submodules/constitution` first, legacy `constitution` (`HUB_RELS`, kept
in step with `scripts/lib/constitution_layout.sh`) — and at any other `.gitmodules` path whose checkout is a
constitution tree (`Constitution.md` + `scripts/`).

## Usage examples
Driven through the shell verifier, which is the supported surface:
```bash
bash scripts/deps_manifest/verify_helix_deps_manifests.sh --root /path/to/project
bash scripts/deps_manifest/verify_helix_deps_manifests.sh --validate-file helix-deps.yaml
bash scripts/deps_manifest/verify_helix_deps_manifests.sh --scaffold submodules/newdep --write
bash scripts/deps_manifest/verify_helix_deps_manifests.sh --selftest
```

## Verdicts
| Verdict | Meaning |
| --- | --- |
| `PASS` | own-org repository with a tracked, well-formed manifest |
| `FAIL` | manifest missing, untracked, malformed, incomplete, or an own-org nesting violation |
| `SKIP(third_party)` | third-party repository: not required, **never** reported as `PASS` |
| `KNOWN` | a leaf nests an own-org repository and its parent entry carries `recursive_init: false`; owned by `CM-HUB-ENGINE-NO-OWNORG-NESTING`, not hidden here |
| `BLIND` | cannot determine — own-org repository not checked out, unreadable root, or broken instrument |

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — no FAIL, no BLIND |
| `1` | FAIL |
| `2` | BLIND — no FAIL but at least one BLIND, **or** the instrument failed its own control needles |
| `64` | usage error |

`--scaffold`: `0` printed or written, `1` refused (file exists), `2` directory unreadable, `64` usage.
`--validate-file`: `0` / `1` / `2` (unreadable). `--selftest`: `0` / `1`.

## Edge cases
- **`recursive_init: false` demotes a nesting finding to `KNOWN`, it does not delete it.** The debt is real; it is
  handed to the gate that owns that class so two gates cannot disagree about the same repository.
- **An own-org repository that is not checked out is `BLIND`, never `SKIP`.** "I could not look" and "the rule does
  not apply" are different facts, and collapsing them is how an unverified repository becomes a green row.
- **PyYAML is a hard requirement.** The engine refuses rather than falling back to a line-based reader, because
  hand-written line parsers were measured getting the shape wrong (bare `-`, quoted keys, `key :`, duplicate keys) —
  the finding that produced the structural readers in the first place.
- **`--scaffold` cannot overwrite.** Refusing an existing file is the safe default; a scaffold that clobbered a
  filled-in manifest would destroy work.
- **The selftest is the instrument's control needle.** It expects a golden-good, a golden-bad (missing leaf) and a
  negative control (uninitialised) case; measured 2026-12-05 via the verifier → `SELFTEST PASS (6/6)`.
- **The scaffold emits placeholders the verifier itself rejects.** That is deliberate: a skeleton cannot be committed
  as-is, so the placeholder must be replaced with a real value before the manifest can pass.

## Internal behaviour
1. Resolve own-org list, project root and hub location.
2. Discover candidate repositories in the documented walk order.
3. Classify each by organisation and role.
4. Parse the manifest with PyYAML (strict: all scalars strings, duplicate keys refused) and validate the schema.
5. Emit verdict records and aggregate them into the `VERDICT:` line consumed by the shell wrapper and the gate.

## Related scripts
- `scripts/deps_manifest/verify_helix_deps_manifests.sh` — the documented entry point wrapping this engine.
- `scripts/deps_manifest/helix_deps_tsv.py`, `helix_deps_field.py` — the structural readers that share the same
  strict loader, so a bash consumer cannot read a manifest differently from the verifier.
- `scripts/lib/constitution_layout.sh` — the layout helper `HUB_RELS` is kept in step with.
- `docs/manuals/dependency_manifest_manual.md` — the full schema reference.
- `Constitution.md` §11.4.31, §11.4.28, §11.4.177, §11.4.233(G).

## Last verified
2026-12-05T09:00:00Z — exercised through the shell verifier: `--selftest` → exit `0`, `SELFTEST PASS (6/6)`;
`--root .` → exit `2`, `VERDICT: BLIND (pass=1 fail=0 blind=10 skip_third_party=17 known=0)`.
A direct `python3 helix_deps_manifest.py` invocation is **not** the documented surface and was not performed.
