# test_review_record_gate_authority_mutations_control_rc_red.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2027-01-01 |
| Last modified | 2027-01-01T14:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

RED-first guard for the paired-mutation runner `test_review_record_gate_authority_mutations.sh`. Before the fix the
runner's `run_suites` read an empty control status when `control.rc` was gone (for example a timeout kill had deleted the
scratch directory) and therefore declared every suite "differing", logging a bogus KILLED for a mutant that was never
judged. The runner now refuses: `run_suites` prints a message naming `control.rc` on stderr and returns 2, and the main
loop stops with exit 2 instead of counting a kill.

The runner takes about 15 minutes, so this test never runs it. It extracts the `run_suites` function text from the
runner with `awk` and drives it in a subshell with a scratch directory that has, or lacks, `control.rc`.

## Prerequisites

- `bash`, `awk`, `grep`, `mktemp`.
- The runner `test_review_record_gate_authority_mutations.sh` in the same directory.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_review_record_gate_authority_mutations_control_rc_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every case ok. |
| `1` | A case failed (the refusal is missing or the kill path regressed). |
| `2` | Setup error: runner missing or `run_suites` not found in it. |

## Internal behaviour

- CR1/CR2: no `control.rc` gives a non-zero status, a stderr message naming `control.rc`, and nothing on stdout.
- CR3/CR4: controls. A valid `control.rc` with an equal status stays silent with status 0; a differing status is still
  reported as a kill, so the refusal is not a blanket failure.
- CR5: the main loop captures `run_suites` status (`KILLER=$(...); rc=$?`), because a command substitution would
  otherwise swallow the refusal. This case is a text check of the loop, not an execution of it.
- CR6/CR7: a zero-byte `control.rc` is refused by the ledger check itself (message `control.rc missing or empty`), and a
  `control.rc` that lacks the suite's line is refused with `no control status for <suite>` instead of reading an empty
  status (a vanished ledger mid-suite would otherwise log a bogus KILLED).
- CR8/CR9: end to end. The real runner is copied into a scratch tree whose suites are stand-ins; in CR8 the first suite
  deletes `control.rc` while a mutant runs, so the runner must exit 2 and log the refusal with no KILLED line; CR9 is the
  control (ledger intact, stand-ins never differ: SURVIVED, exit 1). These kill the mutations `[ ! -s` to `[ ! -e`, the
  main loop's `exit 2` dropped, and its status check replaced by `if false`.

## Edge cases

- An empty (zero-byte) `control.rc` is also refused (CR6): it carries no suite statuses.
- The scratch directory is removed on exit and is created under `TMPDIR`.

## Related scripts

- [test_review_record_gate_authority_mutations](test_review_record_gate_authority_mutations.md)
- [run_all](run_all.md)
