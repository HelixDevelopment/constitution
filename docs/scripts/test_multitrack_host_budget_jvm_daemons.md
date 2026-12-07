# test_multitrack_host_budget_jvm_daemons.sh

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
- [What each mode proves](#what-each-mode-proves)
- [The honest boundary you must not "fix"](#the-honest-boundary-you-must-not-fix)
- [Exit codes and evidence](#exit-codes-and-evidence)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.115 / §11.4.50 / §11.4.135 / §11.4.74
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_host_budget_jvm_daemons.sh`

## Overview

A permanent regression guard for the **JVM-daemon tokens** in
[`multitrack_host_budget.sh`](multitrack_host_budget.md)'s
`MT_HOST_BUDGET_BUILD_PGREP_PATTERN` default. The four new tokens
(`gradle-launcher`, `ScalaCompileDaemon`, `GroovyCompileDaemon`,
`kotlin-compiler-embeddable`) were added, but the pre-existing test never
exercised any of them — it only proved the six older tokens fired. A GREEN suite
that never touches the new code is coverage theatre.

## Prerequisites

- POSIX `sh`, `git`, `date`, `mktemp`, `diff`, `sed`, `grep`.
- A fake `pgrep` PATH shim and a stub host-safety lib, mirroring the sibling
  `test_multitrack_host_budget.sh` house style. No real process is ever spawned
  and no real build ever runs.

## How to run

```text
RED_MODE=1 sh test_multitrack_host_budget_jvm_daemons.sh   # RED (the default)
RED_MODE=0 sh test_multitrack_host_budget_jvm_daemons.sh   # GREEN
```

## What each mode proves

- **RED (`1`)** — for each non-redundant token, sources the guard with the
  PRE-FIX pattern forced and simulates a live process whose cmdline contains only
  that token; asserts the guard wrongly ALLOWS. A RED-control on the same stub
  path with the current default must REFUSE, so the RED cannot pass blind.
- **GREEN (`0`)** — for all four tokens, proves the guard correctly REFUSES
  (rc=2, the build-guard cause in isolation); a negative control (no simulated
  process) proves the same pattern does not false-positive on an idle host.

## The honest boundary you must not "fix"

`gradle-launcher` is a strict substring superset of the pre-existing bare
`gradle` alternative, so a "RED: pattern misses gradle-launcher" scenario is
mathematically impossible to construct honestly. This file states that as FACT and
gives that token a GREEN-only detection proof. A contributor who invents a
contrived fixture to manufacture a RED there is producing the bluff the project
forbids.

## Exit codes and evidence

Exit `0` iff the FAIL count is 0. Both modes run their battery three times and
assert the normalised (PID-free) results are byte-identical (§11.4.50). Evidence
under `$EV/results.log` (override `MT_HBJVM_TEST_EVIDENCE_DIR`).

## Edge cases and failure modes

- After the vanished-PID liveness fix, the GREEN detection scenarios stub **both**
  `_mt_host_budget_pid_cmdline` and `_mt_host_budget_pid_alive` — a fake matched
  PID must now be a live, readable, non-excluded survivor. Reverting that to the
  old empty-cmdline REFUSE side effect would make the test assert the wrong
  mechanism.
- Never spawns a real process, never runs a real build, never touches a device.

## Related scripts

- [`multitrack_host_budget.sh`](multitrack_host_budget.md) — the guard under test.
- [`test_multitrack_host_budget_rb02_pgrep.sh`](test_multitrack_host_budget_rb02_pgrep.md)
  — the sibling that guards the carrier/vanished-PID footguns.

## Last verified

2026-12-04 — the RED/GREEN split, the `gradle-launcher` redundancy note and the
exit rule re-read from the working tree.
