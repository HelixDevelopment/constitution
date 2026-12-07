# test_run_all_skip77_con262_mutations.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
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

Paired §1.1 mutations for the CON-262 exit-77 handling of `run_all.sh`. Each mutant is a copy of `run_all.sh`
with one edit; `test_run_all_skip77_con262_red.sh` must FAIL on every mutant and PASS on the real file. A
mutant whose edit does not apply is a **FAIL** — no vacuous kill.

This is the proof half of the pair: the RED suite alone could be green against a runner that handles 77 for
the wrong reason.

## Prerequisites

- `sh`, `python3`, the real `run_all.sh` beside the suite, and `test_run_all_skip77_con262_red.sh`.
- `FC_RUN_ALL_UNDER_TEST` points the RED suite at a specific runner; this file sets it to the real file and
  then to each mutant mirror.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_run_all_skip77_con262_mutations.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The real `run_all.sh` passes the RED suite **and** every mutant was killed. |
| `1` | The real file failed the RED suite, any mutant SURVIVED, or any mutant's anchor text did not match exactly once. |
| `2` | `mktemp -d` failed. |

The suite never emits `77` itself even though its subject is the 77 convention.

## Internal behaviour

The mutation list is embedded as pipe-separated `id|edit` rows (`old=>new` exact substrings) and applied with
a Python one-liner that **requires the anchor to occur exactly once** (`if s.count(o)!=1: sys.exit(3)`) — the
structural guarantee against a mutation silently landing nowhere.

| Id | Mutation | Why it must be killed |
| --- | --- | --- |
| **K1** | `trc -eq 0 \|\| trc -eq 77` → PASS | reads 77 as PASS (the original R2-F3 shape) |
| **K2** | the `elif [ "$trc" -eq 77 ]` branch renamed to `7777` | reverts to 77-as-FAIL pre-fix behaviour |
| **K3** | `[ "$skipped" -eq 0 ] \|\| exit 77` → `exit 0` | the runner claims success despite a skipped member |
| **K4** | the skip count line comment-ified | the skip is no longer reported |
| **K5** | `-eq 77` → `-ge 77` | a range is treated as SKIP, not exactly 77 |
| **K6** | skip-exit inserted **before** the fail-exit | a skip beats a real failure |
| **K7** | `skipped=$((skipped + 1))` dropped | a skip is printed but not counted |
| **K8** | `echo "SKIP …"` → `echo "PASS …"` | the label lies |

K5 and K6 are the two that would otherwise pass casual review: `-ge` looks defensive and "skip wins" looks
lenient. Both invert the runner's meaning.

## Edge cases

- A changed line in `run_all.sh` makes the corresponding anchor disappear; the edit then fails to apply and
  the run reports `NOT ok mutant <id>: edit did not apply (anchor text changed)` with exit `1`. That is
  intentional — it forces the mutation list to be maintained alongside the runner.
- The mirrors are built one at a time and removed after each mutant, so no two mutants can contaminate each
  other.
- `FC_TEST_FAILFAST=1` is exported for the RED-suite runs, so a mutant is killed by its first divergent
  assertion only; a mutant that diverges late is still killed but its row output is shorter.

## Related scripts

- `test_run_all_skip77_con262_red.sh` — the RED suite these mutants are run against.
- `run_all.sh` — the file under mutation; never modified in place.
- `test_run_all.sh` — the broader runner self-test (timeouts, empty glob, shebang).
