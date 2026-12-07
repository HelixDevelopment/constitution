# inproc_driver.py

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

A **test-only** driver for `tests/sync/test_robustness.sh`. **It is never used by the engine.**

It loads the **real** engine module (`scripts/sync/sync_all_upstreams.py`, or a mutated copy next to
`$SX_ENGINE`), applies **one** named fault at a point no external program can reach in time — the microseconds
between two statements inside the engine — then runs the engine's own `main()` against real git repositories.

Each fault is a test double for the **environment** (a signal, the clock, the kernel), **never for git and never
for the engine's logic**. Every git call still reaches the real binary.

It exists because several engine guarantees are about *interleavings*: "a stop signal arriving immediately after
a write's marker is created", "the run deadline expiring at exactly that point", "the kernel refusing to spawn
the write's git process". A shell test cannot reliably hit those windows; a `PATH` shim cannot get inside them.
Loading the module and replacing one function can.

## Prerequisites

- `python3` (3.8+; shebang `#!/usr/bin/python3 -I`), the real `git` binary.
- The engine module must be importable by file path (`importlib.util.spec_from_file_location`), so pass the
  **`.py`** file, not the `.sh` wrapper.
- Real git repositories set up by the caller (typically `robustness_checks.py`'s sandbox).

## Usage examples

```bash
# no fault: a control run with the spawn audit
python3 -I scripts/sync/inproc_driver.py \
  scripts/sync/sync_all_upstreams.py none --check --root "$ROOT"

# the stop signal lands right after a write's marker is written
python3 -I scripts/sync/inproc_driver.py \
  scripts/sync/sync_all_upstreams.py stop-after-marker --apply --root "$ROOT" --out "$OUT"

# the kernel cannot start the write's git process
python3 -I scripts/sync/inproc_driver.py \
  scripts/sync/sync_all_upstreams.py spawn-fails-write --apply --root "$ROOT"

# a FOREIGN write-in-progress marker is planted in a git dir right before that write asks for its marker
python3 -I scripts/sync/inproc_driver.py \
  scripts/sync/sync_all_upstreams.py plant-ff --apply --root "$ROOT"
```

The full fault vocabulary is documented in the file's own docstring and includes, grouped by the review round
that introduced it:

- **Stop / deadline placement:** `stop-after-marker`, `deadline-after-marker`, `stop-before-marker`,
  `deadline-before-marker`, `hardstop-after-stage-marker`, `hardstop-before-stage-marker`,
  `hardstop-after-pre-index`, `stop-at-pin-checkout`.
- **Spawn failure:** `spawn-fails-write`.
- **Lock failures:** `flock-error-root`, `flock-error-repo`, `flock-held-repo` (the last is a control: the lock
  really is held).
- **Killed write / marker state machine:** `kill-first-add`, `kill-first-add-then-wipe`,
  `plant-<site>`, `race-<site>`, `swap-<site>`, `plant-pinparent`, `lock-pinparent`,
  `lock-parent-at-pin-checkout`, `vanish-<site>`.
- **Concurrent git holding a lock:** `lockspawn:<lock>:<site>` and `lockspawn:<lock>:<site>:wt`.
- **Control:** `none`.

`<site>` is one of `ff`, `pin`, `follow`, `stage` (fast-forward, advance-pin, follow-pin, stage-pin).

## Exit codes

It prints **one** line on stdout:

```json
DRIVER {"rc": <exit status>, "markers": [<op of every write_marker call>], "spawns": [...]}
```

| Exit | Meaning |
| --- | --- |
| `0` | the driver ran the engine and reported its status in `rc` (the engine's own exit code is in the JSON, **not** the driver's exit code) |
| non-zero | the driver itself failed (an unimportable module, an unknown fault, a broken sandbox) |

This distinction is deliberate and is the same discipline the engine applies: the driver's exit status says
"the harness worked", the `rc` field says "what the engine decided". A test must read `rc`, not `$?`.

`markers` records the operation name of every `write_marker` call the run made; `spawns` records every write git
the driver saw start together with what that write's git-dir marker held at that moment. `fired` names the site
that actually fired, when one did.

## Edge cases

- **The engine module has no `begin_write`** — `BEGIN` is false, which is how the round-7 engine (used as a
  control needle) is detected, and the marker-state-machine faults are then inapplicable rather than silently
  no-ops.
- **A fault name that never fires** (the engine took a different branch) is reported via `fired` being absent,
  so a test can distinguish "the fault fired and the engine coped" from "the fault never fired".
- **`plant-*` on a git dir that is not writable** — the fault cannot be planted; the run reports what it actually
  did rather than pretending.
- **A mutated engine copy** is selected simply by passing a different path as the first argument, which is how
  reviewer-authored mutants are exercised.
- **`kill-first-add-then-wipe`** removes the parent's marker *and* `index.lock` before the next advance-pin, so
  only the run's own in-memory state remembers the killed write — the case a filesystem-only check would miss.

## Internal behaviour

1. Pops repository-locating `GIT_*` variables from `os.environ`.
2. Defines `WRITES = ("merge", "checkout", "add")` and the `SITES` map (`ff`, `pin`, `follow`, `stage`).
3. Defines a `Proxy` class that delegates every attribute to the real module except the ones explicitly
   overridden — the mechanism by which exactly one function is replaced and everything else stays real.
4. Loads the engine with `importlib.util.spec_from_file_location`, wraps `write_marker` (and, when present,
   `begin_write`) so every call is recorded, and installs the requested fault at the requested site.
5. Calls the engine's own `main()` with the remaining arguments — the real code path, real git, real locks.
6. Prints the single `DRIVER {…}` JSON line and exits.

## Related scripts

- `scripts/sync/robustness_checks.py` — the suite that invokes this driver and parses its `DRIVER` line.
- `scripts/sync/race_git_shim.py` — the complementary *external* shim (a user acting mid-run), for races that do
  not need to be inside the engine.
- `scripts/sync/sync_all_upstreams.py` — the engine under test.
- `tests/sync/test_robustness.sh` — the shell entry point.

## Last verified

2026-12-04 — `python3 -m py_compile scripts/sync/inproc_driver.py` → exit 0.

Usage check a reader can repeat (fails fast on missing arguments rather than running anything):

```bash
python3 -I scripts/sync/inproc_driver.py 2>&1 | head -3; echo "rc=$?"
```

Expected: a `Traceback`/`IndexError` naming `argv[0]` because no arguments were given — i.e. the driver refuses
to run without an engine path and a fault. `rc` is non-zero.
