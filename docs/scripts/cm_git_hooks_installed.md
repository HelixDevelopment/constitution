# cm_git_hooks_installed.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The §11.4.205 forensic this gate closes](#the-114205-forensic-this-gate-closes)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-GIT-HOOKS-INSTALLED` — the FR-012 **declared-active** check for **§11.4.205**.

*"Installed" is a VERIFIED RUNTIME STATE, never a source-layer assertion (§11.4.108).* Asserting that an
installer *exists* proves nothing about whether any hook is live. This gate reads the **live hook path** and
compares its contents byte-for-byte against the tracked sources.

### The §11.4.205 forensic this gate closes
The superseded implementation asserted this token by delegating to the project installer's own `--verify`, and
therefore inherited that installer's self-referential declared set: the installer's `HOOKS=` literal was **both**
the declared set and the install set, so it could report `DRIFT` in a hook it named but never the **OMISSION**
of one it did not. Measured: it reported `ok=4 missing=0 drifted=0 rc=0`, and the gate above it printed
`PASS  CM-GIT-HOOKS-INSTALLED  5 hook(s) installed`, while `post-merge` did not exist in the live hook path at
all. (Its "5" was not even a hook count — it counted the `lib/` **directory** the installer copies alongside the
hooks.)

A gate that only checks the four hooks it happens to list **cannot fail on the fifth.** This gate therefore
derives the declared set **twice, independently**, and **refuses when the two derivations disagree**:

| Id | Derivation |
| --- | --- |
| `D1` | the consumer's hook map — what is declared **for install** |
| `D2` | a scan of the consumer's source roots, filtered to the closed set of canonical git hook names — proof the map **omits nothing** |

`D2` is what the old check structurally could not have: an **omission detector**.

`D2` is a *filtered* scan rather than a raw directory listing on purpose (§11.4.201(1)): an unfiltered listing
would flag every helper file in the source root as a missing hook, which is a false-positive refusal engine.

## Prerequisites
- `bash`, `grep`, `find`, `cmp`/`sha256sum`.
- A git repository (`--repo`), a hook map (`--map`), one or more source roots (`--source-root`), and a live
  hook dir (`--hook-dir`, normally `.git/hooks`).

## Usage examples
```bash
# the standard invocation, defaults resolved from the repo
bash scripts/gates/cm_git_hooks_installed.sh --repo /path/to/repo

# explicit map / source roots / hook dir
bash scripts/gates/cm_git_hooks_installed.sh --repo . \
  --map config/git_hooks.map \
  --source-root scripts/hooks \
  --hook-dir .git/hooks

# control needle / isolation (how the mutation test aims the gate elsewhere)
bash scripts/gates/cm_git_hooks_installed.sh --repo . --needle scripts/hooks/post-merge

# declare that this checkout IS the canon repository
bash scripts/gates/cm_git_hooks_installed.sh --standalone-canon

# run the embedded selftest table
bash scripts/gates/cm_git_hooks_installed.sh --selftest
```
Flags: `--repo`, `--map`, `--source-root` (repeatable), `--hook-dir`, `--needle`, `--selftest`, `--quiet`,
`--standalone-canon`, `--help|-h`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | The two derivations agree, every declared hook is present in the live hook path, and every live hook matches its tracked source byte-for-byte. |
| `1` | A declared hook is **missing** or **drifted**, or the two derivations **disagree**. |
| `2` | **BLIND** — usage error, an unreadable repo/map/source root, the control `--needle` not found, or another condition under which the gate cannot certify what it read. |

The internal helpers return `2` for the "cannot certify" branch, which is how BLIND propagates: **exit 2 means
the gate refused to answer**, and the §11.4.201(6) principle behind it is stated in the gate's own header — *a
blind instrument and a clean tree must never be confused*. Exit 1 is the real finding. Reporting exit 2 as
"hooks are missing" is the mistake; read the message.

## Edge cases
- **Omission is the headline failure.** `D1` vs `D2` disagreement means the map forgot a hook that exists in the
  source roots — the exact bug class the old implementation could not see.
- **`--needle` is a control**, used to prove the instrument can see a known-present hook through the same path.
  A needle that is not found yields BLIND (2), not a reported absence.
- **`--standalone-canon` declares topology**, changing default path resolution for the canon checkout; it does
  not weaken a check.
- **`--selftest` runs a fixture table** (`st_rc`) covering the certify / refuse / blind branches. It is an
  *in-file* selftest — for the CLI-path proof of a gate in this family, see
  `cm_escape_ratchet_selftest.sh`'s rationale for why an in-file selftest can miss a dispatch-line mutation.
- **Byte-for-byte, not mtime.** A hook that is present but hand-edited fails; drift is a content comparison.
- **Honest scope (§11.4.6).** A PASS proves the live hook path matches the tracked sources **on this host,
  now**. Hooks are installed per-clone, so a PASS on the constitution checkout says nothing about a consumer's
  clone.

## Internal behaviour
Parses the argument set, resolves `REPO`, `MAP`, `SOURCE_ROOTS` and `HOOK_DIR`, then derives `D1` from the hook
map and `D2` from a filtered scan of the source roots against the closed canonical-name set. Disagreement is a
FAIL. For each declared hook it then checks presence in the live hook dir and a byte-for-byte comparison against
its tracked source. Internal functions return `2` for any state the gate cannot certify, which surfaces as exit
2. Read-only.

## Related scripts
- `scripts/gates/cm_git_hooks_installed_mutation_test.sh` — the paired §1.1 mutation test; it deletes a hook and
  an entry from the map in turn and proves both the omission detector and the drift check refuse.
- `scripts/install_git_hooks.sh`-class installer — the artefact whose `--verify` the old implementation
  delegated to (the collapse this gate removes).
- `scripts/hooks/post_update_hook.sh` — the §11.4.164 pull-time seam.

## Last verified
2026-12-04 — the D1/D2 double derivation, the forensic it closes, flags and exit contract read from
`scripts/gates/cm_git_hooks_installed.sh` (391 lines) in this worktree.
