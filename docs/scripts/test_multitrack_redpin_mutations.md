# test_multitrack_redpin_mutations.sh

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
- [The four legs per guarded test](#the-four-legs-per-guarded-test)
- [Exit codes](#exit-codes)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.115 / §11.4.224 / §11.4.292(E) / §11.4.289 / §1.1
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_redpin_mutations.sh`

## Overview

The **paired §1.1 mutations** for the five multitrack regression guards whose RED
artifact is PINNED to a pre-fix commit (the "redpin" class):

- `test_multitrack_orchestrator_reconcile.sh` (awk `exp` → `xp`)
- `test_multitrack_orchestrator_reconcile_rc.sh` (awk rc captured)
- `test_multitrack_sessions_argparse.sh` (missing-value guard)
- `test_multitrack_sessions_pid_status.sh` (no wrapper pid recorded)
- `test_multitrack_supervisor_wiring.sh` (supervisor snapshot wired)

A redpin guard can rot in a way ordinary mutation tests cannot see: if its pin
drifts to HEAD, or the pin is unreachable, the RED leg becomes vacuous. This suite
mutates the *guards themselves* to prove they still bite.

## Prerequisites

- `bash`, `git`, `python3`, `grep`, `cp`, `mktemp`, plus what the guarded tests
  need (`sh`, `gawk`, `timeout`).
- An RB-05 mock `claude` for two of the guards: `MT_TEST_MOCK_CLAUDE`, else
  `<outer project>/scripts/multitrack/rb05_fixtures/mock_claude.sh`.
- A scratch `git clone --shared` of this checkout, with the working-tree
  `scripts/multitrack/` copied over it so uncommitted edits are what get tested.

## How to run

```text
bash scripts/multitrack/test_multitrack_redpin_mutations.sh
```

Optional: `MT_TEST_MOCK_CLAUDE`, `TMPDIR`.

## The four legs per guarded test

| Leg | Mutation | Expected |
| --- | --- | --- |
| control | unmutated scratch tree | the guard exits 0 |
| fix | the fix removed by a BEHAVIOURAL mutation (fix-needle kept where the fix allows) | the guard exits non-zero (not 77) and prints a `FAIL: GREEN` line |
| pin | `RED_PIN` pointed back at HEAD (the redpin class itself) | the guard refuses, rc 94 "not the pre-fix artifact" |
| absent | `RED_PIN` names a commit the clone does not have (shallow-clone case) | the guard FAILs closed, rc 93 |

Plus a **carrier regression** for the two guards that pin the pre-RB-02
`multitrack_host_budget.sh`: with a carrier process alive whose cmdline contains a
build word and the stream-json shape, both polarities must exit 0; delete the
guard's `CARRIER_IMMUNE` block and the RED leg must go red — proving the verdict is
independent of the host's processes.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | every leg passed |
| `1` | any FAIL |
| `77` | at least one leg SKIPped (the last line names the reason, so a partial run is never judged a PASS) |

## Edge cases and failure modes

- **Missing mock ⇒ SKIP, not a false RED.** Without the RB-05 mock the two
  mock-driven guards report `reason=rb05_mock_absent`; the other three always run.
- **Evidence class is UNIT-CLASS** (§11.4.289): the mock `claude` is a test
  double, so a verdict here is gate/logic evidence, never proof that a real worker
  spawn works.
- The carrier is a `sleep` with a replaced `argv[0]`, started and killed by this
  suite only.
- The scratch clone is removed with `safe_rm_rf`; this checkout is never touched.

## Related scripts

- The five guarded tests listed above.
- [`multitrack_host_budget.sh`](multitrack_host_budget.md) — the pinned pre-RB-02
  sibling used by two guards.
- `docs/guides/shell_instrument_footguns.md` — the carrier/self-match class.

## Last verified

2026-12-04 — the five guarded tests, the four leg expectations and the exit codes
(including 93/94) re-read from the working tree.
