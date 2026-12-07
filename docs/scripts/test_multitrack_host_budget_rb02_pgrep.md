# test_multitrack_host_budget_rb02_pgrep.sh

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
- [Two evidence layers, both required for GREEN](#two-evidence-layers-both-required-for-green)
- [What RED vs GREEN prove](#what-red-vs-green-prove)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.201 / §11.4.196(D) / §11.4.180 / §12.12 / §1.1
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_host_budget_rb02_pgrep.sh`

## Overview

Proves the two related fixes in
[`multitrack_host_budget.sh`](multitrack_host_budget.md)'s build detection:

- **pattern-CARRIER immunity** — a process that merely *mentions* a build token
  (a `claude` worker whose prompt quotes the pgrep pattern, the multitrack engine
  itself, the guard's own process) must not count as a heavy build;
- **vanished-PID liveness** — a matched PID that has already died (the
  `pgrep -f` → `/proc` read race) must not count either, while a LIVE process
  with an unreadable cmdline still conservatively REFUSES.

The forensic origin: on a host with ZERO real builds, the guard refused every
worker spawn because `pgrep -f` substring-matched a live worker whose prompt
contained the pattern.

## Prerequisites

- POSIX `sh`, `bash`, `date`, `mktemp`, `sed`, `diff`, `tr`, `grep`, `sleep`.
- Two stubbed seams (`_mt_host_budget_pid_cmdline`, `_mt_host_budget_pid_alive`)
  plus a fake `pgrep` PATH shim for the hermetic layer.

## How to run

```text
RED_MODE=1 sh test_multitrack_host_budget_rb02_pgrep.sh   # RED (the default)
RED_MODE=0 sh test_multitrack_host_budget_rb02_pgrep.sh   # GREEN
```

## Two evidence layers, both required for GREEN

- **Deterministic hermetic layer** — a fake `pgrep` returns a controlled PID set
  and the cmdline seam returns a controlled cmdline per PID. No real process, no
  spawn-timing flake. Runs the whole battery three times, normalised results
  byte-identical.
- **Real-`/proc` E2E layer** — spawns bounded `sleep` decoys via `exec -a` with a
  controlled `argv[0]`, each writing its own pidfile so the harness never runs
  `pgrep -f`/`pkill -f` on a marker that would self-match (the very footgun under
  test). Best-effort: an unobservable decoy SKIPs-with-reason, never fake-passes.

## What RED vs GREEN prove

- **RED (`1`)** — runs the carrier scenario against a copy whose strict-filter
  constant is flipped off (naive `pgrep`) and asserts it WRONGLY REFUSES; and runs
  the vanished-PID scenario against a copy whose liveness gate is flipped off and
  asserts it WRONGLY REFUSES. A RED that does not reproduce is a FAIL.
- **GREEN (`0`)** — asserts every scenario's correct verdict on the real guard
  (including unreadable+LIVE ⇒ REFUSE and unreadable+VANISHED ⇒ ALLOW) and re-runs
  both §1.1 mutation self-checks.

## Edge cases and failure modes

- **The two directions are not symmetrical.** An unreadable cmdline on a LIVE PID
  must REFUSE (safe, reversible); the same on a VANISHED PID must ALLOW. Collapsing
  both to one branch re-creates one of the two original bugs.
- Exit `0` iff FAIL is 0; SKIP does not fail the run.
- Evidence under `qa-results/multitrack/rb02_pgrep_test_<UTC>/`.

## Related scripts

- [`multitrack_host_budget.sh`](multitrack_host_budget.md) — the guard under test.
- [`test_multitrack_host_budget_jvm_daemons.sh`](test_multitrack_host_budget_jvm_daemons.md)
  — the detection-coverage sibling.

## Last verified

2026-12-04 — the two proven fixes, both layers and the RED/GREEN split re-read
from the working tree.
