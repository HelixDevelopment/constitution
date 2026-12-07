# multitrack_constitution_sync.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Safety contract (why each step is there)](#safety-contract-why-each-step-is-there)
- [Usage](#usage)
- [Environment](#environment)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.35 / §11.4.6 / §11.4.28 / §11.4.113
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/multitrack_constitution_sync.sh`

## Overview

Keeps a consuming project's `constitution/` checkout current with its upstream
`main` — but only in the one direction that cannot lose work. It fetches and
fast-forwards, and it refuses every other situation with a logged `SKIPPED-*`
decision.

It is deliberately **not** `git submodule update`: that command re-pins the OLD
gitlink recorded in the superproject, which would undo the sync and can detach
HEAD. This helper advances the submodule's own `main` instead.

## Safety contract (why each step is there)

- **Fetch** is read-only with respect to the working tree and local branches.
- **Ancestor-guarded advance**: it moves only if current HEAD is an ancestor of
  the fetched tip. Diverged or locally-ahead ⇒ `SKIPPED-not-ff`, do nothing.
  Never force, never reset.
- **Fast-forward only**, while attached to the branch. git aborts the ff (before
  moving anything) if uncommitted work would be overwritten ⇒
  `SKIPPED-ff-blocked`, no loss. Untouched WIP survives byte-for-byte.
- **Attached-HEAD only**: a detached or other-branch HEAD ⇒
  `SKIPPED-not-on-branch`, do nothing.
- **Every path returns 0.** It runs as a best-effort side-effect of session
  start and must never fail a shell or block a session.

Every decision is printed to stdout, echoed to stderr and appended to a log, so
"it did nothing" is always a *named* nothing.

## Usage

```text
multitrack_constitution_sync.sh sync <constitution-checkout-path>
multitrack_constitution_sync.sh for-alias <alias>
multitrack_constitution_sync.sh -h | --help
```

`for-alias` resolves the alias's worktree, then syncs its constitution at
`<wt>/submodules/constitution` (standard layout), else the legacy
`<wt>/constitution`, else a path found in `.gitmodules` — ignoring any ambient
`$CONSTITUTION_DIR`. None found ⇒ `SKIPPED-no-constitution`.

## Environment

`MTCS_REMOTE` (default `origin`), `MTCS_BRANCH` (default `main`), `MTCS_LOG_DIR`
(default `<worktree>/qa-results/multitrack`, tmp fallback). `MT_*` resolver env
is honoured in `for-alias` mode.

## Edge cases and failure modes

- **Exit 0 does not mean "synced".** It means "a decision was reached and
  logged". Read the decision word (`SYNCED old->new`, `ALREADY-CURRENT`,
  `SKIPPED-*`). A consumer that treats exit 0 as success will silently believe an
  `SKIPPED-ff-blocked` checkout is current.
- **`SKIPPED-not-on-branch` is the common surprise** in a worktree that someone
  checked out to a tag or a feature branch: nothing will sync until HEAD is back
  on `main`.
- It writes at most one appended log line plus a fast-forward. It never touches
  the drive, the device pool or credentials.

## Related scripts

- [`multitrack_cwd_hook.sh`](multitrack_cwd_hook.md) — fires `for-alias` on
  activation.
- [`multitrack_resolve_worktree.sh`](multitrack_resolve_worktree.md) — resolves
  the worktree used by `for-alias`.
- `scripts/lib/constitution_layout.sh` — the layout resolution helper.

## Last verified

2026-12-04 — subcommands, the five decision words and the safety contract
re-read from the working tree.
