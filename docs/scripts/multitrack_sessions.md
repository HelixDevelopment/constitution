# multitrack_sessions.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-06T14:28:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The two traps this file exists to close](#the-two-traps-this-file-exists-to-close)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.187 / §11.4.147 / §11.4.116 / §11.4.10 / §11.4.133
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/multitrack_sessions.sh`

## Overview

The headless **spawn / drive / resume / status / stop** primitive: the piece that
lets a conductor (Track-1) drive an autonomous per-track worker with no human at
a terminal.

Per spawn it: asks the host-budget guard whether it may start another worker
(there is **no `--force`**), resolves the worker cwd from RB-01, `unset`s
`ANTHROPIC_API_KEY` in the child, applies the selected alias's auth, launches
`claude -p --output-format stream-json --verbose`, captures the `session_id` from
the first `system/init` event, and persists `{alias, session_id, cwd, pid,
status}` to the agent registry.

## The two traps this file exists to close

- **`ANTHROPIC_API_KEY` precedence.** A live key in the environment silently
  overrides subscription/provider auth in headless mode, billing the wrong
  account. It is `unset` for the child only, always.
- **Exit code is not the verdict.** Success is read from the terminal `result`
  event's `is_error`/`subtype`, never from the process exit code — a worker can
  exit non-zero on a SUCCESSFUL result and vice versa.

`resume <session_id>` must run in the **same cwd and same config dir** as the
spawn, or Claude Code cannot find the session; the registry snapshot is what
supplies those.

## Prerequisites

- `sh` (POSIX), `sed`, `awk`, `date`, `mktemp`; `timeout` if available.
- `multitrack_host_budget.sh` and `multitrack_resolve_worktree.sh` as siblings.
- `claude` on `PATH` (or `MT_CLAUDE_BIN`). The test suite points this at a mock,
  so no real account or network is used.

## Usage

```text
multitrack_sessions.sh spawn  <track-alias> [--cwd DIR] [--alias A]
                               [--config-dir DIR] [-- <extra claude args>]
multitrack_sessions.sh drive  <session_id>  [-- <extra claude args>]
multitrack_sessions.sh resume <session_id>  [--cwd DIR] [--alias A]
                               [--config-dir DIR] [-- <extra claude args>]
multitrack_sessions.sh status [<track-alias>]
multitrack_sessions.sh stop   <track-alias|session_id>
```

Key environment: `MT_WORKER_ALIAS` / `MT_WORKER_CONFIG_DIR` (the auth **selector**
— no alias is hardcoded here), `MT_WORKER_CWD`, `MT_SESSIONS_DIR`,
`MT_CLAUDE_BIN`, `MT_SPAWN_TIMEOUT` (default 120 s), `MT_REPO_ROOT`.

## Edge cases and failure modes

- **A bare `shift` on an EMPTY argument list is FATAL under dash (CON-071).**
  `shift 2>/dev/null || true` is `shift 1` (the `2` binds to the redirection)
  but the `|| true` cannot rescue it: `shift` is a POSIX special builtin, so on
  dash a failed `shift` with `$#` = 0 terminates the non-interactive shell
  BEFORE the `||` list is evaluated — `{ shift ...; } || true` dies too. The
  symptom was `multitrack_sessions.sh` with no arguments printing nothing and
  exiting 2, and the same silent death for bare `spawn` / `drive` / `resume`.
  Every dispatch site now guards with `$#` first
  (`if [ $# -gt 0 ]; then shift; fi`). Never write `shift ... || true`.
  Regression guard: `test_multitrack_sessions_dash_empty_args.sh` (it
  self-checks the fatal-`shift` premise of the shell under test and skips on a
  shell where the premise does not hold, and it carries a paired mutation that
  restores the pre-fix form and requires the suite to go RED).
- **A dangling value-taking flag used to be an unbounded busy-loop.** `spawn t
  --cwd` with no value made `shift 2` a no-op, so `$1` never advanced. It is now
  a clean "missing value" error; the regression guard is
  `test_multitrack_sessions_argparse.sh`. Do not reintroduce a bare `shift 2`
  in a value branch.
- **A synchronously completed spawn records an EMPTY pid** rather than the
  wrapper's own `$$`. That matters: recording `$$` made `stop` able to signal an
  unrelated process once the kernel recycled the pid (§11.4.133).
- **`stop` refuses a pid whose `/proc` cmdline does not look like a worker**, so
  a stale registry entry cannot turn `stop` into a random `kill`.
- `MT_BALANCE_AUTOSELECT=1` opts the spawn into RB-06 route selection; the
  default is a byte-identical no-op, and an explicit `--alias` always wins.
- Registry layout: `MT_SESSIONS_DIR/events.jsonl` (append-only) and
  `tracks/<track>.json` (atomic temp+rename). Default is tmpfs — durable
  recovery is [`multitrack_supervisor.sh`](multitrack_supervisor.md)'s job.

## Related scripts

- [`multitrack_supervisor.sh`](multitrack_supervisor.md) — durable state +
  crash re-hydration over this registry.
- [`multitrack_host_budget.sh`](multitrack_host_budget.md) — the pre-spawn guard.
- [`multitrack_balance.sh`](multitrack_balance.md) — chooses the route.
- [`multitrack_resolve_worktree.sh`](multitrack_resolve_worktree.md) — resolves
  the cwd.

## Last verified

2026-12-06 — empty-argument-list dispatch re-verified under `sh` (dash), the
regression guard above run RED-then-GREEN. Subcommand dispatch, the
auth-selector env names and the success-from-`result` rule re-read from the
working tree.
