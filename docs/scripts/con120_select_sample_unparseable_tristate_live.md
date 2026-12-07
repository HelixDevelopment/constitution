# con120_select_sample_unparseable_tristate_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:33:28Z |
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

The LIVE regression guard for CON-120. `select_sample.py` must classify an item
whose `Opened`/closure `created_at` cannot be parsed as `unparseable` and exclude
it from duration statistics WITH a stated reason. The pre-fix classifier folded
that state into `normal` (`except Exception: return False`), so a corrupt
timestamp was silently kept as a usable duration sample.

Both revisions import cleanly and both exit 0 when the module is merely loaded,
so no exit-code observation can see the defect. The honest observation is to run
the DEPLOYED module as a `python3` process and read the exclusion map its own
`classify_exclusions` returns for a history carrying an unparseable timestamp.

## Prerequisites

- `python3` (3.9+) on `PATH`.
- `--artifact` points at the `select_sample.py` under test; the CON-120 custody
  pair points it at the artifact the live deployment target installed, so the
  DEPLOYED bytes are what runs. When the deployed copy lives outside the
  repository, its sibling `lib/` must travel with it (the row's `mirrors`
  column): the pre-fix revision imports `lib/fc_common.py`.

## Usage examples

```bash
# in place
bash scripts/custody/guards/con120_select_sample_unparseable_tristate_live.sh

# against the artifact a live target installed
bash scripts/custody/guards/con120_select_sample_unparseable_tristate_live.sh \
  --artifact /tmp/constitution-custody-live/CON-120/scripts/fastcycle/cycle/select_sample.py

# the harness form (§11.4.146(D3) runtime pair)
bash scripts/custody/record_custody_pairs.sh --item CON-120 --evidence-class runtime \
  --runtime-probe "env CUSTODY_LIVE_ITEM=CON-120 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

## Edge cases

- **The artifact cannot be loaded** (missing file, syntax error, unresolvable
  sibling import) — exit 2, because a PASS over bytes that never ran would be a
  bluff.
- **The classifier raises** — reported as the defect it is (`CLASSIFY-FAIL`),
  never as an environment error.
- **The unparseable case is only string-matched** — the assertion accepts any
  reason whose text names `unparseable`, so a rewording is not a false FAIL.
- **A normal duration is excluded** — `L3` FAILs, which invalidates `L1`: a
  classifier that excludes everything cannot attribute an exclusion to the
  tri-state.

## Internal behaviour

1. Imports the DEPLOYED artifact by path with `importlib` (no `sys.path` hack,
   no copy of the module).
2. Builds three real `item_history` shapes: an unparseable timestamp, a genuine
   5 s retroactive registration, and a normal one-hour duration.
3. `L1` — the defect: the unparseable item must carry a reason naming
   `unparseable`.
4. `L2` — positive control: the retroactive item is still flagged, so `L1` is
   not a classifier that never flags anything.
5. `L3` — negative control: the normal item stays usable, so `L1` is caused by
   the tri-state.
6. One `PASS`/`FAIL` line per assertion, then a `VERDICT:` line carrying the
   artifact sha256.

## Related scripts

- `scripts/fastcycle/cycle/select_sample.py` — the artifact (`retroactive_state`,
  `UNPARSEABLE_REASON`, `classify_exclusions`).
- `scripts/custody/probes/live_artifact_probe.sh` and
  `scripts/custody/probes/live_items.tsv` — the live target driver and the
  CON-120 DATA row.
- `docs/scripts/record_custody_pairs.md` — the custody harness guide.

## Last verified

2026-12-06 — RED on the pre-fix artifact (`1113e352^`, deployed with its `lib/`
mirror): `L1` FAILs with reason `<none>`, `L2` and `L3` PASS, guard rc 1. GREEN
on the current artifact: all three assertions PASS, guard rc 0. Recorded as a
runtime-class pair in `docs/qa/custody/CON-120/{red.txt,green.txt}`
(red fp `runtime:3f09b8da…`, green fp `runtime:ce14cfa0…`).
