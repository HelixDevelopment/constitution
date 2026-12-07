# con488_consumer_section_counter_owned_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T19:09:04Z |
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

The LIVE regression guard for CON-488. `consumer_section.sh` adds up skipped
consumer-data sections in `FC_CONSUMER_SECTIONS_SKIPPED` and turns a passing run
with at least one skipped section into the honest SKIP exit 77. The pre-fix
library read that counter straight out of whatever the CALLER had exported, so
the count was inherited state rather than a fact the library owns. Measured in
both directions on the pre-fix artifact: an inherited `-1` plus one real skip
sums to 0 and exits **0** — a run with a skipped section reported as a FULL PASS
— and an inherited `1` with nothing skipped exits **77**, so a complete run can
never pass.

The guard never reads the source: it runs the DEPLOYED library in a real `sh`
process with a real inherited environment and reads the exit status the library
itself produced.

## Prerequisites

- `bash`, `sh`, `mktemp`, `sha256sum`.
- `scripts/lib/safe_rm.sh` — the sanctioned delete helper the guard cleans its
  station with (§11.4.287).
- The artifact must be the section-skip library: the guard sources it and
  refuses (exit 2) unless `fc_consumer_section` and `fc_consumer_exit` exist
  after sourcing.

## Usage examples

```bash
# the artifact the live target installed (what the custody harness invokes)
bash scripts/custody/guards/con488_consumer_section_counter_owned_live.sh \
  --artifact /tmp/constitution-custody-live/CON-488/scripts/fastcycle/tests/lib/consumer_section.sh

# the working-tree library, for a manual look
bash scripts/custody/guards/con488_consumer_section_counter_owned_live.sh
```

## Edge cases

- **The artifact is absent, unreadable, or not the library** — exit 2 before any
  observation; no verdict is invented.
- **`sh` is absent** — exit 2: the library is written for POSIX sh and there is
  no other interpreter that would answer the question.
- **The caller tree cannot be built** — exit 2. The caller fixture is written
  four directory levels below its consumer root, because that is the depth the
  library derives its root from (`dirname "$0"/../../../..`); a shallower
  fixture would make the "present" section look absent.
- **A real skip stops being counted** — `L4` FAILs. That is deliberate: an
  artifact that simply ignored the counter would satisfy `L1` and `L2` while
  reporting every skipped section as a PASS.
- **The library can never pass** — `L3` FAILs, which invalidates `L2`.

## Internal behaviour

1. Builds a `mktemp` station holding a consumer root with a real `specs`
   directory (a section that runs) and no `specs_absent` (a section that is
   genuinely absent), plus a caller script that sources the artifact under test
   and ends with `fc_consumer_exit 0`.
2. `E0` — control needle: sourcing the artifact defines both entry points, so
   the exit status observed below is the library's own decision.
3. `L1` — the false-PASS direction: `FC_CONSUMER_SECTIONS_SKIPPED=-1` in the
   caller's environment plus one real skip must exit 77.
4. `L2` — the false-SKIP direction: an inherited `1` with nothing skipped must
   exit 0.
5. `L3` — positive control: a clean environment with no skipped section exits 0,
   so `L2` is not an artifact that can never pass.
6. `L4` — negative control: a clean environment with one real skip exits 77, so
   the fix did not stop counting real skips.
7. One `PASS`/`FAIL` line per assertion, then a `VERDICT:` line; every
   verdict-bearing line carries its case id (§11.4.50 comparability).
8. The station is removed on exit through `safe_rm_rf`; nothing outside it is
   written.

## Related scripts

- `scripts/custody/probes/live_artifact_probe.sh` — the probe whose live target
  supplies `--artifact` here.
- `scripts/custody/probes/live_items.tsv` — the per-item DATA row for CON-488.
- `scripts/fastcycle/tests/lib/consumer_section.sh` — the artifact.
- `scripts/fastcycle/tests/test_consumer_section_con092_red.sh` and
  `test_consumer_section_con092_mutations.sh` — the library's own suites
  (CON-092 / CON-093, the behaviour this guard must not break).
- `docs/scripts/record_custody_pairs.md` — the custody harness guide.

## Last verified

2026-12-06 — RED on the pre-fix library (`ff5f6e16^`, sha256 `a2c32532…`): `L1`
and `L2` both FAIL (exit 0 for a run with a skipped section; exit 77 for a
complete run), with `E0`, `L3` and `L4` passing. GREEN on the current artifact
(sha256 `419e4be6…`): all five assertions PASS. Recorded in
`docs/qa/custody/CON-488/{red.txt,green.txt}`.
