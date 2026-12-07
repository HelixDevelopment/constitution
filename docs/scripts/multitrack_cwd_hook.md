# multitrack_cwd_hook.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Consumer-root precedence (the global-install trap)](#consumer-root-precedence-the-global-install-trap)
- [Side effects in hook mode (three detached ones)](#side-effects-in-hook-mode-three-detached-ones)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.177 / §11.4.187 / §11.4.119 / §11.4.35 / §11.4.6
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/multitrack_cwd_hook.sh`

## Overview

The thin adapter that a Claude Toolkit `cma_run` wrapper invokes on every alias
session start to learn **which directory this session should work in**. Given the
alias label it prints the alias's bound track worktree, or prints nothing (the
toolkit then leaves the session in its current checkout).

The contract with the toolkit must stay stable:

- invoked as `claude-cwd-hook <alias-label>`;
- on success: **exactly one** absolute path on stdout, exit 0;
- otherwise: print nothing (any exit) — the toolkit stays where it is;
- must be fast, read-only and must never hang or fail a session.

## Usage

```text
multitrack_cwd_hook.sh <alias>          # hook mode: print worktree or nothing
multitrack_cwd_hook.sh --install        # symlink ~/.local/bin/claude-cwd-hook -> here
multitrack_cwd_hook.sh --uninstall      # remove that symlink (only if ours)
multitrack_cwd_hook.sh --status         # symlink + per-alias resolution
multitrack_cwd_hook.sh --consumer-root [alias]   # diagnostic: root + WHY
multitrack_cwd_hook.sh -h | --help
```

## Consumer-root precedence (the global-install trap)

Because a globally installed hook runs from **outside** any consumer checkout,
self-location would shadow every sibling consumer on the host. The resolved
precedence is:

1. `MT_REPO_ROOT` env pin (highest);
2. the nearest ancestor of `$PWD` with `config/multitrack/`;
3. the operator-owned binding file (`MT_CONSUMER_ROOTS`, default
   `${XDG_CONFIG_HOME:-$HOME/.config}/multitrack/consumer_roots.conf`) — alias
   key first, then `default`;
4. nothing resolvable ⇒ export nothing and behave exactly as before.

## Side effects in hook mode (three detached ones)

After printing the path, hook mode fires best-effort, fully detached
side-effects for the resolved track — all with fds redirected to `/dev/null`
before `&`, so none can corrupt the single-line stdout or block the toolkit's
`cd "$(hook ...)"`:

- `orchestrator bind --alias A --track T`,
- one detached `multitrack_fallback_monitor.sh --daemon` per alias,
- one detached `multitrack_constitution_sync.sh for-alias A`.

The **conductor** alias resolves to no track, so it is never bound, monitored or
synced.

## Edge cases and failure modes

- **`MULTITRACK_DISABLE=1` prints nothing and exits 0** — the documented escape
  hatch. Nothing is logged in that path, so do not use it as a debugging tool.
- **The checkout-owner advisory check fails OPEN by every route**: tool absent,
  unreadable registry, unwritable lock dir, crash, timeout — the pre-existing
  behaviour is preserved. `MT_CHECKOUT_OWNER_POLICY` is `off|warn|enforce`
  (unset/unrecognised ⇒ `warn`); `MULTITRACK_AUTOMATED=1` selects `enforce` when
  no policy is set. `enforce` does not refuse a session — it withholds the
  worktree so the session stays put.
- **A tab, warning or log line on stdout breaks the toolkit.** Anything new you
  add must go to stderr or a file.
- `--install` refuses to clobber a foreign symlink and is idempotent.

## Related scripts

- [`multitrack_resolve_worktree.sh`](multitrack_resolve_worktree.md) — the
  resolver this wraps.
- [`multitrack_alias_orchestrator.sh`](multitrack_alias_orchestrator.md) — the
  bind target.
- [`multitrack_fallback_monitor.sh`](multitrack_fallback_monitor.md) — the
  monitor it arms.
- [`multitrack_constitution_sync.sh`](multitrack_constitution_sync.md) — the
  auto-sync it fires.
- [`multitrack_checkout_owner_lock.sh`](multitrack_checkout_owner_lock.md) — the
  lock behind the advisory check.

## Last verified

2026-12-04 — modes, consumer-root precedence and the three detached side effects
re-read from the working tree.
