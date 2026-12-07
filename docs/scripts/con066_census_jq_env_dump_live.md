# con066_census_jq_env_dump_live.sh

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

The LIVE regression guard for CON-066. `gate_env_census.py` counts the ambient
environment variables a shell program reads. A jq program that dumps the whole
environment — `jq -n "env | keys"` or `jq -n "$ENV"` — reads every ambient
variable at once, but when the program arrives as a DOUBLE-QUOTED argument the
pre-fix census reported nothing at all for it. A gate built on that census can
therefore pass a script that dumps the entire environment.

The census is a static analyser, so "the defect" is its DECISION on an input:
the only honest observation is to execute the DEPLOYED artifact on a real input
file and read the rows it prints. That is the same evidence shape the CON-513 /
CON-514 release-tooling pairs record at `runtime` class. Nothing here is
inferred from the source text — both revisions contain the same jq vocabulary;
only the decision on the double-quoted shapes differs.

## Prerequisites

- `bash`, `python3`, `mktemp`, `sha256sum`.
- `scripts/lib/safe_rm.sh` — the sanctioned delete helper the guard cleans its
  station with (§11.4.287).
- The census runs standalone (standard library only), so no support tree has to
  travel with the deployed artifact.

## Usage examples

```bash
# the artifact the live target installed (what the custody harness invokes)
bash scripts/custody/guards/con066_census_jq_env_dump_live.sh \
  --artifact /tmp/constitution-custody-live/CON-066/scripts/gates/lib/gate_env_census.py

# the working-tree census, for a manual look
bash scripts/custody/guards/con066_census_jq_env_dump_live.sh
```

## Edge cases

- **The artifact is absent, unreadable, or `python3` is missing** — exit 2 before
  any observation.
- **The census exits non-zero on the fixture root** — exit 2: with no run there
  is no observation, and a PASS would be a bluff.
- **The census emits no parsable row at all** — `E0` FAILs and the verdict is a
  refusal: an instrument that cannot see an ordinary read cannot be used to
  claim the jq shapes are missed.
- **The plain read is not reported** — `L2` FAILs, which invalidates `L1`.
- **The carrier file produces a row** — `L3` FAILs: a census that credits
  documentation as a read would make a `L1` row meaningless.
- **Both jq shapes in one file** — the guard keeps them in separate files so one
  cannot mask the other; `L1` names each missed file.

## Internal behaviour

1. Builds a `mktemp` station with four fixture scripts: the two jq dump shapes,
   one plain shell read, and one carrier whose only mention of `env` is inside a
   comment and a single-quoted literal.
2. Runs the DEPLOYED census once over all four:
   `python3 -I <artifact> --root <station>/proj <files>`, capturing
   `<file>\t<variable>\t<class>\t<line>` rows.
3. `E0` — control needle: the census exited 0 and emitted at least one parsable
   row, so it really ran here.
4. `L1` — the defect: both double-quoted jq env dumps must be reported with
   class `jq-env`.
5. `L2` — positive control: the plain shell read `SECRET_PLAIN_READ` is reported
   by both revisions, so the instrument is not blind in this root.
6. `L3` — negative control: the carrier file produces no row, so the census is
   not blanket-reporting the word `env`.
7. One `PASS`/`FAIL` line per assertion, then a `VERDICT:` line; every
   verdict-bearing line carries its case id (§11.4.50 comparability).
8. The station is removed on exit through `safe_rm_rf`; nothing outside it is
   written.

## Related scripts

- `scripts/custody/probes/live_artifact_probe.sh` — the probe whose live target
  supplies `--artifact` here.
- `scripts/custody/probes/live_items.tsv` — the per-item DATA row for CON-066.
- `scripts/gates/lib/gate_env_census.py` — the artifact.
- `tests/gates/test_gate_env_census_jq_regions.sh` and
  `tests/gates/test_gate_env_census_shell_child.sh` — the census's own suites.
- `docs/scripts/record_custody_pairs.md` — the custody harness guide.

## Last verified

2026-12-06 — RED on the pre-fix census (`307e9df7^`, sha256 `71c33c3f…`): `L1`
FAILs with both shapes missed (`jq_dump_keys.sh jq_dump_env.sh`) while `E0`,
`L2` and `L3` pass. GREEN on the current artifact (sha256 `7bf3734c…`): all four
assertions PASS, both shapes reported as `jq-env`. Recorded in
`docs/qa/custody/CON-066/{red.txt,green.txt}`.
