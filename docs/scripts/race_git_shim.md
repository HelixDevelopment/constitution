# race_git_shim.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:15:21Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Environment variables](#environment-variables)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A **test-only** `git` shim for `tests/sync/test_robustness.sh`. **It is never used by the engine.**

It stands on `PATH` as `git` (through a two-line launcher the test writes) and plays a **user acting in the
project while an engine run is in flight**, then executes the real git with the unchanged argument vector.

The distinction that matters: **it is a test double for the USER, never for git.** Every git call still reaches
the real binary (`SXR_GIT`), so the engine is always talking to real git — only the environment around it changes.
That is what makes the race checks meaningful: they test the engine's reaction to a concurrent user, not its
reaction to a fake git.

It is driven entirely by environment variables and it does nothing unless both `SXR_ACTION` and `SXR_ON` are set.

## Prerequisites

- `python3` (shebang is `#!/usr/bin/python3 -I`), the real `git` binary.
- The test must set **`SXR_GIT`** (absolute path to the real git) — without it the shim falls back to
  `/usr/bin/git`.
- The launcher the test writes must `exec` this file, so the shim sees the argument vector unchanged.

## Environment variables

| Name | Meaning |
| --- | --- |
| `SXR_GIT` | the real git binary (absolute path) |
| `SXR_ACTION` | `commit` \| `switch-branch` \| `checkout-branch` \| `touch-file` \| `stage-path` \| `chmod-out` \| `sigterm-parent` \| `plant` |
| `SXR_ON` | `<subcommand>@<realpath of the -C directory>` — the engine call that triggers the action |
| `SXR_NTH` | trigger on the n-th matching call (default `1`) |
| `SXR_TARGET` | the repository (or directory) the user acts in |
| `SXR_MARK` | marker path: the action fires once (`O_EXCL`); `commit` also writes `<mark>.sha` |
| `SXR_FILE` | `touch-file`: the work-tree file to overwrite; `stage-path`: the file to write and then `git add` |
| `SXR_PLANT` | `plant`: `os.pathsep`-separated absolute paths of empty regular files to create (a stale lock, or a work-tree file) |
| `SXR_LOG` | optional: append `<subcommand>\t<realpath>\t<before\|after>` per call |
| `SXR_GARBAGE_AFTER` | optional `<subcommand>`: a later call of that subcommand prints a non-object-id and exits 0 without running git (a malformed answer) |
| `SXR_HANG_AFTER` | optional `<subcommand>:<seconds>`: a later call of that subcommand sleeps first (a git that hangs after a stop) |

## Usage examples

The test writes the launcher, then sets the trigger:

```bash
# the launcher the test writes once
printf '#!/bin/sh\nexec %s -I %s "$@"\n' "$PY" "$SHIM" > "$SB/shim/git"
chmod +x "$SB/shim/git"

# a user makes a commit while the engine is about to fast-forward
SXR_GIT="$(command -v git)" \
SXR_ACTION=commit \
SXR_ON="merge@$WORK_ROOT" \
SXR_NTH=1 \
SXR_TARGET="$WORK_ROOT" \
SXR_MARK="$SB/mark" \
PATH="$SB/shim:$PATH" bash "$ENGINE" --apply --root "$WORK_ROOT"

# a user stages a file while the engine is staging a pin (index changes under it)
SXR_ACTION=stage-path SXR_FILE=some.txt SXR_ON="add@$WORK_ROOT" …

# plant a stale lock before a write starts
SXR_ACTION=plant SXR_PLANT="$WORK_ROOT/.git/index.lock" SXR_ON="merge@$WORK_ROOT" …

# a git that answers garbage after the action fired
SXR_ACTION=commit SXR_GARBAGE_AFTER=rev-parse …

# a git that hangs after a stop, so the engine's own timeout must kill it
SXR_ACTION=commit SXR_HANG_AFTER=rev-parse:30 …
```

## Exit codes

The shim does not define its own exit vocabulary — it `exec`s the real git:

| Path | Exit |
| --- | --- |
| normal | whatever the real git returns (`os.execv`) |
| `SXR_GARBAGE_AFTER` fires | `0`, after printing a non-object-id line |
| triggering call did not match | falls through to the real git |

A shim-level failure (a broken `SXR_ACTION` body) surfaces as a Python exception, which is a test failure — the
shim does not swallow errors.

## Edge cases

- **Neither `SXR_ACTION` nor `SXR_ON` set** — the shim is inert and just runs the real git.
- **The action fires at most once** per `SXR_MARK` (an `O_EXCL` create); a second matching call finds the mark and
  skips. The n-th-call counter is a separate file, `<mark>.count`.
- **`SXR_NTH` greater than the number of matching calls** — the action never fires, which is a legitimate
  "this race did not happen" outcome rather than an error.
- **`sigterm-parent` verifies before signalling**: it reads `/proc/<ppid>/cmdline` and only sends `SIGTERM` when
  `ppid > 1` **and** the command line contains `sync_all_upstreams.py`. It signals **one pid, never a group**
  (§11.4.263). It then sleeps 1 s so the engine's handler has run, and records the pid in `<mark>.signalled`.
- **`SXR_LOG` is written with `O_APPEND`** and records `before`/`after` relative to the mark, so a test can see
  which calls the engine *started after* the action fired.
- **`GIT_SSH*` and `SXR_*` are stripped** from the environment handed to the real git, so the shim's own settings
  do not leak into the child.

## Internal behaviour

1. Pops repository-locating `GIT_*` variables from `os.environ` (defensive repeat).
2. `target_of(argv)` scans the argument vector: it skips `-C <dir>` (recording the directory) and `-c <k=v>`,
   skips other `-`-prefixed options, and takes the first remaining word as the subcommand.
3. Optionally appends a `SXR_LOG` line for this call, labelled `before` or `after` depending on whether the mark
   already exists.
4. Applies `SXR_HANG_AFTER` (sleep) and `SXR_GARBAGE_AFTER` (print garbage, `_exit(0)`) when their subcommand
   matches **and** the action has already fired.
5. If `SXR_ON` matches this call's `<subcommand>@<realpath(dir)>`, increments the `<mark>.count` file and, when
   the count equals `SXR_NTH`, claims the mark with `O_EXCL` and runs `act(action, SXR_TARGET, mark)`.
6. `act()` implements each action with the **real** git (`commit`, `switch-branch`, `checkout-branch`), a plain
   file write (`touch-file`, `stage-path`), `os.open(..., O_EXCL|O_NOFOLLOW)` (`plant`), `os.chmod 0o500`
   (`chmod-out`), or the guarded `SIGTERM` (`sigterm-parent`).
7. Finally `os.execv(REAL, [REAL] + argv)` — the real git runs with the argument vector unchanged.

## Related scripts

- `scripts/sync/robustness_checks.py` — the suite that installs this shim and asserts on the outcome.
- `scripts/sync/inproc_driver.py` — the complementary in-process fault injector (faults no external program can
  hit in time).
- `scripts/sync/sync_all_upstreams.sh` / `.py` — the engine whose races are being exercised.
- `tests/sync/test_robustness.sh` — the shell entry point.

## Last verified

2026-12-04 — `python3 -m py_compile scripts/sync/race_git_shim.py` → exit 0.

Inert behaviour a reader can repeat (no `SXR_*` set, so it simply forwards to git):

```bash
SXR_GIT="$(command -v git)" python3 -I scripts/sync/race_git_shim.py --version; echo "rc=$?"
```

Expected: git's version line (the real binary's output) and `rc=0` — proving the shim forwards unchanged.
