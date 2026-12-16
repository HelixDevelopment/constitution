# Scheduler policy question: unreadable PSI / loadavg input (owed operator decision, §11.4.66)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-16 |
| Status | OPEN - owed operator decision; no policy change made |
| Roadmap-Item | UNFILED - owed (jev calibration adaptive, review round 4) |
| Evidence class | UNIT / GATE-LOGIC (tests/jev/test_jev_calibrate_schedule.sh case T5u) |

## Fact (read from the code)

`scripts/jev/jev-calibrate-schedule.sh`, `host_busy` and the hard-memory check (`psi_avg10`): when a PSI file
(`/proc/pressure/cpu`, `/proc/pressure/memory`) or the load average file cannot be read, or carries no `some avg10=` number,
that input yields an empty value and the gate treats it as NOT busy. This includes the memory PSI that feeds the HARD memory
ceiling (`JEV_CALIBRATE_HARD_MEM_PSI`): with an unreadable memory PSI file the ceiling can never fire, and the calibrator
(which has its own per-wave RAM and thread checks, `JEV_MEMINFO_FILE` / `/proc/meminfo`) is the only remaining protection.
This is a fail-open policy.

## What round 9 changed (visibility only)

An unreadable input is now said: one `psi-unreadable` (cpu or memory file) or `loadavg-unreadable` line per run and input,
in `calibration-schedule.log` and on stdout. The verdict is unchanged. Tests: T5u (golden-true per input, golden-false for
readable inputs, the policy-unchanged assertion, three mutants).

## The question (operator decision, not made by an agent)

Should an unreadable input (a) stay fail-open (a host without PSI still calibrates; today's behaviour), (b) fail closed for the
memory input only (skip the run: reason `psi-unreadable`; the choice of §11.4.201(4) for a hard host-safety ceiling), (c) fail
closed for every input, or (d) fail closed only after N consecutive unreadable windows? Considerations: a kernel without PSI
would then never calibrate under (b) and (c); the starvation bound would need a rule for this case; (b) is the narrowest change
that makes the hard ceiling real.

## Not decided here

No code path reads this decision yet. Until it is made the behaviour is (a) plus the visibility lines above.
