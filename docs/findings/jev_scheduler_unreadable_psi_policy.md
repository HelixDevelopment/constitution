# Scheduler policy: unreadable PSI / loadavg input (operator decision 2026-12-16)

| Field | Value |
| --- | --- |
| Revision | 6 |
| Created | 2026-12-16 |
| Last modified | 2026-12-18 |
| Status | DECIDED by the operator 2026-12-16 (relayed by the conductor, not verbatim); implemented in review round 10. Exit status: DECIDED by the operator 2026-12-16 (relayed by the conductor, not verbatim): 2 |
| Roadmap-Item | UNFILED - owed (jev calibration adaptive, review round 5) |
| Evidence class | UNIT / GATE-LOGIC (tests/jev/test_jev_calibrate_unreadable_matrix.sh and its _status shard, test_jev_calibrate_hard_ceiling.sh, test_jev_calibrate_schedule_production.sh) |

## The decision

When the MEMORY pressure input (`/proc/pressure/memory`, or `JEV_PSI_MEM_FILE` under `JEV_TEST=1`) is unreadable, empty or carries no
number (`some avg10=<number>`), the scheduler FAILS CLOSED on the memory ceiling: it refuses to start heavy work. When only the load
average or the CPU PSI is unusable, it logs and continues (that input then does not apply). This replaces the fail-open policy of rounds
1-9 for the memory input only; option (b) of the revision-1 question.

## Defined behaviour (what the code does)

The three inputs are read ONCE per `--run`; an input is USABLE only when it yields a plain number (`^[0-9]+(\.[0-9]+)?$`). A missing
file, a directory, an empty file, a file without a `some avg10=` number and `avg10=abc` are all UNUSABLE (one rule; before round 10 a
non-number was silently read as 0 = not busy).

| Unusable input | Every run kind (daily, weekly, trigger, stale) that has work | Exit | Log (`calibration-schedule.log`) and stdout |
| --- | --- | --- | --- |
| memory PSI | REFUSED before the busy check: the calibrator is not started; `busy_skips` is not changed | **2** (operator decision: the unit turns "failed", visibly) | `warn kind=K psi-unreadable(memory pressure file F)` and `skip kind=K reason=fail-closed-memory-ceiling`; stdout `psi-unreadable: ...` and `skipped (memory pressure cannot be measured: fail closed ...)` |
| cpu PSI | logged, run continues without the cpu check | as the run decides | `psi-unreadable(cpu pressure file F)` |
| loadavg | logged, run continues without the load check | as the run decides | `loadavg-unreadable(load average file F)` |

Paths: **quiet** (nothing busy), **busy-skip** (busy through another input, starvation bound not reached) and **forced** (busy, the
starvation bound `JEV_CALIBRATE_MAX_BUSY_SKIPS` reached, so the window would run low priority). For cpu / loadavg the note is printed on
all three paths and the verdict is the one the other inputs give. For memory the refusal comes first on all three paths: the FORCED path is
an operator-configured starvation override and it can NEVER override a memory refusal (the same rule as the hard memory ceiling,
`JEV_CALIBRATE_HARD_MEM_PSI`, which it also never overrides); a refused forced window still logs. There is no environment switch that
makes a missing memory PSI acceptable: a host without PSI does not calibrate on its own schedule (manual `jev-calibrate.sh --now` is not
gated by the scheduler and still works; the calibrator has its own RAM and thread checks).

Hard ceiling (2026-12-16): a memory PSI above `JEV_CALIBRATE_HARD_MEM_PSI` skips the run on its own, also when
`JEV_CALIBRATE_MAX_MEM_PSI` is configured above it (before, such a value ran as if the host were quiet). Test: T5h in
`tests/jev/test_jev_calibrate_schedule.sh`. The generated grid over run kinds, paths, knob values and unusable CPU / load is
`tests/jev/test_jev_calibrate_hard_ceiling.sh`; the path without `JEV_TEST` is `tests/jev/test_jev_calibrate_schedule_production.sh`.

## Exit status (operator decision 2026-12-16)

The unreadable-memory refusal exits 2. Every other skip keeps the skip convention (exit 0): below-threshold, inputs-unchanged,
host-busy, hard memory ceiling, calibrator already running (rc 75). The four service templates in `scripts/jev/systemd/` are
`Type=oneshot` with no `SuccessExitStatus=` and no `-` prefix on `ExecStart=`, so systemd's default applies and status 2 marks the unit
failed. Test: T10 in `tests/jev/test_jev_calibrate_schedule.sh` (exit statuses and the installed unit files; unit text only, no live
systemd run).

## Consequences stated, not hidden

- A kernel without PSI (`psi=0`, some containers) never calibrates under the scheduler; every window that has work exits 2, prints the
  refusal (journal and log) and leaves the unit "failed" until the next successful start or `systemctl --user reset-failed`. The `stale`
  and `trigger` units with nothing to do still exit 0, because they return before the host is measured.
- `jev-calibrate.sh --now` run by hand is unchanged.

## Not decided here

P1 (§11.4.285 promotion rule) is untouched and still owed.
