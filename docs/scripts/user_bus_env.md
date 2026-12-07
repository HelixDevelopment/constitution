# user_bus_env.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:15:21Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes / return values](#exit-codes-return-values)
- [Contract — what a caller must set, what it may read](#contract-what-a-caller-must-set-what-it-may-read)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

**This is a library. It is `source`d, never executed.** Mode `rw-rw-r--`, written to **POSIX sh** so it works
under `sh`, `dash`, `busybox sh` and `bash`.

It finds the caller's **own systemd `--user` bus** (CON-125; CON-118 follow-ups F110-1/F110-2/F110-3).

The problem: a clean environment — `env -i`, the full-suite runner, cron — carries no `XDG_RUNTIME_DIR`, or one
that points somewhere **without** a bus. Then `systemctl --user` and `systemd-run --user` are blind even though
the user manager is running, and a script reports "no user session" when there is one.

It never guesses. A bus counts **only** when `<dir>/bus` is a **socket** (`test -S`) **owned by the calling
user** (`test -O`) — the same rule in every branch. A socket owned by somebody else is reported as `foreign`
rather than used, because it is not this user's manager.

## Prerequisites

- A POSIX shell, `id`.
- `test -S` and `test -O` support (POSIX; `-O` is a common extension available in dash/busybox/bash).
- No network, no writes, no `systemctl` invocation.

## Usage examples

```sh
. "$CONSTITUTION/scripts/lib/user_bus_env.sh"

if ub_user_bus_env; then
  echo "bus: $UB_BUS_PATH (source: $UB_SOURCE)"
  systemctl --user is-system-running
else
  case $? in
    1) echo "no user bus on this host: skip" ;;
    2) echo "bus at $UB_BUS_PATH belongs to another user: skip" ;;
  esac
fi

# a sandboxed standard runtime dir (the helper's own test seam)
UB_STD_RUNTIME_DIR="$SANDBOX/run-user" ub_user_bus_env
```

## Exit codes / return values

| Return | `UB_SOURCE` | Meaning |
| --- | --- | --- |
| `0` | `inherited` | the **caller's** `XDG_RUNTIME_DIR` already holds an owned bus; `XDG_RUNTIME_DIR` is exported unchanged |
| `0` | `derived` | the standard `pam_systemd` directory (`/run/user/<uid>`, or `UB_STD_RUNTIME_DIR`) holds an owned bus; `XDG_RUNTIME_DIR` is **set to it** and exported |
| `1` | `absent` | no bus socket in either place — the topology is genuinely absent; callers **SKIP or refuse with a reason** |
| `2` | `foreign` | a bus socket exists but is **not owned by the caller**; `UB_BUS_PATH` names it — callers SKIP or refuse, **never use it** |

`XDG_RUNTIME_DIR` is left **untouched** on returns `1` and `2`.

## Contract — what a caller must set, what it may read

- **Optional input:** `UB_STD_RUNTIME_DIR` overrides `/run/user/<uid>` — for the helper's own test only.
- **May read after the call:** `UB_SOURCE` (`inherited` | `derived` | `absent` | `foreign`), `UB_BUS_PATH`
  (the bus socket path, empty when absent). Every other name the function uses is prefixed `_ub_` so it cannot
  collide with a caller's variables.

## Edge cases

- **`XDG_RUNTIME_DIR` unset or empty** — skipped, and the standard directory is tried. That is the `env -i` and
  cron case this library exists for.
- **`XDG_RUNTIME_DIR` set but with no `bus` socket** — not an error; the standard directory is still tried.
- **A `bus` that exists but is not a socket** (a regular file, a directory) — `test -S` fails, so it is not a
  bus. No guessing from the name alone.
- **A socket owned by another user** — `foreign`, returned as `2`, with `UB_BUS_PATH` naming it. Crucially the
  function **does not fall through to the standard directory** in that case: if the inherited candidate is
  foreign, `_ub_foreign` is remembered and the standard path is only used if it is *owned*; otherwise the
  foreign path is reported so the caller can say *why* it skipped.
- **Both candidates foreign** — the **inherited** one is reported (it is remembered first and only overwritten
  if the standard one is also foreign and the inherited was empty).
- **`id -u` failing** — `_ub_std` becomes `/run/user/` (empty uid), which will not hold a bus, so the answer is
  `absent` rather than a wrong path.
- **`UB_BUS_PATH` is always reset** at entry, so a stale value from an earlier call cannot be read as a result.
- **The export is the point.** On success `XDG_RUNTIME_DIR` is **exported**, so `systemctl --user` and
  `systemd-run --user` in the calling script and its children see it. Setting it without exporting would make
  the function succeed while the very tools it exists to unblock stay blind.

## Internal behaviour

1. Resets `UB_SOURCE=absent`, `UB_BUS_PATH=""`, computes `_ub_std` from `UB_STD_RUNTIME_DIR` or
   `/run/user/$(id -u)`, and clears `_ub_foreign`.
2. If `XDG_RUNTIME_DIR` is non-empty and `-S "$XDG_RUNTIME_DIR/bus"`: if `-O` also holds, set
   `UB_SOURCE=inherited`, `UB_BUS_PATH`, export `XDG_RUNTIME_DIR`, return 0. Otherwise remember the path in
   `_ub_foreign`.
3. If `-S "$_ub_std/bus"`: if `-O` also holds, set `UB_SOURCE=derived`, `UB_BUS_PATH`, assign
   `XDG_RUNTIME_DIR=$_ub_std`, export, return 0. Otherwise remember it as foreign **only if** no foreign
   candidate was remembered yet.
4. If a foreign candidate was remembered, set `UB_SOURCE=foreign`, `UB_BUS_PATH`, return 2.
5. Otherwise return 1 (`absent`).

## Related scripts

- `scripts/lib/test_user_bus_env.sh` — this library's suite (77 lines), using `UB_STD_RUNTIME_DIR` as the seam.
- `scripts/lib/tmp_run_dir.sh` — sibling library, also consumed by tests and the full-suite runner.
- Consumers: any script that must reach a systemd **user** manager from a clean environment (the full-suite
  runner and cron-driven gates are the motivating cases).

## Last verified

2026-12-04 — `bash -n scripts/lib/user_bus_env.sh` → exit 0 (a library: sourced, not executed).

Behaviour a reader can repeat (the outcome depends on the host, and all three are honest):

```sh
sh -c '. scripts/lib/user_bus_env.sh; ub_user_bus_env; echo "rc=$? source=$UB_SOURCE bus=$UB_BUS_PATH"'
```

Expected on a normal desktop session: `rc=0 source=inherited bus=/run/user/<uid>/bus` (or `derived` when
`XDG_RUNTIME_DIR` was unset). On a host with no user manager: `rc=1 source=absent bus=`. On a host where the
socket belongs to another user: `rc=2 source=foreign bus=<that path>`.
