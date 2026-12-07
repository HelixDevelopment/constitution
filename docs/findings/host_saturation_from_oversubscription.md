# TUI sluggishness — host oversubscription, measured, self-inflicted

**Revision:** 1
**Last modified:** 2026-12-07T15:23:40Z

| Field | Value |
| --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |
| **Status** | active |

## Report

Operator: "TUI spinners are not spinning smoothly, they are extremely glitchy! Everything is sluggish and looks unresponsive! UX is awful! Ultimately whole coding agent will get stuck and we will have to kill it again!"

## Measured

| Moment | Load (16 cores) | Memory PSI `full avg10` | Processes | RAM |
| --- | --- | --- | --- | --- |
| Peak | **63.42** (4× over) | **18.41%** (thrashing) | **53** | 20/30 GB |
| After stopping excess | 40.90 | 0.10% | 9 | 12/30 GB |
| Settling | 32.61 | 0.01% | 9 | 12/30 GB |

At load 63 on 16 cores every keystroke and every spinner frame queues behind 63 runnable tasks. The TUI was not rendering badly; it was starved of CPU.

## Cause — and it was self-inflicted

The conductor fanned out across four overlapping waves after the operator asked for maximum
parallelism, reaching 53 processes: extension layer (4), release (4), backlog (10), docs/analysis (4),
plus retained children.

The constitution's §11.4.183 is explicit that the bar is maximum **useful** throughput, not agent
count. 53 processes on 16 cores is the opposite of that, and §12.6/§12.12 bound it.

**Evidence that more agents reduced throughput rather than raising it:** five subagent runs died at the
1800 s wall during this period, and one async runner process exited **SIGABRT** from resource
exhaustion before writing any result.

## Two compounding causes, ranked

1. **Host saturation (dominant).** Load 63 → unresponsive to input regardless of transcript size.
2. **49 MB session transcript (secondary).** `docs/findings/tui_glitch_root_cause_measured.md`
   measured it; both standard remedies (`hideThinkingBlock`, `@pi-plugins/no-spinner`) are already on
   and neither reduces the rendered buffer.

## Rule adopted

**Cap concurrent subagents at ~10–12 on a 16-core host**, not at the configured ceiling of 30/128. The
cap is derived from `nproc`, not from the operator's patience or the harness maximum. Before any
fan-out: read load and PSI; if load exceeds cores, do not add agents.

## What the operator should do

Restart Pi. That clears the 49 MB transcript, which no configuration can shrink. The `CONTINUATION.md`
handoff exists precisely so restarting is cheap.

## Honest boundary

Load, PSI, process count and RAM are measured. That starvation *caused* the visual glitchiness is an
inference from the correlation (glitching began as load rose and stopped as it fell) plus the SIGABRT;
Pi's renderer source was not read.
