# con235_excl_lock_symlink_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Overview

LIVE regression guard for **CON-235**: `--accept-excluded-change` REPLACED a
symlinked excluded-set lock (`config/full_suite_excluded.lock`) instead of
refusing, so an acceptance of the excluded set could be recorded where git
history never shows it.

The defect is a property of the real engine's decision on a real filesystem
object, so the guard imports the **deployed** `run_full_suite.py` as a python3
module and calls `excl_accept` against a real git repository fixture whose lock
is a real symlink, then reads what the engine did to that symlink.

## Prerequisites

- `bash`, `python3`, `git`
- the repository's `scripts/lib/safe_rm.sh` (scratch cleanup, §11.4.287)
- a deployed `run_full_suite.py` (via `--artifact`, or the repository copy)

## Usage examples

```bash
# grade the repository's own engine
bash scripts/custody/guards/con235_excl_lock_symlink_live.sh

# grade the file a live target has installed (the custody-pair invocation)
bash scripts/custody/guards/con235_excl_lock_symlink_live.sh --artifact /tmp/target/scripts/full_suite/run_full_suite.py
```

## Assertions

| Case | Assertion | Polarity |
| --- | --- | --- |
| `E0` | control needle: the artifact declares `class Fatal` and `def excl_accept` | both |
| `C1` | control needle: a REGULAR lock file is ACCEPTED and gains its `# accepted` line | both |
| `L1` | a symlinked lock is REFUSED with exit code 3 naming the symlink; the link survives and the target bytes are unchanged | pre-fix FAIL / post-fix PASS |
| `L2` | a DANGLING symlinked lock is refused too (CON-235: “dangling or not”) | pre-fix FAIL / post-fix PASS |

`C1` is what makes `L1` mean something: without it a refusal could be a broken
harness rather than the symlink branch.

## Edge cases

- The fixture roster must be **committed** — `read_roster()` refuses an untracked
  or HEAD-differing roster, so the station is a real repository with one commit.
- The engine's module import scrubs repository-locating `GIT_*` variables, so the
  fixture's git calls set their own identity explicitly.
- Nothing about the station's temporary path is printed, so three iterations are
  byte-identical (the custody harness requires that, §11.4.50).

## Internal behaviour

One `mktemp -d` station holds the git fixture and the observation program; the
program is invoked once per scenario and prints a single stable
`outcome=ok scenario=… raised=…` line that the shell asserts on.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | every live observation passed |
| 1 | at least one observation failed |
| 2 | the artifact, a dependency or the delete helper is unusable — a PASS would be a bluff |

## Related scripts

- `scripts/custody/probes/live_artifact_probe.sh` + `scripts/custody/probes/live_items.tsv` (the row `CON-235`)
- `scripts/custody/record_custody_pairs.sh` (writes the pair this guard proves)
- `scripts/full_suite/run_full_suite.py` (the subject: `excl_accept`)

## Cross-references

CON-235, the fix commit `480f335c` and its pre-fix revision `480f335c^`;
§11.4.115(F), §11.4.50, §11.4.201(1), §11.4.226, §11.4.289(D), §11.4.292,
§11.4.287.

## Last verified

2026-12-07 — pre-fix `480f335c^` 2 of 4 observations failed (`VERDICT: FAIL`);
current tree `VERDICT: PASS`; three iterations byte-identical.
