# con119_unix_socket_path_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-08T00:00:00Z |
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

The LIVE regression guard for CON-119. The spy `AF_UNIX` socket in
`test_fc_supervisor_unit.sh` was bound by an ABSOLUTE path. `sun_path` holds 108
bytes, so under a deep `TMPDIR` the bind failed with **"AF_UNIX path too long"**
and the whole unit suite aborted before a single verdict — the item's RED
evidence is exactly that traceback. The fix binds a SHORT RELATIVE NAME after
`chdir`, the pattern the lease bind in the same file already used.

Whether an absolute socket path can bind is a property of the KERNEL, computed
from a run-time path, not of the source text: `sk.bind(os.path.join(sp, "sock"))`
is the ordinary way to bind. The guard therefore never greps the source — it
builds a genuinely over-long `TMPDIR`, proves with REAL sockets that a path of
that length is refused by this kernel and that the relative-name remedy works in
the same directory, and then runs the DEPLOYED test under that `TMPDIR`.

## Prerequisites

- `bash`, `python3` (3.9+), `mktemp`, `sha256sum`.
- The deployed test's support trees, resolvable through its OWN location:
  `<root>/scripts/fastcycle/cycle/fc_supervisor.py`,
  `<root>/scripts/fastcycle/lib`, `<root>/scripts/fastcycle/tests/lib`
  (`live_items.tsv`, sixth column, mirrors all three).
- `scripts/lib/safe_rm.sh` for the station cleanup.

## Usage examples

```bash
# the artifact the live target installed (what the custody harness invokes)
bash scripts/custody/guards/con119_unix_socket_path_live.sh \
     --artifact /tmp/constitution-custody-live/CON-119/scripts/fastcycle/tests/test_fc_supervisor_unit.sh

# the working-tree test, for a manual look
bash scripts/custody/guards/con119_unix_socket_path_live.sh
```

## Edge cases

- **The artifact is absent or unreadable** — exit 2 before any observation.
- **A support tree did not travel with the test** — exit 2 naming the missing
  path; the test resolves its libraries through its own location and cannot run
  without them.
- **`--root` not given** — it is derived from the artifact path by stripping the
  subject's own three components
  (`scripts/fastcycle/tests/<artifact>` → the deployment root).
- **A kernel that does not refuse an over-long path** — `E0a` FAILs and the
  verdict is a failure: the precondition would not be reachable, so nothing
  below it could be attributed to the path length.
- **The deep directory cannot be created** — exit 2.
- **The deployed test's own output** — captured to the station, never mixed into
  the guard's verdict lines, so the compared signature stays stable.

## Internal behaviour

1. Deepens a `mktemp` station to a `TMPDIR` of at least 200 characters
   (`SUN_PATH_LIMIT` is 108, including the terminating NUL).
2. `E0a` — precondition, measured by the KERNEL: a REAL bind of an absolute path
   of that length is refused (`AF_UNIX path too long` / `ENAMETOOLONG`).
3. `E0b` — remedy needle: a REAL bind of the short relative name `sock` inside the
   SAME directory succeeds, so the fix's own mechanism is available here.
4. `L1` — the defect: the DEPLOYED test must exit 0 under that `TMPDIR`.
5. `L2` — the defect: its `SUMMARY` must report a NON-ZERO pass count with zero
   failures and no `AF_UNIX path too long`, so `rc 0` is a real run and not an
   early exit.
6. One `PASS`/`FAIL` line per assertion, then `VERDICT:`; every verdict-bearing
   line carries its case id (§11.4.50 comparability).
7. The station is removed on exit through `safe_rm_rf`.

## Related scripts

- `scripts/fastcycle/tests/test_fc_supervisor_unit.sh` — the artifact.
- `scripts/fastcycle/cycle/fc_supervisor.py` — the module the test drives.
- `scripts/custody/probes/live_artifact_probe.sh` — the probe whose live target
  supplies `--artifact` here.
- `scripts/custody/probes/live_items.tsv` — the per-item DATA row for CON-119.
- `docs/scripts/record_custody_pairs.md` — the custody harness guide.

## Last verified

2026-12-08 — RED on the pre-fix test (`ee2c4261^`): `L1` FAIL (exit 1,
`OSError: AF_UNIX path too long`) and `L2` FAIL (no `SUMMARY` line); GREEN on the
current artifact: 4/4 PASS (`SUMMARY pass=140 fail=0 skip=12`). Recorded at
`runtime` class in `docs/qa/custody/CON-119/{red.txt,green.txt}`.
