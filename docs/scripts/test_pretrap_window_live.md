# test_pretrap_window_live.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T17:41:34Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The **live regression guard for CON-020** (review 2026-11-04 F-LS5). The defect it
guards: a `USR1` delivered while the label-sync wrapper
(`scripts/label-sync/adapters/generic/label-agent-run.sh`) was still starting —
before it had taken its signal dispositions — killed it with the default action
(`rc 138 = 128 + USR1`).

The defect is a real signal reaching a real process, so the guard **observes** that
rather than reading the source: it starts the wrapper as a live child, delivers a
real `USR1` while the pre-trap window is open, and reads the wrapper's own exit
status. Nothing in the verdict is inferred from text.

## Prerequisites

- `bash` ≥ 4, `sha256sum`, `mktemp`, `sleep`, `kill` (coreutils).
- `scripts/lib/safe_rm.sh` (the sanctioned delete helper, §11.4.287).
- No network, no device, no service. The station is a `mktemp` directory and is
  removed on exit through `safe_rm_rf`.

## Usage examples

```bash
# GREEN — the repository's own wrapper
bash scripts/label-sync/adapters/tests/test_pretrap_window_live.sh

# RED — the pre-fix artifact (the CON-020 fix landed in c2f6b3cb)
git show c2f6b3cb^:scripts/label-sync/adapters/generic/label-agent-run.sh > /tmp/pre.sh
bash scripts/label-sync/adapters/tests/test_pretrap_window_live.sh --artifact /tmp/pre.sh

# the artifact a LIVE deployment target has installed (the custody runtime pair)
bash scripts/label-sync/adapters/tests/test_pretrap_window_live.sh \
    --artifact /tmp/constitution-con020-live-target/adapters/generic/label-agent-run.sh
```

Measured on this repository:

| artifact | sha256 (16) | exit | verdict |
| --- | --- | --- | --- |
| `c2f6b3cb^` (pre-fix) | `e4a6832f92275c4b` | 1 | `FAIL … killed the wrapper | rc 138` |
| working tree (fixed) | `64ad126a522a38cb` | 0 | `PASS 3 live observation(s) held` |

## Edge cases

- **Absent or unreadable artifact** → exit 2 with `VERDICT: FAIL`; the guard never
  reports a pass about an artifact it could not read.
- **The control fails** (`G1`, no signal, non-zero) → reported as `FAIL … the
  artifact fails even without a signal, so the signal test proves nothing`. Without
  `G1`, a `rc 0` under `USR1` could be produced by an artifact that never starts.
- **`--iterations`** must be a positive integer; anything else is exit 2.
- **The window is a fixture, not luck.** A stub `adapter_lib.sh` that sleeps before
  returning holds the pre-trap window open (the wrapper sources its library before
  installing its dispositions), so the signal provably lands before the real
  handlers exist — no timing race in either direction.
- **Byte-identity assertion (`G0`).** The station's copy of the artifact must hash
  equal to the file the guard was given; otherwise the guard is testing something
  else and says so.
- `pid` is validated `> 1` before `kill`, never a process group (§11.4.263).

## Internal behaviour

1. Resolve the artifact (default: the repository's wrapper).
2. Build a station: `station/adapters/generic/label-agent-run.sh` = a copy of the
   artifact, `station/adapters/lib/adapter_lib.sh` = the window fixture.
3. `G0` — assert the copy is byte-identical.
4. `G1` — control: run the station with no signal; the agent must complete (`rc 0`).
5. `G2.<n>` — start the station live, sleep `SIGNAL_AT` (0.2 s), send a real
   `USR1`, `wait`, and require `rc 0`.
6. Print one `PASS`/`FAIL` line per assertion (each carrying its case id, so the
   custody harness can compare verdict signatures across iterations, §11.4.50),
   then a `VERDICT:` line; exit 0 only when every live observation held.

## Related scripts

- `scripts/label-sync/adapters/generic/label-agent-run.sh` — the artifact guarded.
- `scripts/label-sync/adapters/tests/test_adapters.sh` — the full hermetic suite;
  the same scenario lives in its `run` section, this guard isolates it so it can
  be executed alone against a deployed artifact.
- `scripts/custody/probes/con020_pretrap_window_probe.sh` — the live-target probe
  whose reported `guard_cmd` runs this guard against the deployed bytes.
- `scripts/custody/record_custody_pairs.sh` — records the CON-020 RED+GREEN pair.

## Last verified

2026-12-06 — `c2f6b3cb^` → exit 1 (`rc 138`, 3/3 pre-fix deaths measured directly);
working tree → exit 0. Recorded as the runtime-class custody pair for CON-020.
