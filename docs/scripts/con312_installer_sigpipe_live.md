# con312_installer_sigpipe_live.sh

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

The LIVE regression guard for CON-312. `hi_push_changed` in
`install_constitution.sh` decided whether a push had happened by grepping the
pre-run and post-run remote marks. The reader was a pipeline into `grep -q` and
the installer runs under `set -o pipefail`: on a mark set large enough that the
writer is still writing when `grep` exits on its first match, the writer dies of
SIGPIPE (141) and pipefail turns the MATCH into a non-match. Two user-visible
consequences follow, and the guard observes both:

1. an UNCHANGED remote reads as "a push happened" — a false refusal;
2. the `Z` fail-closed line (a remote answered but no fingerprint tool exists)
   becomes invisible, so a fail-closed check silently passes — a false PASS.

The defect is a property of a real shell running the real function with a real
pipeline, so the guard sources the DEPLOYED installer under its own documented
`HELIX_INSTALLER_LIB_MODE=1` test switch (only its functions run; nothing is
installed) and reads the function's own answers.

## Prerequisites

- `bash`, `grep`, `yes`, `sha256sum`, `seq`.
- The artifact must define `hi_push_changed` and honour
  `HELIX_INSTALLER_LIB_MODE=1`; otherwise exit 2.
- A host on which a reader that exits first really does leave `141` in
  `PIPESTATUS`. Without that the guard refuses — a zero would be blind.

## Usage examples

```bash
# the artifact the live target installed (what the custody harness invokes)
bash scripts/custody/guards/con312_installer_sigpipe_live.sh \
     --artifact /tmp/constitution-custody-live/CON-312/scripts/install_constitution.sh

# the working-tree installer, for a manual look
bash scripts/custody/guards/con312_installer_sigpipe_live.sh
```

## Edge cases

- **The artifact is absent, unreadable, or does not define `hi_push_changed`** —
  exit 2 before any observation.
- **This host cannot show a SIGPIPE death** — `E0` FAILs and the verdict is a
  refusal, never a PASS.
- **The function is blanket-false** (it reads everything as a push) — `E1` FAILs,
  which voids `L1`: a function that always says "push" would make the defect look
  present for the wrong reason.
- **A small mark set** — the defect does NOT appear: below the pipe buffer the
  whole write fits and the match survives. That is why the guard uses a ~1.4 MB
  mark set, matching the item's own `real_large` leg.
- **Marks the pre-fix function filters out** — the large mark set deliberately
  carries remote-tracking refs with a non-zero fetch count, which is the shape the
  pre-fix inner reader skips.

## Internal behaviour

1. `E0` — control needle: `yes | grep -q y` three times; `PIPESTATUS[0]` must be
   `141` every time.
2. Loads the artifact with `HELIX_INSTALLER_LIB_MODE=1`, re-arms
   `set -uo pipefail`, silences `hi_warn`, and routes `hi_err` to stdout so a
   fail-closed message can be read the way a caller reads it.
3. `E1` — positive needle: a genuinely moved ref must still read as a push (3/3).
4. `L1` — an unchanged remote over 1 468 997 B of marks must never read as a push
   (0/3).
5. `L2` — the `Z` fail-closed line must be seen (3/3) over the same large marks.
6. One `PASS`/`FAIL` line per assertion, then a `VERDICT:` line; every
   verdict-bearing line carries its case id (§11.4.50 comparability).

## Related scripts

- `scripts/custody/probes/live_artifact_probe.sh` — the probe whose live target
  supplies `--artifact` here.
- `scripts/custody/probes/live_items.tsv` — the per-item DATA row for CON-312.
- `scripts/install_constitution.sh` — the artifact.
- `tests/install/test_sigpipe.sh` — the item's post-fix suite (created by the fix,
  so it cannot show the pre-fix RED).
- `docs/qa/installer_sigpipe_2026_11_13/tools/red_harness.sh` — the original
  pre-fix-capable instrument; this guard is the same observation, re-usable
  against a deployed artifact.
- `docs/qa/con-312/VERIFICATION.md` — the item's verification record.
- `docs/scripts/record_custody_pairs.md` — the custody harness guide.

## Last verified

2026-12-06 — RED on the pre-fix installer (`763726e0`, the parent of the fix
`d0a6832f`, sha256 `cbef578f…`): `L1` FAIL 3/3 false pushes and `L2` FAIL 0/3
(the `Z` line invisible). GREEN on the current artifact (sha256 `b49a8ce3…`):
`L1` 0/3 and `L2` 3/3, all four assertions PASS. Recorded in
`docs/qa/custody/CON-312/{red.txt,green.txt}`.
