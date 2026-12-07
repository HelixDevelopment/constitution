# test_multitrack_supervisor_wiring.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [How to run](#how-to-run)
- [What RED vs GREEN prove](#what-red-vs-green-prove)
- [Exit codes and evidence](#exit-codes-and-evidence)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.115 / §11.4.1 / §11.4.6 / §11.4.84 / §11.4.289
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_supervisor_wiring.sh`

## Overview

Proves the supervisor is **wired**, not merely built. An independent review found
`multitrack_supervisor.sh`'s `snapshot`/`watch` reachable from nothing except its
own test — no wrapper, orchestrator, bootstrap step or doc ever called them. In
production nothing populated `ruler_state.json` and no watchdog ever ran, so the
"crash-resilient ruler" claim was aspirational.

The fix wires two minimal, non-breaking callers: `multitrack_sessions.sh` calls a
guard-tolerant snapshot helper after every genuine state change, and
`multitrack_bootstrap.sh` gains an **opt-in** step 6 that starts the watchdog
daemon.

## Prerequisites

- POSIX `sh`, `bash`, `git`, `date`, `mktemp`, `diff`, `sed`, `grep`, `cut`,
  `kill`, `pgrep`.
- The RB-05 mock `claude` for the spawn legs; without it the suite exits `77` with
  `reason=rb05_mock_absent` (decided before any evidence dir is created) instead
  of a false RED.
- The pinned pre-fix commit reachable for the RED leg.
- Overrides: `MT_TEST_PROJECT_ROOT`, `MT_TEST_MOCK_CLAUDE`,
  `MT_SUPWIRE_TEST_EVIDENCE_DIR`.

## How to run

```text
sh test_multitrack_supervisor_wiring.sh              # RED then GREEN
RED_MODE=1 sh test_multitrack_supervisor_wiring.sh   # RED only
RED_MODE=0 sh test_multitrack_supervisor_wiring.sh   # GREEN only
```

Default `RED_MODE=both`.

## What RED vs GREEN prove

**RED** — against the pinned commit: a grep census shows ZERO references to
`multitrack_supervisor` in the pre-fix sessions script (and the bootstrap script
did not exist at all), and functionally a `spawn` that WOULD have written a
durable snapshot leaves `ruler_state.json` genuinely ABSENT.

**GREEN** — the census now finds hits in both files; `spawn` populates
`ruler_state.json` (cross-checked against the independently read
`tracks/<track>.json`, never the CLI's own stdout); `stop` updates the status;
a BARE spawn (no `MT_REPO_ROOT`/`MT_RULER_STATE_DIR`) leaves the constitution
submodule's tree free of any new untracked `.ws_state` artefact; bootstrap with the
opt-in OFF starts no daemon and with it ON starts a real one that performs at least
one loop iteration and is killed by the test.

## Exit codes and evidence

`0` iff FAIL is 0; `77` on a missing mock. Three iterations must be byte-identical
after normalisation.

## Edge cases and failure modes

- **The engagement guard is the subtle part.** The snapshot helper engages only
  when the caller has already established a real durable target (`MT_REPO_ROOT`
  and/or `MT_RULER_STATE_DIR`) or an explicit force knob. Without that guard a bare
  invocation from inside the submodule would resolve the SUBMODULE root and write
  an untracked `ruler_state.json` into a tree other tracks may be working in
  (§11.4.84). The default-safe leg exists to keep that true.
- **Evidence class is UNIT-CLASS** (§11.4.289) — the mock `claude` and host-safety
  stub are test doubles.
- The started watch daemon is always killed by its captured pid, both at the
  assertion and again unconditionally in the trap.

## Related scripts

- [`multitrack_supervisor.sh`](multitrack_supervisor.md) — the unit being wired.
- [`multitrack_sessions.sh`](multitrack_sessions.md) — fix site 1.
- [`multitrack_bootstrap.sh`](multitrack_bootstrap.md) — fix site 2.
- [`test_multitrack_supervisor.sh`](test_multitrack_supervisor.md) — proves the
  primitive works in isolation; this file proves something real calls it.

## Last verified

2026-12-04 — both wiring sites, the default-safe leg and the exit codes re-read
from the working tree.
