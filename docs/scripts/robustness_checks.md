# robustness_checks.py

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
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The **body of `tests/sync/test_robustness.sh`** — behavioural checks that drive the **real** sync engine through
its **real** invocation path against **real** git repositories in a throwaway sandbox.

It is not a unit test with mocks, and it is not a live-forge test either. Its evidence class, stated in its own
header, is **gate-logic / unit class (§11.4.289(C)(2))**: the real engine and the real `git` binary, against
`file://` and `127.0.0.1` repositories only — no network, no forge, nothing in `$HOME`. Consequently **nothing
here is evidence of forge behaviour** (ssh keys, rate limits, server-side refusals); that stays `UNCONFIRMED:`
and needs a live probe (see `scripts/forge/live_probe.sh`).

Some checks stand a small program in for a **hostile remote** or a **user**, and the header labels them per check
as "fixture":

- a `remote.<name>.uploadpack` program that writes long or hostile stderr, hangs, or prints an `Authorization`
  header;
- an `askpass` / `ext::` helper that records whether it was run at all;
- `scripts/sync/race_git_shim.py` — acts as a user *between* the engine's inspection and its write, then runs the
  real git;
- `scripts/sync/inproc_driver.py` — loads the real engine module and injects **one** environment fault at a point
  no external program can hit in time.

None of them replaces the engine or git; they only stand in for the environment.

## Prerequisites

- `python3` (3.8+, standard library only), `git`, `bash`.
- The engine at `$SX_ENGINE`, defaulting to `<repo>/scripts/sync/sync_all_upstreams.sh`. Overriding it is how the
  mutation-style checks run a deliberately altered engine.
- `scripts/lib/safe_rm.sh` for sandbox cleanup (via `safe_rm_rf`).
- A `$TMPDIR` with room for several small repositories.
- `resource`, `fcntl`, `http.server` availability (POSIX). This suite is Linux/POSIX-targeted.

## Usage examples

```bash
# the whole suite
python3 -I scripts/sync/robustness_checks.py

# list the check names without running anything
python3 -I scripts/sync/robustness_checks.py --list

# run a subset
python3 -I scripts/sync/robustness_checks.py --only stop-after-marker,flock-error-root

# point the checks at a mutated engine copy
SX_ENGINE=/tmp/mutated/sync_all_upstreams.sh python3 -I scripts/sync/robustness_checks.py --only none
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | every check passed |
| `1` | a check failed |
| `2` | the sandbox could not be built |

Each check prints one line — `ok  <name>` or `FAIL <name>  (<detail>)` — so the failing name is always visible
without reading a log.

## Edge cases

- **No network and no forge are used at all**; a check that needs a forge is out of scope by design, not skipped
  accidentally.
- **`file://` clones need `protocol.file.allow`**: the sandbox writes
  `[protocol "file"] allow = always` into a **private** gitconfig (`GIT_CONFIG_GLOBAL`), so the relaxation is
  scoped to the sandbox and cannot affect the developer's global git.
- **`GIT_CONFIG_NOSYSTEM=1`** prevents a system config from changing behaviour.
- **Deterministic fixtures**: `GIT_AUTHOR_DATE` / `GIT_COMMITTER_DATE` are pinned to `2026-01-01T00:00:00Z`, so
  commit-ids are reproducible run to run.
- **`GIT_CEILING_DIRECTORIES`** stops git discovery from escaping the sandbox into a real repository.
- **Hostile text (long lines, control characters, credential-shaped strings) is built in Python**, never in a
  shell heredoc — a shell-quoted payload is itself a command and a mis-quoted one can execute (§11.4.287(D)).
- **Signals are only sent to processes the test started**, or — for a leaked descendant — only after reading
  `/proc/<pid>/cmdline` and confirming it names the sandbox (§11.4.263).
- **Cleanup goes through `safe_rm_rf`** restricted to the sandbox, so a failed run cannot delete anything outside
  it.
- **A leaked child process** from a failed check is reported by name rather than being silently left running.

## Internal behaviour

1. Pops repository-locating `GIT_*` variables from `os.environ`, then resolves `HERE`, `REPO`, `ENGINE`
   (`$SX_ENGINE` or the default wrapper), `SHIM` (`race_git_shim.py`), the real `git` path and the interpreter.
2. Defines the assertion helper `ok(name, cond, detail)` and the `Box` sandbox class: `mkdtemp` under `$TMPDIR`,
   subdirectories `remotes/ seed/ work/ out/ shim/ cache/ bin/`, a private gitconfig, a filtered environment
   (drops `GIT_*`, `SXR_*`, `SSH_ASKPASS`), plus `git`, `bare`, `commit`, `add_sub`, `clone`, `shim` and
   `engine_argv` helpers built on the **real** git binary.
3. Builds bare "upstream" repositories, producer clones and working clones with real submodules via `file://`.
4. Installs a `git` shim on `PATH` that runs `race_git_shim.py` (which then runs the real git) when a check needs
   a user acting mid-run, and writes standalone fixture programs for the hostile-remote cases.
5. Runs the engine with a unique `--run-id` and `--out` per invocation, then asserts on the exit code, the JSON
   report, the TSV report, the recorded git-argument log, and the on-disk repository state.
6. For in-process faults, delegates to `inproc_driver.py`, which prints one `DRIVER {…}` line per run that the
   check parses.
7. Prints a pass/fail line per check and exits `0` / `1` (or `2` if the sandbox could not be built).

## Related scripts

- `scripts/sync/sync_all_upstreams.sh` / `.py` — the engine under test.
- `scripts/sync/inproc_driver.py` — in-process fault injection this suite delegates to.
- `scripts/sync/race_git_shim.py` — the "user acting mid-run" shim installed on `PATH`.
- `scripts/sync/fixture_lib.sh` — the shell-side equivalents of these fixtures, for the `tests/sync/*` suites.
- `scripts/lib/safe_rm.sh` — sandbox cleanup.
- `tests/sync/test_robustness.sh` — the shell entry point that runs this file.

## Last verified

2026-12-04 — `python3 -m py_compile scripts/sync/robustness_checks.py` → exit 0.

Cheap, non-destructive behaviour a reader can repeat (builds the sandbox, runs no check):

```bash
python3 -I scripts/sync/robustness_checks.py --list; echo "rc=$?"
```

Expected: the list of check names, one per line, and `rc=0`.

`UNCONFIRMED:` the full suite's duration and its current pass count were not measured while writing this guide —
run `python3 -I scripts/sync/robustness_checks.py` to obtain them.
