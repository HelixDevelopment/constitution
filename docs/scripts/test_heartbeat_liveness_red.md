# test_heartbeat_liveness_red.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

T124 RED test (SpecKit-004 "fast-dev-cycles", User Story 5 / Phase B) for T132's
**heartbeat-with-monotonically-advancing-progress-offset** liveness mechanism.

`tasks.md` T124's own line: *"RED test ... (a killed agent stays in-flight indefinitely today; golden: a
slow-but-alive agent with an advancing offset is never marked dead)"*; `plan.md` T-B03.

**This tool has no contract.** `$FC/orchestration/heartbeat.sh` is on `contracts/common-conventions.md`'s own
**"no contract in this directory (open gap)"** list, so this test binds directly to `plan.md` T-B03's task text,
`data-model.md` §9.1's `suspected-dead` state, and constitution §11.4.232(C) — exactly as that document instructs for
every tool it does not cover.

`plan.md` T-B03: *"long-running agents and long ops emit a heartbeat with a monotonically advancing progress offset
(§11.4.232(C)); stale-lock reaping reads holder liveness and heartbeat, and logs wait duration ... Protecting tests:
RED: a killed agent stays `in-flight` indefinitely; golden: a slow-but-alive agent (heartbeat advancing) is never
marked dead; paired mutation: **treat heartbeat presence (not advance) as liveness** → the golden fails."*

## Prerequisites

- `bash`, `python3`.
- A usable `TMPDIR` (`mktemp -d`, else `exit 2`).
- Real child processes (the fixtures spawn agents and kill them).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_heartbeat_liveness_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held; `SUMMARY pass=N fail=0 total=T`. |
| `1` | At least one check failed (`[ "$FAIL" -eq 0 ]`). |
| `2` | The temp directory could not be created (`TMPDIR` unusable). |
| `130` / `143` | Interrupted: `trap 'reap_children; rm -rf "$TMP"; exit 130' INT` / `... exit 143 ... TERM`. |

`2` is used for the temp-dir failure only — C-001 row 2 (config) by coincidence rather than by intent; there is no
usage-error path. **There is no `4`/BLIND**: the file cannot report "no honest verdict" as its own status.

The traps call `reap_children` **before** deleting the temp dir — a small detail with a real reason: the fixtures
spawn real agents, and a trap that removed the directory first would leave those agents running against a missing
cwd.

## Internal behaviour

- **The RED assertion** is that a killed agent **stays `in-flight` indefinitely** today — i.e. the mechanism's absence
  is *measured*, not assumed. Like the other RED baselines in this tree, that clause flips by design when T132 lands.
- **The golden clause** is the discriminating one: a **slow-but-alive** agent whose progress offset **advances** must
  **never** be marked dead. "Slow" is the deliberate stress — a threshold-based liveness check that only looks at
  wall-clock silence fails it.
- **The paired mutation is named in `plan.md` itself**: *treat heartbeat **presence** (not **advance**) as
  liveness*. That mutation is the whole design pressure — presence is trivially satisfied by a stuck agent writing a
  constant value, so presence-as-liveness reintroduces the false-positive death marking the mechanism exists to
  prevent. It is also the §11.4.232(C) rule: a flat heartbeat is not progress.
- The mechanism is bound to a **constitution anchor** (§11.4.232(C)) rather than to a contract file, because no
  contract exists — the file states that explicitly so a reader does not go looking for one.

## Edge cases

- The `suspected-dead` state and the `in-flight` state are **different**, and the golden clause is about *not*
  transitioning from one to the other on a slow-but-alive agent. A test that merely asserted the state is `in-flight`
  after N seconds would pass with a threshold check that ignored the offset — the advance clause is what distinguishes
  them.
- Timing-based liveness is host-load sensitive: on a heavily loaded host, a "slow-but-alive" fixture may fail to
  advance its offset within the test's window and be marked dead **correctly**, which would read as a suite failure.
- The killed-agent clause depends on the kill actually landing before the observation; a race here makes the RED
  assertion pass for the wrong reason.
- `source: contracts/common-conventions.md` lists this tool as an **open gap** — so there is no wire format to assert
  against, and the fixture's record shape is this file's own choice. If T132 chooses a different shape, the fixtures
  need updating rather than the tool.
- `UNCONFIRMED:` whether the offset is compared as a monotonic counter or as a byte/file position; `plan.md` says
  "progress offset" without fixing units.

## Related scripts

- `scripts/fastcycle/orchestration/heartbeat.sh` — the tool this RED baseline targets (T132's deliverable).
- `scripts/fastcycle/tests/lib/host_guard.sh` — the sibling mechanism used by the foundational mutation sweep, which
  also reads holder liveness.
- `scripts/fastcycle/tests/test_foundational_mutations.sh` — `kill_tree` / `descendants`, the process-tree side of the
  same liveness problem.
- `contracts/common-conventions.md` — the open-gap list naming `heartbeat.sh`.
