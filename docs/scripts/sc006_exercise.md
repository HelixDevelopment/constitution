# sc006_exercise.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:17:00Z |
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

`sc006_exercise.sh` runs the SC-006 exercise: launch ≥ 6 agents on fixture items, kill ≥ 2 mid-work (one by a
simulated cap signal, one by a real process kill), let the rest complete, and check the outcome against
**marker files plus the process table — never the registry**. It must produce zero manual edits and zero
phantom owed entries, and it runs twice.

That oracle choice is the whole design. Using the registry to verify the registry would make the exercise a
tautology; markers and PIDs are independent of it, so a registry that invents a completion is caught.

Plan T-B09; task T138 (SpecKit-004 US5).

## Prerequisites

- `bash`, `ps`, `kill`, and a fixture item set.
- Exclusive use of the dispatcher — this exercise runs serially with respect to other dispatcher users.

## Usage examples

```bash
bash scripts/fastcycle/orchestration/sc006_exercise.sh --fixtures fixtures/ --workdir run1/
bash scripts/fastcycle/orchestration/sc006_exercise.sh --fixtures fixtures/ --workdir run2/
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The exercise passed: expected kills occurred, expected completions occurred, zero phantom owed entries, zero manual edits needed. |
| non-zero | A divergence between the oracles (markers/PIDs) and the expected lifecycle. |

Read the exit as a statement about the *dispatcher's* correctness, not about the fixture items: a failing run
means some agent's lifecycle was mis-recorded, which is exactly the defect class the exercise hunts.

## Internal behaviour

- **"Agents" are real background OS processes**, not Task-tool dispatches — `sc006_agent_worker.sh` spawned via
  `bash <worker> ... &`. The task's own oracle language ("process table", "process kill", "simulated cap
  signal") names things only observable against a real PID. That interpretation is deliberate and stated in the
  script's own header.
- **Two distinct kill mechanisms are exercised**: a simulated cap signal (the tool is told the agent hit a limit)
  and a real `kill -9`. They are different code paths in the dispatcher, and an exercise that only did one would
  leave the other unproven.
- **Each worker carries a unique `--key`** so the killer's cmdline identity check has a genuine target
  (§11.4.196(D)/§12.12 — never a bare `pgrep` substring).
- **Running it twice is part of the requirement**, so a result that depends on leftover state from run 1 fails.

## Edge cases

- **A kill that lands after the worker already finished** is a race the exercise must detect; the marker proves
  completion and the kill then proves nothing.
- **Fewer than 6 agents** is not a passing exercise even if every launched agent behaved.
- **A run with zero phantom owed entries but a missing completion** still fails: the oracles are compared to the
  expected lifecycle, not to each other only.
- **Ports/locks held by another dispatcher user** must be avoided by the exercise's exclusive-use requirement;
  it is not safe to run concurrently with another exercise.

## Related scripts

- `sc006_agent_worker.sh` — the process body each simulated agent runs.
- `scripts/hooks/agent_registry_writer.sh` — the registry under test (never the oracle).
- `limit_class.py` — classifies the cap-signal kill that one of the two kills simulates.
