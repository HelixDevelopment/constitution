# multitrack_resolve_worktree.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Resolution order](#resolution-order)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.111 / §11.4.167 / §11.4.177 / §11.4.6
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/multitrack_resolve_worktree.sh`

## Overview

Deterministic resolver: given an alias name it prints the absolute path of the
git worktree that alias should work in. It is the CORE of the "permanent
multi-track switch" — the cwd-hook is merely its toolkit-facing adapter.

## Resolution order

0. **Auto-conductor** — if the alias equals the config `conductor:` key it is
   never worktree-bound: print nothing, exit 0 (same as `role:main`).
1. **An active orchestrator binding** for this alias in `bindings.snapshot`. An
   alias may serve several tracks; the **most recent** binding (greatest `acq`)
   wins.
2. **The stable default map** from `config/multitrack/<host>.yaml`: the ordered
   `native` aliases map positionally onto the ordered `feature`-role tracks,
   EXCLUDING the conductor alias and any `excluded_aliases:`. With conductor
   `claude1` that is `claude2→track-2`, `claude3→track-3`, `claude4→track-4`.
   The `main` track (track-1) is **never** worktree-bound — git forbids the main
   branch in two worktrees, so main stays on the shared checkout.
3. Worktree path = `<track mount>/<subdir>`, subdir defaulting to the repo
   basename (override `MT_WORKTREE_SUBDIR`).

The candidate is then **guarded**: the mount must be a live mountpoint, `<wt>/.git`
must exist, and `git rev-parse --is-inside-work-tree` must pass. Only then is the
path printed.

## Usage

```text
multitrack_resolve_worktree.sh resolve <alias>   # print worktree, or exit 3
multitrack_resolve_worktree.sh track   <alias>   # print track id, or 3 / 10
multitrack_resolve_worktree.sh map               # table: alias track worktree state
multitrack_resolve_worktree.sh -h | --help
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | printed a valid worktree (or the switch is disabled / alias is the conductor) |
| `3` | no valid worktree — the caller must fall back to the shared checkout |
| `10` | `track` subcommand: the alias resolves to STAY-HOME (conductor / excluded) |
| `2` | usage error |

## Edge cases and failure modes

- **Exit 0 with empty output is a real outcome**, not a bug: it means "no
  worktree, stay where you are" (conductor, disabled, main). Callers that treat
  empty output as an error will mishandle the conductor session.
- **The guard is what keeps a caller out of an unmounted drive.** Printing a path
  that merely *exists* in the YAML is the failure this guard prevents; never
  shortcut it.
- **Excluded aliases are filtered BEFORE positional mapping**, so listing one does
  not shift every later alias onto the wrong track.
- Read-only: it reads config, the bindings snapshot, `findmnt` and git. It writes
  nothing and takes no lock.

## Related scripts

- [`multitrack_cwd_hook.sh`](multitrack_cwd_hook.md) — the adapter that calls it.
- [`multitrack_config.sh`](multitrack_config.sh) — host/config loading.
- [`multitrack_alias_orchestrator.sh`](multitrack_alias_orchestrator.md) — the
  `bindings.snapshot` source.
- `test_multitrack_excluded_aliases.sh` — the exclusion regression guard.

## Last verified

2026-12-04 — resolution order, subcommands and exit codes re-read from the
working tree.
