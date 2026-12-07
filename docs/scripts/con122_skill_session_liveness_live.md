# con122_skill_session_liveness_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T18:49:00Z |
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

The LIVE regression guard for CON-122. `sa_session_alive` in
`skill_activation_lib.sh` decided whether a session was alive by piping
`/proc/<pid>/environ` through `tr '\0' '\n' | grep -qx`. The library runs under
`set -o pipefail`, so when `grep -q` exits on its first match while `tr` is still
writing, `tr` dies of SIGPIPE (141) and pipefail turns the MATCH into NO MATCH. A
LIVE session then read as dead, its claim was reaped, and `deactivate`/`prune`
unlinked a skill that session still held.

The pre-fix reader is a correct match in the plain sense, so nothing about the
source text gives the defect away: only a REAL live process with a REAL
environment large enough that the writer does not finish in one write makes it
fail. The guard therefore starts the live session itself — a long-lived `sleep`
carrying the config dir — and asks the DEPLOYED library.

## Prerequisites

- `bash`, `/proc`, `python3`, `tr`, `grep`, `sleep`, `mktemp`, `sha256sum`.
- `scripts/lib/safe_rm.sh` (the sanctioned delete helper, §11.4.287).
- An environment whose size exceeds the kernel's pipe buffer. `python3` is used
  to `execve` the child with an EXPLICITLY ORDERED environment: bash re-orders
  its own exported variables, and the position of the matched line is half of the
  defect's precondition (`CLAUDE_CONFIG_DIR` must be found inside the reader's
  first buffer; measured below, marker-last reads ALIVE in the same bytes).

## Usage examples

```bash
# the artifact the live target installed (what the custody harness invokes)
bash scripts/custody/guards/con122_skill_session_liveness_live.sh \
     --artifact /tmp/constitution-custody-live/CON-122/scripts/skill_activation/skill_activation_lib.sh

# the working-tree artifact, for a manual look
bash scripts/custody/guards/con122_skill_session_liveness_live.sh
```

## Edge cases

- **The artifact is absent or unreadable** — exit 2 before any observation.
- **`/proc` is absent (macOS)** — exit 2. The library has an honest TTL fallback
  there, so the defect cannot be observed and a PASS would be a bluff.
- **`python3` is absent** — exit 2; the guard cannot control the live environ's
  order, which is part of the precondition.
- **The host cannot produce an environ above the pipe buffer** — `E0` FAILs and
  the verdict is a refusal, never a PASS.
- **The session has not `exec`'d yet** — the guard waits for the config-dir line
  to appear in `/proc/<pid>/environ` before measuring. Reading too early measures
  the guard's own 38-byte environ instead of the session's (observed while
  building this guard).
- **A config dir no process names** — must read DEAD (`L3`); a PASS there would
  mean the liveness proof is blanket-true and proves nothing.

## Internal behaviour

1. `E0` — control needle, read from the live `/proc` entry: the environ is at
   least 131 072 B **and** its first entry is the config dir. Without both halves
   the guard refuses rather than passing.
2. `L1` — the defect. A LIVE session with the large environment is asked three
   times; any "dead" (rc 1) is the CON-122 failure.
3. `L2` — positive control. The same reader, same library, on a session whose
   environ fits in one write: it must be found. This isolates write volume as the
   variable and proves `L1` is not a blind reader.
4. `L3` — negative control. A config dir nothing names must read as dead.
5. One `PASS`/`FAIL` line per assertion, then a `VERDICT:` line; every
   verdict-bearing line carries its case id (§11.4.50 comparability).
6. The live sessions are stopped on exit and the station is removed through
   `safe_rm_rf`.

## Related scripts

- `scripts/custody/probes/live_artifact_probe.sh` — the probe whose live target
  supplies `--artifact` here.
- `scripts/custody/probes/live_items.tsv` — the per-item DATA row for CON-122.
- `scripts/skill_activation/skill_activation_lib.sh` — the artifact.
- `scripts/skill_activation/test_skill_activation.sh` — the item's own suite.
- `docs/scripts/record_custody_pairs.md` — the custody harness guide.

## Last verified

2026-12-06 — RED on the pre-fix artifact (`3f1c0934^`, sha256 `ce25e37d…`):
`L1` FAIL, the live session read as DEAD 3/3. GREEN on the current artifact
(sha256 `57506e35…`): all four assertions PASS. Recorded in
`docs/qa/custody/CON-122/{red.txt,green.txt}`.
