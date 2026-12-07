# test_user_bus_env.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [API surface](#api-surface)
  - [Exit codes](#exit-codes)
  - [Cases](#cases)
- [Sharp edges — these look like bugs and are not](#sharp-edges-these-look-like-bugs-and-are-not)
  - [Known gap (reported, not worked around)](#known-gap-reported-not-worked-around)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

**This is a test harness. It is executed, never `source`d.** Mode `rw-rw-r--`.

`scripts/lib/test_user_bus_env.sh` is the test suite for `scripts/lib/user_bus_env.sh`, the helper
that finds the caller's own `systemd --user` bus. That helper exists because a clean environment
(`env -i`, a full-suite runner, cron) carries no `XDG_RUNTIME_DIR`, or one pointing somewhere with no
bus, and then `systemctl --user` and `systemd-run --user` are blind although the user manager runs.

The suite builds runtime directories in a temp tree with a **real AF_UNIX socket** (made by
`python3`) or a symlink named `bus` to a socket owned by another user, and calls the helper in a child
`sh` with a controlled environment. Nothing is mocked: the socket the helper stats is a real socket.

## Prerequisites

- `sh` (POSIX), `python3`, `mktemp`.
- `scripts/lib/user_bus_env.sh` next to this file, or a path to another copy passed as `$1`.
- **`python3` is mandatory** — it creates the real AF_UNIX socket. The suite exits 2 without it.

## Usage examples

```bash
# test the library next to this script
sh scripts/lib/test_user_bus_env.sh
# → RESULT: pass=9 fail=0 skip=0, exit 0

# RED proof: run the same cases against another copy of the helper
sh scripts/lib/test_user_bus_env.sh /path/to/other/user_bus_env.sh

# what a gate does — use the exit status
sh scripts/lib/test_user_bus_env.sh >/dev/null 2>&1; echo "rc=$?"    # → rc=0
```

## API surface

| Argument | Required | Meaning |
| --- | --- | --- |
| `$1` | no | Path to the helper under test. Defaults to `$HERE/user_bus_env.sh`. A missing file is a setup error (exit 2). |

No flags are parsed; anything after `$1` is ignored.

### Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Every case passed (`fail=0`). A `SKIP` does **not** affect the exit status. |
| 1 | At least one case failed. |
| 2 | **Setup error** — helper not found, `python3` not on `PATH`, or `mktemp` could not make the workspace. |

### Cases

| Case | What it proves | Expected |
| --- | --- | --- |
| `U1_inherited` | `XDG_RUNTIME_DIR` already holds a bus owned by us | `0 inherited` |
| `U2_derived_unset` | `XDG_RUNTIME_DIR` unset, the standard dir holds an owned bus | `0 derived` |
| `U3_derived_over_busless_xdg` | `XDG_RUNTIME_DIR` points at a dir with **no** bus, the standard dir holds one | `0 derived` |
| `U4_absent` / `U4b_absent_unset` | no bus anywhere | `1 absent`, `XDG_RUNTIME_DIR` unchanged |
| `U5_foreign_xdg` / `U5b_foreign_std` | the only bus is not owned by the caller | `2 foreign` |
| `U5c_owned_std_beats_foreign_xdg` | an owned standard-dir bus outranks a foreign `XDG` one | `0 derived` |
| `U6_regular_file_is_not_a_bus` | a regular file named `bus` is not a bus | `1 absent` |

## Sharp edges — these look like bugs and are not

- **`SKIP` is not a pass, and it does not fail the run.** `U5` needs a socket owned by *another* user
  on the host. When the host has none, the case is reported as
  `SKIP U5: no socket owned by another user on this host reason=topology_unsupported` and `skip=1`.
  The suite still exits **0**. So `RESULT: pass=9 fail=0 skip=0` and `pass=8 fail=0 skip=1` are both
  green — but only the first actually exercised the `foreign` branch. **Read the `skip=` count**; a
  green run with a skip has not tested that branch.
- **The suite runs the helper under `env -i`.** Each probe is
  `env -i PATH=/usr/bin:/bin UB_STD_RUNTIME_DIR=<dir> sh -c '. "$1"; ub_user_bus_env; …'`, so the
  host's real `XDG_RUNTIME_DIR` cannot leak in and make a case pass for the wrong reason. This also
  means the helper must be **self-contained** — anything it expects from the ambient environment will
  be absent here, which is the point.
- **`UB_STD_RUNTIME_DIR` is the helper's own test hook**, overriding the standard
  `/run/user/<uid>` so the "derived" branch can be exercised without root. It is not a production
  setting; do not set it in a real caller.
- **A symlink named `bus` pointing at a root-owned socket is used to fake a foreign bus.** The helper
  uses `test -S` (is a socket) and `test -O` (owned by me) — the symlink resolves to a real socket
  whose owner is not the caller, so the `foreign` branch is reached without needing a second login.
- **Exit 2 means the environment is wrong, not that the helper is broken.** Missing `python3` is the
  common cause in a minimal container.

### Known gap (reported, not worked around)

- **No in-source documentation block.** §11.4.18 requires the
  `Purpose / Usage / Inputs / Outputs / Side-effects / Dependencies / Cross-references` banner set;
  this file carries a descriptive header without the mandated field banners, so
  `CM-SCRIPT-DOCS-RATCHET` counts it in `missing_insource`.

## Internal behaviour

- **The socket is created by a throwaway `python3 -I` process** that binds an `AF_UNIX` socket at
  `<dir>/bus` and exits. `-I` (isolated) keeps `PYTHON*` environment variables and the user site from
  affecting the creation. Because the creating process exits, nothing is listening — but `test -S`
  only asks whether the path *is* a socket, which is exactly the question the helper asks.
- **Each case runs in a child `sh`, not a subshell.** That is what lets the case control
  `XDG_RUNTIME_DIR` (and whether it is exported at all) without the parent's value leaking back, and
  what makes `0` / `1` / `2` genuinely observable as a process exit status.
- **The probe prints `"<rc> <UB_SOURCE> <xdg>"` and the whole string is compared** against an exact
  expectation. This is why a case can assert not only the verdict but that `XDG_RUNTIME_DIR` was left
  untouched on the failing branches — a helper that helpfully "fixes" `XDG_RUNTIME_DIR` on the absent
  path would fail here.
- **Cleanup goes through `safe_rm_rf`** from the sibling library, sourced inside a `bash -c` with the
  path as an argument, so the suite does not re-implement deletion and does not inherit a `safe_rm_rf`
  from the caller's shell.

## Related scripts

- `scripts/lib/user_bus_env.sh` — the library under test.
- `scripts/lib/safe_rm.sh` — used by this suite's own cleanup.
- `scripts/lib/test_tmp_run_dir.sh` — sibling suite, the other lib-under-test pattern.
- `scripts/lib/test_safe_rm.sh` — sibling suite with no lib-under-test knob.
- Gate: `CM-SCRIPT-DOCS-RATCHET` polices the documentation debt on this file.

## Last verified

2026-12-05 — on `fc992286`:

- `sh scripts/lib/test_user_bus_env.sh` → `RESULT: pass=9 fail=0 skip=0`, exit **0**, 1.06s.
- All nine lines matched their expectations, including `U5c_owned_std_beats_foreign_xdg → 0 derived`.
