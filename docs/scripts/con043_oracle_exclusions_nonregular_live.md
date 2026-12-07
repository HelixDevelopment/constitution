# con043_oracle_exclusions_nonregular_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Overview

LIVE regression guard for **CON-043** (round 2): the frozen-evidence exclusion
check of `cm_oracle_strategy_named_and_independent.sh` treated ANY path that
exists but is **not a regular file** (`/dev/null`, a directory) as a malformed
list and went **BLIND**, so a caller that named such a path lost the whole
oracle-strategy scan instead of scanning with no exclusions.

The guard runs the **deployed** gate as a real bash process on a real git fixture
root and reads the `ORACLE-VERDICT` line it prints.

## Prerequisites

- `bash`, `git`
- the repository's `scripts/lib/safe_rm.sh` (scratch cleanup, §11.4.287)
- a deployed gate (via `--artifact`, or the repository copy)

## Usage examples

```bash
bash scripts/custody/guards/con043_oracle_exclusions_nonregular_live.sh
bash scripts/custody/guards/con043_oracle_exclusions_nonregular_live.sh --artifact /tmp/target/scripts/gates/cm_oracle_strategy_named_and_independent.sh
```

## Assertions

The gate is invoked as `bash <gate> --root <fixture> --exclusions <path>
--quiet`; its last `ORACLE-VERDICT <VERDICT> …` line and its exit status are the
observation.

| Case | Input | Assertion | Polarity |
| --- | --- | --- | --- |
| `E0` | — | control needle: the artifact prints `ORACLE-VERDICT` and knows `reason=exclusions_malformed` | both |
| `N0` | a genuinely malformed list (two columns) | STILL `BLIND`, exit 2 | both (control needle) |
| `L1` | `--exclusions /dev/null` | NOT `BLIND` (a non-regular path means *no list*; the scan proceeds) | pre-fix FAIL / post-fix PASS |
| `L2` | `--exclusions <directory>` | NOT `BLIND` either | pre-fix FAIL / post-fix PASS |

`N0` is what makes `L1`/`L2` mean something: it proves the verdict branch is
reachable, so “not BLIND” cannot be satisfied by a gate that never checks
anything.

## Edge cases

- The fixture root is a throwaway git repository with one empty commit; it holds
  no oracle candidate test files, so a non-BLIND verdict on it is `SKIP`
  (`topology_unsupported`) and exit 0.
- The gate's own `--quiet` output and its `root=` path are never echoed by the
  guard, so three iterations are byte-identical.
- The pinned list content is deliberately a **malformed** list (two columns), not
  a glob-only one, so `N0` asserts the column-count branch rather than a
  path-shape branch.

## Internal behaviour

`verdict_of` runs the gate in the fixture root and reduces its output to
`<rc>|<verdict>`; `verdict_is_blind` is the only place that decides what BLIND
means (verdict `BLIND` **and** exit 2), so the two polarities cannot drift.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | every live observation passed |
| 1 | at least one observation failed |
| 2 | the artifact, git or the delete helper is unusable |

## Related scripts

- `scripts/custody/probes/live_artifact_probe.sh` + `live_items.tsv` (row `CON-043`)
- `scripts/custody/record_custody_pairs.sh`
- `scripts/gates/cm_oracle_strategy_named_and_independent.sh` (the subject)
- `tests/gates/test_oracle_frozen_exclusions.sh` (the paired exclusion tests)

## Cross-references

CON-043, the fix commit `f8a45dba` and its pre-fix revision `f8a45dba^`;
§11.4.115(F), §11.4.50, §11.4.201(1), §11.4.226, §11.4.289(D), §11.4.292,
§11.4.287.

## Last verified

2026-12-07 — pre-fix `f8a45dba^`: 2 of 4 observations failed (`/dev/null` and a
directory both went BLIND); current tree `VERDICT: PASS`; three iterations
byte-identical.
