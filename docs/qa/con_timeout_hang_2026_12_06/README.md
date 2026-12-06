# A `timeout 90` wrapper that ran 14,295 seconds (3h 58m)

Measured 2026-12-06 on the v74 working tree. Discovered while diagnosing load average 41.76 on a
16-core host, after three subagents timed out at the 30-minute wall.

## Evidence (captured before the kill)

    pid=3317585 up=14295 s  timeout 90 bash scripts/gates/cm_submodule_pin_not_downgraded_mutation_test.sh
    pid=3317586 up=14295 s cpu=98.4  bash scripts/gates/cm_submodule_pin_not_downgraded_mutation_test.sh

Both `timeout` and its child were alive. The inner bash sat in state `R (running)` at ~98% CPU.

## Why SIGTERM should have worked

    SigIgn: 0000000000000004   -> bit 2  = SIGINT ignored (normal for a background child)
    SigBlk: 0000000000010002   -> bits 1 and 17 = SIGHUP, SIGCHLD blocked
    State:  R (running)

SIGTERM is signal 15, bit 14 (0x4000). It is NEITHER ignored NOR blocked. `timeout` sends
SIGTERM at 90s by default. So the child had every opportunity to die and did not.

The script's only trap is `trap 'rm -rf "${tmp:?}"' EXIT` (line 69). An EXIT trap runs when bash
dies from SIGTERM, but the trap does not *prevent* the death. It can only delay the exit by the
duration of `rm -rf`. Four hours of CPU-bound spinning is not `rm -rf` of a mktemp tree.

## What this means

`timeout 90` is a BLUFF GATE on this test. It reports a 90-second budget and enforces nothing.
The test ran 95x its declared budget while holding a full core, which:
  - kept host load at 41.76 on 16 cores, degrading every concurrent agent,
  - contributed to three subagent 30-minute timeouts that lost their work,
  - and would have silently consumed a CI runner indefinitely.

This is the §11.4.232(C) hung-long-op class: alive-but-not-advancing read as "still running".

## Not yet root-caused

The killing is done; the CAUSE is not established. Candidates, in order of how they would be
proven, not guessed:
  1. The body has a loop with no terminating condition that `timeout` cannot interrupt because
     bash defers trap processing while executing a builtin in a tight loop.
  2. `timeout` sent SIGTERM to a process group member that was not the actual worker.
  3. A subshell re-exec loop kept respawning work after each TERM.

Each is testable. None is claimed here. This file records the OBSERVATION only.

## After the kill

    kill -TERM 3317586 ; sleep 3 -> survived
    kill -KILL 3317586 3317585 -> gone
    load average: 41.76 -> 31.75

## Required before this item can close

- A reproduction that hangs within the declared budget.
- Root cause proven by a decisive experiment (§11.4.102).
- `timeout` replaced or supplemented by a mechanism that provably kills (process-group kill,
  `timeout --kill-after`, or a progress-proven watchdog per §11.4.232(C)(7)).
- A guard that FAILS if a future test again exceeds its declared budget.
