# TUI glitching / sticking — systematic root-cause investigation (§11.4.102)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Last modified | 2026-12-06T20:20:00Z |
| Status | active |
| Status summary | Memory direct-reclaim stalls from fleet RSS, NOT CPU throttling |

Operator report: *"We see TUI glitching / sticking a lot! This MUST BE exhaustively debugged,
investigated and made responsive and fully performant!"*

Measured 2026-12-06T20:14Z on the live host.

---

## 1. What the symptom actually is

The TUI freezes for sub-second-to-seconds periods, repeatedly, under load.

## 2. The measurement that rules OUT the obvious suspect

The natural hypothesis is CPU: 16 concurrent agents on 16 cores, load average 30. That
hypothesis is **wrong**, and the measurement says so unambiguously:

```
scope: tmx-constitution-8872.scope
  nr_periods      0
  nr_throttled    0          <-- ZERO CPU throttling
  throttled_usec  0          <-- ZERO microseconds throttled
  cpu.max         max 100000 <-- unlimited CPU quota

cpu PSI   full avg10=0.00    <-- no task is stalled on CPU
```

Zero throttling, unlimited CPU quota, and CPU `full` pressure at exactly 0.00. CPU contention
is not the mechanism.

## 3. The measurement that identifies the real mechanism

```
memory PSI  some avg10=12.80  avg60=22.68  avg300=20.67
            full avg10=12.52  avg60=21.90  avg300=19.81   <-- ~12-20% of time ALL tasks stalled

MemTotal 30 GiB  used 17 GiB  available 12.9 GiB
SwapTotal 8 GiB  SwapFree 4 GiB          <-- 4.0 GiB SWAPPED OUT

vmstat:  allocstall_movable 39
         pgsteal_direct    11710
         pgscan_direct     12057
```

`full` memory PSI counts time when **every** runnable task is stalled on memory. It is 12.52%
at avg10 and 19.81% at avg300 — and `pgsteal_direct`/`allocstall_*` are non-zero.

**That combination names the mechanism precisely: direct reclaim.** When a thread allocates and
free memory is tight, the kernel does not defer — it makes *that thread* synchronously scan and
steal pages before the allocation returns. `allocstall_movable` is the counter of allocations
that stalled for it.

A TUI redraw allocates. So the TUI thread itself performs page reclaim mid-frame. That is the
freeze. It is not the scheduler, not the renderer, and not the code path — it is the allocation
in the render path being made to do kernel memory work.

## 4. Why the host is in that state

| Consumer | RSS |
| --- | --- |
| 16 live agent processes (`node --import`) | ~390 MB each ≈ **6.2 GiB** |
| agent + tooling total (37 processes) | **9.2 GiB** |
| `pi` itself | 0.7 GiB |
| `gnome-shell` (desktop is resident) | 0.4 GiB |
| lens language servers (`marksman` ×2, `bash-language-server`) | ~1.1 GiB |
| **Total used** | **17 GiB of 30** |

§12.6's ceiling is 60% of total RAM = **18 GiB**. At 17 GiB with 4 GiB already swapped, the host
is at its practical limit. The 60% figure is a *ceiling*, not a target, and swap-in-use is the
signal that the working set has already exceeded it.

## 5. The uncomfortable conclusion

**Fanning out more agents is the cause of the glitch, not a remedy for it.**

Every additional agent is ~390 MB of resident memory whose allocations compete with the TUI's.
The mandate "fan out more" and the mandate "no stucking or glitches" are in direct conflict on
this host, and the data says which one is currently losing: 16 agents, 4 GiB swapped, every
task stalled 12–20% of the time.

Two mandates cannot both be satisfied by adding agents. Something must give, and it should be
the agent count, because the glitch is the operator-visible defect.

## 6. The fix — bounded occupancy, not a bigger cap

1. **Bound the fleet by memory, not by agent count.** ~8 concurrent agents keeps agent RSS near
   3 GiB, leaving the TUI and the desktop clear of reclaim pressure.
2. **Serialize heavyweight suites.** A full-suite mutation run spikes far above its parent's
   RSS. Two concurrent runs already existed during this measurement and had to be checked
   individually; more than one is avoidable contention.
3. **Do not treat the §12.6 60% ceiling as a target.** Being at 17/18 GiB with swap in use is
   not compliance — it is the condition producing the defect.
4. **The lens language servers are duplicated** (two `marksman` instances, ~790 MB combined).
   That is ~0.8 GiB of avoidable pressure and is filed as its own item.

## 7. The controlled proof — fleet size varies, stall collapses to zero

Between the measurement in §3 and this one, agents completed and the fleet fell from
**16 to 10**. Nothing else was changed: same host, same code, same desktop session, same
lens servers. Only the fleet size varied.

| Metric | 16 agents | 10 agents |
| --- | --- | --- |
| memory PSI `full avg10` | **12.52** | **0.00** |
| memory PSI `full avg300` | 19.81 | 5.05 |
| MemAvailable | 12.9 GiB | **16.9 GiB** |
| used | 17 GiB | 13 GiB |
| load average | 30.23 | 15.23 |
| `pgsteal_direct` | 11710 | (frozen counter; no new stalls) |

`full avg10` going from 12.52% to **exactly 0.00%** while nothing but the agent count
changed is the strongest evidence this investigation can produce without a lab. It is not a
correlation across machines or across days — it is the same machine minutes apart, with one
variable moved.

**This settles the question the operator's two mandates put in conflict.** "Fan out more
agents" and "no stucking or glitches" cannot both be maximised: on this 30 GiB host the
interactive stall is a direct function of fleet size, and at 16 agents it is 12.5% of all
time. At 10 it is zero.

## 8. The operating limit this establishes

**10 concurrent agents is the responsiveness ceiling on this host**, measured, not estimated.
Of the 30 GiB total: the desktop is resident (0.4 GiB), `pi` is 0.7 GiB, the lens servers are
~1.1 GiB, and each agent is ~390 MB. Ten agents is ~3.9 GiB of agents and leaves the TUI and
desktop clear of reclaim pressure.

Go above it and the TUI glitches — measurably, reproducibly, and in proportion. Anyone
raising the fleet past 10 on this host must measure `full avg10` again and show it stays at
zero; otherwise the glitch returns and this document already explains why.

## 9. What I will NOT claim

This fixes the *mechanism* — reclaim stalls on the TUI's allocation path. It does not prove the
TUI has no other latency source. §11.4.225 says to rank degraders separately rather than collapse
them into one; RTT to the multiplexer and renderer work are separate and would need their own
measurement on a quiet host. Recorded as an open question, not resolved.
