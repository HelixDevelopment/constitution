# sc006_agent_worker.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:15:00Z |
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

`sc006_agent_worker.sh` is a **private helper process** for `sc006_exercise.sh`: it is the body of one
simulated agent, spawned as a real, independent OS process via `bash <this file> ... &` — never a Task-tool
Agent dispatch.

It exists because the SC-006 oracle names things only observable against a **real PID**: "process table",
"process kill", `kill -9`, `kill -0`, `ps -p`, `wait`. A nested Task-tool subagent in this harness has no such
PID (T124 documented that a dispatched subagent cannot `TaskStop` a task it spawned), so the exercise cannot be
run against dispatches. This file is the PID.

It is not a general-purpose tool. It lives beside its one caller for the same reason `heartbeat.sh` and
`completion_probe.sh` do — small single-purpose siblings invoked by subprocess, never re-implemented inline.

Plan T-B09 / task T138 (SpecKit-004 US5).

## Prerequisites

- `bash`. Spawned by `sc006_exercise.sh` only.

## Usage examples

```bash
# as the exercise spawns it: one worker per fixture agent, each with a unique key
bash scripts/fastcycle/orchestration/sc006_agent_worker.sh \
  --key agent-3 --marker-dir /tmp/run/markers &
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The agent's lifecycle completed and its marker file was written. |
| non-zero | Killed mid-work (the intended `SIGKILL` case), or a usage error. |

A worker killed mid-work exits by signal, so its status is `128 + N` (typically `137` for `KILL`) — the exercise
reads "died of `SIGKILL`" as the expected outcome for the two agents it kills, not as an infrastructure failure.

## Internal behaviour

- **Each invocation carries its own unique `--key <k>` argv pair**, which is the entire point: the exercise
  records that key as the `--pid-cmdline-pattern` for the agent it means to crash-kill, so
  `agent_registry_writer.sh --reap`'s cmdline cross-check has a **genuine identity to verify**. This is the
  §11.4.196(D)/§12.12 rule — never a bare `pgrep` substring match, which would match the exercise's own shell or
  another worker whose prompt merely quotes the pattern.
- **Marker files are the primary oracle**, written at lifecycle milestones; the process table is the secondary
  oracle. The registry is explicitly *not* an oracle for this exercise, which is what makes it a test of the
  registry rather than a test of itself.
- A worker does not read or write the registry; it only does work and drops markers.

## Edge cases

- **A worker whose `--key` is duplicated** makes the cmdline pattern ambiguous, which would defeat the killer's
  identity check — the exercise must generate unique keys.
- **A worker killed before its first marker** leaves no marker; that absence is expected for killed agents and
  must be distinguished from "never started" by the process-table evidence.
- **A worker outliving the exercise** is a leak; the exercise owns reaping it.

## Related scripts

- `sc006_exercise.sh` — the only caller and the owner of the oracle.
- `scripts/hooks/agent_registry_writer.sh` — the registry writer whose `--reap` cross-checks this worker's
  cmdline.
- `heartbeat.sh`, `completion_probe.sh` — the sibling single-purpose helpers this file follows.
