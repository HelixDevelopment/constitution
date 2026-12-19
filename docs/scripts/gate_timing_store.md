# Gate timing store and hang-class guard

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19T16:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Record format](#record-format)
- [Verdicts and exit codes](#verdicts-and-exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Honest boundary](#honest-boundary)

## Overview

`scripts/verify-all-constitution-rules.sh` (the §11.4.32 sweep) records one JSON line per executed check in an append-only store, and runs every check under a bounded timeout with output captured to a file. `scripts/gates/gate_timing_report.sh` reads the store. Roadmap item: `CON-PENDING-GATE-TIMING-STORE`.

## Usage

```
bash scripts/verify-all-constitution-rules.sh [--timeout SECS] [--timing-store FILE|off]
bash scripts/gates/gate_timing_report.sh [--store FILE] [--top N]
```

`--timeout` is a whole number of seconds, 1 to 9999999; `1.5`, `08`, `1e2`, `2s`, `0`, a negative number, an empty value or a larger one is a usage error (exit 4) before any check runs (a fractional value once aborted the registry loop into a false PASS; it is not converted, because a second unit parser would be a new construct).

Default store: `${XDG_STATE_HOME:-$HOME/.local/state}/helix-constitution/gate_timing/<name>-<hash of the root>.jsonl`, OUTSIDE the audited tree, so a read-only root or a consumer checkout is never written to. If that default cannot be prepared (no state directory, read-only home) the store is OFF with a visible `NOTE timing store off (...)` on stderr and the verdict is unaffected. An EXPLICIT `--timing-store FILE` that cannot be written is BLIND (exit 2). `--timing-store off` disables it. Report lines: `REPORT|records|store`, `SLOWEST|rank|check_id|max_ms|mean_ms|runs|worst_verdict`, `TIER|tier|records|total_ms`, `VERDICTS|...`; any malformed record line makes the report BLIND (exit 2, `BAD|line=N|reason`), see `docs/scripts/gate_timing_report.md`.

## Record format

`{"ts","check_id","kind","runner","tier","verdict","rc","wall_ms","timeout_s","head"}`. `tier` is the `tier` column (`default` or `heavy`, the vocabulary of `config/full_suite_manifest.tsv`, not the T0 to T3 tiers of §11.4.276(I)) of the runner's OWN `entry` row in that manifest, else `untiered`. Gate runners mostly have no `entry` row, so most records read `untiered`; the tier of a paired mutation test is never borrowed. Strings are length-capped at 200 characters; control characters are written as `\u00XX`; invalid UTF-8 is dropped. Numbers are validated before they are written; a non-numeric value makes the append fail (counted as `store_fail`), never a `printf` guess. `wall_ms` comes from `/proc/uptime` (monotonic, 10 ms steps) where available.

## Verdicts and exit codes

A check that exits 124 (`timeout(1)` fired) or 137 (it had to KILL the check after the 5 s grace) gets the verdict `TIMEOUT` only when its wall time reached the budget (200 ms slack); a gate's own inner timeout or a SIGKILL before the budget is `FAIL`. The sweep result is then `FAIL` (exit 1); `TIMEOUT` is never `PASS`. `SWEEP-RESULT` ends with `|timeout=N|store_fail=N`. PASS needs the registry loop to have run to its end, the number of checks run to equal the number of rows the registry declares (a check that reads the registry through an inherited stdin cannot swallow later rows unnoticed), AND every declared check to have passed; a lost record (`store_fail`) makes the sweep `BLIND` (exit 2) unless a `FAIL` already decided it. The report exits 2 for an absent, unreadable, empty or partly malformed store.

## Edge cases

- Checks run with stdin `/dev/null` and stdout/stderr redirected to a file, for built-in audits as well as gates. A background grandchild that inherits the output no longer holds the sweep open (footgun I7 of `docs/guides/shell_instrument_footguns.md`); it keeps running until it ends by itself and is not reaped (a follow-up could report such leftovers read-only from `/proc`).
- `timeout(1)` is the only signaller (it signals its own group). The sweep adds no `kill`, `pkill` or `pgrep`. Tested with uutils coreutils `timeout` and GNU `timeout`.
- Two sweeps appending to one store: each record is one write under `flock` where `flock` exists (else one `O_APPEND` write of a record well under 4 KiB); tested with parallel sweeps.
- The `cm_agent_type_label` hang (`docs/findings/agent_type_label_gate_hang.md`) is NOT closed by this item: that hang was in `cm_agent_type_label_mutation_test.sh`, which `scripts/run_full_suite.sh` runs, not the sweep; `cm_agent_type_label.sh` itself is declared `too-slow-for-sweep` and the sweep never runs it. A guard in the full-suite runner is the tracked follow-up `CON-PENDING-FULLSUITE-HANG-GUARD`.

## Related scripts

`scripts/lib/gate_timing_store.sh`, `scripts/gates/gate_timing_report.sh` and `.py` (`docs/scripts/gate_timing_report.md`), tests `tests/constitution/test_gate_timing_store.sh` and `tests/constitution/test_gate_timing_store_mutation.sh` (mutants: `tests/constitution/mutants/gate_timing/*.patch`), `docs/scripts/verify-all-constitution-rules.md`.

## Honest boundary

The store measures wall time of the sweep's own invocation of each check, on one host; it is not a CPU profile and proves nothing about gate correctness. Wall times include host load. A per-check timeout bounds the sweep, not the `run_full_suite.sh` runner (not changed here).

## Last verified

2026-12-19, `tests/constitution/test_gate_timing_store.sh` and its mutation test, through the real runner.
