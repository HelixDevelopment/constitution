# test_multitrack_supervisor.sh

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
- [What RED reproduces (`1`)](#what-red-reproduces-1)
- [What GREEN proves (`0`)](#what-green-proves-0)
- [Exit codes and evidence](#exit-codes-and-evidence)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.115 / §11.4.50 / §11.4.131 / §11.4.147
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_supervisor.sh`

## Overview

The RED/GREEN proof for
[`multitrack_supervisor.sh`](multitrack_supervisor.md) — durable ruler state plus
crash re-hydration.

It is device- and account-independent: no real `claude`, no token, no network, no
device. The only external primitives are POSIX process management (`sleep &`,
`kill`, `kill -0`) to simulate a ruler dying, and plain directory removal to
simulate the co-occurring loss of the tmpfs-class registry (the realistic trigger:
ruler crash plus host reboot before any recovery happens).

## Prerequisites

- POSIX `sh`, `git`, `date`, `mktemp`, `diff`, `sed`, `grep`, `cut`, `kill`.
- Optional: `MT_REPO_ROOT`, `MT_SUP_TEST_EVIDENCE_DIR`.

## How to run

```text
RED_MODE=1 sh test_multitrack_supervisor.sh   # RED (the default)
RED_MODE=0 sh test_multitrack_supervisor.sh   # GREEN
```

## What RED reproduces (`1`)

RB-07 is a NEW capability, so there is no prior broken commit to diff against:

- **(R1)** no durable mechanism is invoked at all: 2 tracks are known before a
  simulated tmpfs wipe and 0 are recoverable after, because nothing ever copied
  that data anywhere durable — the gap in its rawest form.
- **(R2)** the real script IS invoked but misconfigured so its own "durable" state
  file sits inside the same volatile area that gets wiped: 2 tracks captured
  pre-death, 0/2 recovered afterwards. This is also the §1.1 mutation target
  ("point the state file back at tmpfs").

## What GREEN proves (`0`)

- **(G1)** `snapshot` captures 2 tracks; the simulated ruler is killed AND the
  entire live registry area is wiped; `watch --once` detects the dead `ruler_pid`,
  rehydrates, and the per-track data is byte-identical (normalised) to the
  pre-death capture.
- **(G2)** an `events.jsonl`-only registry (no per-track snapshot file was ever
  written) still recovers 2/2 tracks by replaying the event stream.
- **(G3)** the DEFAULT state directory resolves under `<repo>/.ws_state/multitrack/`
  and never mentions a tmpfs-class path — proven by actually RUNNING `status`
  against a scratch repo root, not by grepping the source.

## Exit codes and evidence

Exit `0` iff FAIL is 0. Three iterations must have an identical PASS/FAIL verdict
fingerprint. Evidence under `$EV/results.log`.

## Edge cases and failure modes

- **`(G3)` is behavioural on purpose.** A grep would pass on a comment that
  mentions `/tmp`; running the script is the stronger assertion (§11.4.107).
- Backgrounded `sleep 60` children simulate the ruler pid; they are killed by
  explicit name (never `pkill`/wildcard) and swept again in cleanup.
- If you re-point `MT_RULER_STATE_DIR` at a volatile path to speed a run up, you
  have re-created R2 and the suite will (correctly) go red.

## Related scripts

- [`multitrack_supervisor.sh`](multitrack_supervisor.md) — unit under test.
- [`test_multitrack_supervisor_wiring.sh`](test_multitrack_supervisor_wiring.md) —
  proves something real actually CALLS the primitive.
- [`multitrack_sessions.sh`](multitrack_sessions.md) — the registry format the
  fixtures mirror exactly.

## Last verified

2026-12-04 — the RED (R1/R2) and GREEN (G1/G2/G3) scenario list and the determinism
rule re-read from the working tree.
