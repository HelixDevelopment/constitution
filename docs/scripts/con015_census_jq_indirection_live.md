# con015_census_jq_indirection_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Overview

LIVE regression guard for **CON-015** (env census F-EC1): the gate env census
disarmed a quoted region whenever the word `jq` appeared anywhere in the file, so
a jq program reached by **indirection** — `"${JQ_BIN:-jq}"`, `cmd=jq; "$cmd"`, an
absolute path, a wrapper function, an array element, a function's stdout, a
pipeline continued on the next line, a variable passed to an unknown command, a
variable never expanded, a generated program file — went unreported, and a
whole-environment jq read (`env |`) inside it left the census silently quiet.

The guard runs the **deployed** `gate_env_census.py` as a real python3 process
over real fixture files and reads the census's own `jq-env` verdict row.

## Prerequisites

- `bash`, `python3`
- the repository's `scripts/lib/safe_rm.sh` (scratch cleanup, §11.4.287)
- a deployed `gate_env_census.py` (via `--artifact`, or the repository copy)

## Usage examples

```bash
bash scripts/custody/guards/con015_census_jq_indirection_live.sh
bash scripts/custody/guards/con015_census_jq_indirection_live.sh --artifact /tmp/target/scripts/gates/lib/gate_env_census.py
```

## Assertions

The census is driven exactly as
`tests/gates/test_gate_env_census_jq_regions.sh` drives it:
`python3 -I <census> --root <fixtures> <fixture>`; a fixture “fires” when the
output contains a `jq-env<TAB>indirect<TAB>` row, and every run must exit 0.

| Case | Fixture | Want |
| --- | --- | --- |
| `N0` | `jq -n 'env \| keys'` — control needle | fire |
| `A1` | `"${JQ_BIN:-jq}" -n 'env \| keys'` | fire |
| `A1b` | `cmd=jq` + `"$cmd" -n '…'` | fire |
| `A1c` | `/usr/bin/jq -n '…'` | fire |
| `A1d` | `run_jq() { jq "$@"; }` + `run_jq -n '…'` | fire |
| `A2` | `args=(-n 'env \| keys')` + `jq "${args[@]}"` | fire |
| `A3` | a function's stdout as the program | fire |
| `A4` | a pipeline continued on the next line with `jq` | fire |
| `A5` | a region in a variable passed to an unknown command | fire |
| `A5b` | a region in a variable that is never expanded | fire |
| `A6` | a generated program file later read by `jq` | fire |
| `Q1` | `python3 -c '…'` golden-FALSE carrier | quiet |
| `Q5` | `bash -c 'env \| sort'` golden-FALSE carrier | quiet |
| `Q6` | a generated non-jq script golden-FALSE carrier | quiet |

`N0` proves the instrument sees jq code at all; `Q1`/`Q5`/`Q6` prove an
“arm everything” engine cannot pass either (§11.4.201(1)).

## Edge cases

- A fixture that the census cannot parse makes the run exit non-zero; the guard
  reports that as a FAIL naming the census's last output line.
- The fixture root is the `--root` the census resolves against, so no path from
  the real repository is scanned.
- No temporary path is printed, so three iterations are byte-identical.

## Internal behaviour

Every case is a heredoc fixture written under one `mktemp -d` station, graded by
`observe`, which tallies PASS/FAIL itself. Fixtures mirror the positives and
golden-FALSE carriers of `tests/gates/test_gate_env_census_jq_regions.sh`.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | every live observation passed |
| 1 | at least one observation failed |
| 2 | the artifact, python3 or the delete helper is unusable |

## Related scripts

- `scripts/custody/probes/live_artifact_probe.sh` + `live_items.tsv` (row `CON-015`)
- `scripts/custody/record_custody_pairs.sh`
- `scripts/gates/lib/gate_env_census.py` (the subject: `census()`)
- `tests/gates/test_gate_env_census_jq_regions.sh` (the fixture source)

## Cross-references

CON-015, the fix commit `e37aa4bd` and its pre-fix revision `e37aa4bd^`;
§11.4.115(F), §11.4.50, §11.4.201(1), §11.4.226, §11.4.273, §11.4.289(D),
§11.4.292, §11.4.287.

## Last verified

2026-12-07 — pre-fix `e37aa4bd^`: 10 of 15 observations failed (all eleven
indirection shapes quiet); current tree `VERDICT: PASS`; three iterations
byte-identical.
