# con071_sessions_dash_noargs_live.sh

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

The LIVE regression guard for CON-071. `multitrack_sessions.sh` dispatched its
command with `shift 2>/dev/null || true`. On dash — the shell of the artifact's own
`#!/bin/sh` — `shift` is a POSIX SPECIAL BUILTIN, so on an empty argument list its
error is FATAL and `|| true` never runs: the no-argument call died before reaching
`usage()` and printed NOTHING at all. No usage, no error, no exit hint.

The defect only exists when a shell actually EXECUTES the file, so the guard runs
the artifact through its own shebang with no arguments and reads what the process
wrote. The assertion is on the printed usage text, not on the exit status: pre-fix
and post-fix both exit 2, so the status cannot discriminate the defect.

## Prerequisites

- `bash`, `sha256sum`, `mktemp`, `timeout`, `grep`.
- `scripts/lib/safe_rm.sh` (the sanctioned delete helper, §11.4.287).
- An executable artifact whose shebang names a POSIX shell (this repository's is
  `#!/bin/sh`, i.e. dash on the reference host).

## Usage examples

```bash
# the artifact the live target installed (what the custody harness invokes)
bash scripts/custody/guards/con071_sessions_dash_noargs_live.sh \
     --artifact /tmp/constitution-custody-live/CON-071/scripts/multitrack/multitrack_sessions.sh

# the working-tree artifact, for a manual look
bash scripts/custody/guards/con071_sessions_dash_noargs_live.sh \
     --artifact scripts/multitrack/multitrack_sessions.sh
```

## Edge cases

- **The artifact is absent or unreadable** — exit 2 before any observation.
- **The artifact is not executable** — `G0` FAILs, because running it through its
  shebang would then prove nothing.
- **`--help` prints no usage line** — `G1` FAILs. That is the control needle: it
  proves the artifact starts at all AND that the `^usage:` matcher can see a usage
  line when one is printed. Without it, an empty no-argument output could be the
  matcher's blindness rather than the defect (§11.4.273).
- **A run under a different shell than the shebang names** — out of scope: the
  guard deliberately executes the artifact the way its consumers do.
- **Exit status** — recorded in the verdict line for audit, never used as the
  discriminator.

## Internal behaviour

1. `G0` — the artifact is executable; its sha256 names the bytes observed.
2. `G1` — control needle: `<artifact> --help` exits 0 AND prints a `usage:` line.
3. `G2.<i>` — `<artifact>` with NO arguments, from a scratch station, must print a
   `usage:` line.
4. One `PASS`/`FAIL` line per assertion, then a `VERDICT:` line; every
   verdict-bearing line carries its case id (§11.4.50 comparability).

## Related scripts

- `scripts/custody/probes/live_artifact_probe.sh` — the probe whose live target
  supplies `--artifact` here.
- `scripts/multitrack/multitrack_sessions.sh` — the artifact; its own `CON-071`
  comment block records the root cause.
- `docs/scripts/record_custody_pairs.md` — the custody harness guide.

## Last verified

2026-12-06 — RED on the pre-fix artifact (`949ea761^`, sha256 `0dfe22ca…`):
`G2.1` FAIL, the no-argument call printed no usage text. GREEN on the current
artifact (sha256 `bb1fd83e…`): `G2.1` PASS. Recorded in
`docs/qa/custody/CON-071/{red.txt,green.txt}`.
