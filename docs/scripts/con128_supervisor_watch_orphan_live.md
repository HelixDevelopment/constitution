# con128_supervisor_watch_orphan_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T19:20:00Z |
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

The LIVE regression guard for CON-128. `multitrack_supervisor.sh watch` used to
sleep with a FOREGROUND `sleep` and install no signal traps, so a SIGTERM killed
the shell and left its `sleep` child running, reparented to init, for a whole
interval (review F-PRE-1). The defect is a real signal reaching a real
long-running process, so this guard observes exactly that: it starts the artifact
as a live daemon, sends a real SIGTERM, and then reads `/proc` for a surviving
child whose argv is exactly `sleep <token>`.

The guard judges only the bytes it is handed (`--artifact`), never a revision it
chose itself — the custody harness points it at the artifact the live deployment
target installed, so the DEPLOYED bytes are what run.

## Prerequisites

- `bash`, `sha256sum`, `mktemp`, `sleep`, `kill`, and a `/proc` that exposes every
  process's `cmdline` to the running user.
- `scripts/lib/safe_rm.sh` (the sanctioned delete helper, §11.4.287).
- The artifact must be executable; its own shebang is what runs it.

## Usage examples

```bash
# the artifact the live target installed (what the custody harness invokes)
bash scripts/custody/guards/con128_supervisor_watch_orphan_live.sh \
     --artifact /tmp/constitution-custody-live/CON-128/scripts/multitrack/multitrack_supervisor.sh

# the working-tree artifact, for a manual look
bash scripts/custody/guards/con128_supervisor_watch_orphan_live.sh \
     --artifact scripts/multitrack/multitrack_supervisor.sh

# more live scenarios in one run
bash scripts/custody/guards/con128_supervisor_watch_orphan_live.sh \
     --artifact <path> --iterations 3
```

## Edge cases

- **The artifact is absent or unreadable** — exit 2 before any observation.
- **The artifact is not executable** — `G0` FAILs; an artifact that cannot be
  started cannot be observed.
- **The artifact fails even without a signal** — `G1` (the control needle) FAILs,
  because then the signal test proves nothing.
- **A leftover `sleep` from an unrelated process** — cannot be mistaken for this
  run's orphan: the interval token is drawn per run from 20000..89999 and the match
  is on the EXACT argv read from `/proc`, never on a `pgrep -f` substring
  (§11.4.196(D)).
- **An orphan IS found** — it is terminated with a validated `pid > 1`
  (§11.4.263), so a RED run leaves nothing running behind it.
- **Kernel limits** — `MT_REPO_ROOT`, `MT_RULER_STATE_DIR` and `MT_SESSIONS_DIR`
  are pinned inside a `mktemp` station, so the daemon never writes state into the
  repository or the real home directory.

## Internal behaviour

1. `G0` — the artifact is executable; its sha256 names the bytes observed.
2. `G1` — control needle: `watch --once` runs to completion (rc 0) with no signal.
3. `G2.<i>` — start `watch --interval <token>` as a live background daemon, wait
   `SIGNAL_AT` (1.5 s), `kill -TERM` it, wait for it, then scan `/proc` for a
   process whose argv is exactly `sleep <token> `. Any survivor is a FAIL.
4. One `PASS`/`FAIL` line per assertion, then a `VERDICT:` line. Every
   verdict-bearing line carries its case id, so the harness can compare verdict
   signatures across iterations (§11.4.50).

## Related scripts

- `scripts/multitrack/test_multitrack_supervisor_watch_orphan.sh` — the battery that
  owns this property's mutation coverage and builds its own RED and GREEN from git
  history. This guard is the live-artifact observation the custody chain invokes;
  the two serve different seams and neither replaces the other.
- `scripts/custody/probes/live_artifact_probe.sh` — the probe whose live target
  supplies `--artifact` here.
- `docs/scripts/record_custody_pairs.md` — the custody harness guide.

## Last verified

2026-12-06 — RED on the pre-fix artifact (`9dc91300^`, sha256 `00da3159…`):
`G2.1` FAIL, orphan `sleep` found, daemon rc 143. GREEN on the current artifact
(sha256 `adeb4683…`): `G2.1` PASS, no survivor. Recorded in
`docs/qa/custody/CON-128/{red.txt,green.txt}`.
