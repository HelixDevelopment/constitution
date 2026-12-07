# test_multitrack_persistent_launch_survives_session_teardown.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [How to run](#how-to-run)
- [The three tests](#the-three-tests)
- [How a session teardown is simulated without cron](#how-a-session-teardown-is-simulated-without-cron)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.115 / §11.4.201 / §11.4.6 / §11.4.3 / §1.1
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_persistent_launch_survives_session_teardown.sh`

## Overview

The RED/GREEN proof for
[`multitrack_persistent_launch.sh`](multitrack_persistent_launch.md): does a
daemon launched by that helper actually survive the teardown of the session that
launched it, where a plain `nohup ... & disown` does not?

## Prerequisites

- `bash`, `systemd-run` and `systemctl` (both `--user`), `date`, `tr`, `mktemp`,
  `sleep`, `kill`.
- A reachable systemd `--user` bus. Without one the whole suite SKIPs — see below.

## How to run

```text
test_multitrack_persistent_launch_survives_session_teardown.sh
```

No arguments, no environment inputs, no RED_MODE switch.

## The three tests

| Test | Proves |
| --- | --- |
| T1 (RED characterization) | the OLD `nohup ... & disown` pattern dies when its launching context's scope is torn down |
| T2 (GREEN) | `mt_persistent_launch` launched under the IDENTICAL teardown survives |
| T3 (§1.1 mutation) | a copy whose availability probe always reports "unavailable" (forcing the nohup fallback) reproduces T1's death under T2's exact scenario — so the systemd-scope mechanism, not timing, is what saves T2 |

## How a session teardown is simulated without cron

A throwaway `systemd-run --user --scope --unit=<X> --collect` stands in for the
transient session scope logind opens, and an explicit
`systemctl --user stop <X>.scope` stands in for logind closing that session
(which, with `KillUserProcesses=yes`, signals every process still resident in the
scope's cgroup). This is the identical cgroup-membership semantics, not an
approximation invented for the test.

## Edge cases and failure modes

- **`exit 77` with `reason=topology_unsupported` is an honest SKIP**, not a pass.
  Both the defect and the fix are systemd-specific by construction, so a
  non-systemd host genuinely cannot run this. A CI lane that reports 77 as GREEN
  is misreading it.
- Every launched process and transient unit is started and reaped by this script.
  It never touches `/mnt/trackN`, `crontab`, or a real ccr/supervisor process.
- Sourced functions and `systemd-run` wrappers cannot be composed by `timeout` and
  similar exec wrappers — if you extend this suite, keep the exec path plain.

## Related scripts

- [`multitrack_persistent_launch.sh`](multitrack_persistent_launch.md) — unit
  under test.
- `qa-results/multitrack/continue.sh` — the real cron-launched consumer this
  defends.

## Last verified

2026-12-04 — the three tests, the scope-simulation technique and the 77 SKIP
semantics re-read from the working tree.
