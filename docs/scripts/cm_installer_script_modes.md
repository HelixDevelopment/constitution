# cm_installer_script_modes.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Scopes (`--scope`)](#scopes---scope)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-INSTALLER-SCRIPT-MODES`.

A shell script meant to be **executed** must ship with mode `100755`. A script committed as `100644` gets made
executable on the consumer's side by `scripts/post_update_hook.sh` (STEP 5 runs `chmod +x` on every changed
`scripts/*.sh`, `scripts/hooks/*`, `scripts/label-sync/**/*.sh` and `skills/**/*.sh`) — and that mode change
leaves the consumer's constitution submodule **DIRTY**, which blocks every later run of
`update_constitution.sh`. This gate proves the shipped mode instead.

**What counts:** a file whose name ends in `.sh` **and** whose first two bytes are `#!`. A `.sh` file without a
shebang is a **sourced fragment** and is deliberately not checked.

**How it is judged:**

| Case | Assertion |
| --- | --- |
| TRACKED file | the mode git records in the index (`git ls-files -s`) must be `100755` |
| UNTRACKED file | the working-tree owner execute bit must be set — that is the bit git records as `100755` when the file is added |

### Scopes (`--scope`)

| Scope | Reach | Blocking |
| --- | --- | --- |
| `installer` (default) | the installer family: `scripts/install_constitution.sh`, `scripts/update_constitution.sh`, `scripts/gates/cm_installer_*.sh`, `tests/install/*.sh` | yes |
| `hook-chmod` | every file the post-update hook chmods: `scripts/*.sh` (direct children), `scripts/hooks/*`, `scripts/label-sync/**/*.sh`, `scripts/multitrack/track_branch_label.sh`, `skills/**/*.sh` | yes when chosen |
| `all` | every `*.sh` under `scripts/` and `tests/` | yes when chosen |

## Prerequisites
- `bash`, `git`.
- A git work tree at `--root`.

## Usage examples
```bash
# the default installer scope
bash scripts/gates/cm_installer_script_modes.sh

# the widest scope
bash scripts/gates/cm_installer_script_modes.sh --root . --scope all

# only the files the post-update hook chmods
bash scripts/gates/cm_installer_script_modes.sh --scope hook-chmod
```
Flags: `--root <dir>` (must be an existing directory), `--scope installer|hook-chmod|all`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | **PASS** — every counted script would ship as `100755`. |
| `1` | **FAIL** — each offending file is listed. |
| `2` | **BLIND** — nothing in scope, a control needle failed, or `--root` is not a git work tree. |
| `64` | Usage error — `--root` not an existing directory, or an unknown `--scope`. |

Two control needles make BLIND meaningful here, and both must be understood:

1. **The scope must contain at least one counted file**, else BLIND
   (`no shebang .sh file in scope '<scope>' under <root>`). An empty scope and a compliant tree look identical.
2. **A self-check in a scratch git repository** classifies four known fixtures with the **same** classifier:
   a known `100755` file → PASS; a known untracked `0644` file → FAIL; a tracked `100644` file → FAIL; a
   shebang-less `.sh` → SKIP. If any of the four is wrong, the instrument is broken and the gate reports
   **BLIND, never PASS**.

So exit 2 is a statement about the *instrument* or the *scope*, not about your files. Only exit 1 is a
remediation list.

## Edge cases
- **Shebang-less `.sh` files are SKIPped by design** — they are sourced fragments, and demanding `100755` on a
  fragment produces a false-positive refusal (§11.4.201(1)).
- **The git-environment is scrubbed first.** The gate unsets the caller's repository-locating `GIT_*` variables
  (list matches `CL_GIT_SCRUB_VARS` in `scripts/lib/constitution_layout.sh`, checked by
  `scripts/validation/git_env_class_census.py`), so running it from a hook cannot steer it at the wrong
  repository.
- **Untracked files are judged on the filesystem bit**, because that is what git will record on add. A file that
  is untracked-and-executable passes; once added as `100644` it would fail — so check after `git add` too.
- **The default `installer` scope is the blocking one.** `hook-chmod` and `all` are opt-in because they reach
  into trees a given project may not own.
- **Honest scope (§11.4.6).** A PASS proves the shipped/working-tree mode for the counted files on this host. It
  does not prove a consumer's existing clone is clean — a previously-applied `chmod +x` still dirties that clone
  until the mode is committed.

## Internal behaviour
Parses `--root` / `--scope` (exit 64 on bad values), creates a scratch dir under `$TMPDIR`, and builds a
throwaway git repository to run the four-fixture classifier self-check (BLIND 2 on mismatch). It verifies
`--root` is inside a work tree (BLIND 2), enumerates the scope, keeps only `#!`-prefixed `.sh` files, and
classifies each via `git ls-files -s` (tracked) or the execute bit (untracked). A counted-total of zero is
BLIND. Cleanup removes known names only, then `rmdir`.

## Related scripts
- `scripts/gates/cm_installer_script_modes_mutation_test.sh` — the paired §1.1 mutation test; it commits a
  `100644` script and proves the gate flips to exit 1.
- `scripts/gates/cm_installer_no_push_no_force.sh`, `cm_installer_snippets_consistent.sh`,
  `cm_installer_truncation_safe.sh` — the other installer-family gates.
- `scripts/hooks/post_update_hook.sh` — STEP 5's `chmod +x`, the mechanism whose side effect this gate prevents
  you from needing.
- `scripts/validation/git_env_class_census.py` — checks the `GIT_*` scrub list.

## Last verified
2026-12-04 — scopes, both control needles, flags and the four-value exit contract read from
`scripts/gates/cm_installer_script_modes.sh` (100 lines) in this worktree.
