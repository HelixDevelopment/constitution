# Root cause — `cm_agent_type_label.sh` hangs on a pipe read, blocking its own mutation test

**Revision:** 2
**Last modified:** 2026-12-19T16:00:00Z

| Field | Value |
| --- | --- |
| **Revision** | 2 |
| **Last modified** | 2026-12-19T16:00:00Z |
| **Status** | active |

## Symptom

`cm_agent_type_label_mutation_test.sh` has repeatedly TIMED OUT across sessions (900 s, 1800 s, 3600 s budgets). Four workable items (CON-066/044/015/016) record TIMEOUT on it. It was mis-diagnosed as "slow" and given a larger budget each time, which never helped.

## Measured root cause

A copy had been running **1 h 37 m at 0.0 % CPU**. State taken from `/proc`:

```
parent 1522683  state S  wchan do_wait          # waiting for its child
child  1848329  state S  wchan anon_pipe_read   # blocked reading a pipe
child fd 3 -> pipe:[83014325]
```

**The gate blocks forever reading a pipe that never closes.** It is not slow. It cannot finish, which is why no timeout budget was ever enough.

## Why the pipe never closes

A subshell spawned inside a command substitution inherits that substitution's pipe **write end**. If that subshell backgrounds a helper and is disarmed early, the grandchild keeps the write end open, so the `$(...)` read never sees EOF and blocks indefinitely.

This is exactly the footgun the constitution already records at **§11.4.201(12)** (the shell-instrument footgun checklist), including the countermeasure: redirect the background subshell's file descriptors away from the pipe (`( … ) >/dev/null 2>&1 &`) or have the probe write to a file instead of stdout.

## Consequences already observed

| Effect | Explanation |
| --- | --- |
| Mutation test times out at every budget | it waits on a gate that cannot return |
| M9 reported as a **survived mutation** | a hung mutant is not a killed mutant; the harness cannot distinguish "gate failed to catch it" from "gate never finished" |
| 3 stale copies accumulated | each hung run leaks a process; 0 % CPU but never releases |
| Budget raised repeatedly with no effect | the diagnosis was a symptom, not the cause |

## The fix required

Find every command substitution in `cm_agent_type_label.sh` that spawns a background subshell, and apply the §11.4.201(12) countermeasure so the write end cannot be orphaned. Then the mutation test needs no budget increase at all.

## Honest boundary

The hang is proven by `/proc` state and the blocked fd. Which exact command substitution owns pipe `83014325` is **not yet identified** — that requires reading the gate's substitution sites. Not guessed here.

## Second defect found while fixing this one

The first cleanup attempt used `pgrep -f 'cm_agent_type_label_mutation_test'` and **killed the calling shell**, exit 143. The pattern matched the shell's own command line, which merely *mentioned* the string. That is the §11.4.196(D) carrier footgun, documented in this same repository and repeated here anyway. A process cleanup must identify processes by their real command line and exclude self/parent, never by a bare `pgrep -f` substring.

## Update 2026-12-19 (CON-PENDING-GATE-TIMING-STORE)

The current tree has no watchdog subshell, `sleep`, `kill` or `timeout` in `cm_agent_type_label.sh` or in the generator, installer, hook and checker it drives (census by grep), and one run on 2026-12-19 finished PASS in 127 s wall (`rc=0`), so the owning substitution was not found and the gate was not edited. The hang was observed in `cm_agent_type_label_mutation_test.sh`, which `scripts/run_full_suite.sh` runs; the §11.4.32 sweep does not run `cm_agent_type_label.sh` at all (it is declared `too-slow-for-sweep` in `config/constitution_rules_sweep_unregistered.tsv`). The sweep guard added by this item therefore does NOT close this hang class: it bounds only the checks the sweep runs. A guard at the full-suite runner is the tracked follow-up `CON-PENDING-FULLSUITE-HANG-GUARD` (open, not started). The mutation test of this gate was not re-run here.
