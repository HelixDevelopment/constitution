# test_canon_root_rename_con097_mutations.sh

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

`test_canon_root_rename_con097_mutations.sh` holds the paired §1.1 mutations for
`test_canon_root_rename_con097_red.sh` (CON-097). Each mutant is either a **copy of the RED test with one edit**
(run from this directory so its live half reaches this canon), or the **real RED test run against a mutated copy
of the tests** — the "data mutants". Every mutant must make the RED test FAIL.

It is small (49 lines) but it is the proof that the census and the live-rename half are load-bearing rather than
decorative.

## Prerequisites

- POSIX `sh`, `git`, `mktemp -d`.
- The real RED test beside this file.
- `FC_CON097_LIVE_TESTS` respected on both sides, so a narrowed live set is used consistently when building the
  `R5`/`R7` mutants.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_canon_root_rename_con097_mutations.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The real RED test passes **and** every mutant was killed. |
| `1` | The real test failed, or at least one mutant **survived**. |
| `2` | `mktemp -d` failed. |

The control is first and non-negotiable: a mutant sweep whose control is already red proves nothing, so the run
reports `NOT ok real RED test rc=$rc` and fails immediately.

## Internal behaviour

Code mutants are applied as `old=>new` text pairs on a copy placed **beside the real test**, so `$here` resolves
identically and the copy's live half still reaches this canon:

| Id | Mutant |
| --- | --- |
| `R1` | pattern misses the braced form — `${ROOT}`/`${REPO_ROOT}` no longer matched |
| `R2` | pattern too broad — any `/constitution` matched, producing false refusals |
| `R3` | census blind — the `grep` targets `nomatch_*.sh`, so it can never find an offender |
| `R4` | rename precondition lost — the scratch name becomes literally `constitution` |
| `R5` | live half skipped — the test loop becomes `for t in ; do` |
| `R7` | tool-default case dropped — `test_governance_subset_conservative.sh` removed from the loop |

Data mutants run the **real** RED test against a modified tree via `FC_CON097_SCAN_DIR`:

| Id | Mutant |
| --- | --- |
| `D1` | one converted test reverted to `$ROOT/constitution` — the RED test must FAIL *and* name the reverted file |
| `D2` | an empty scan directory — a blind census must not read as clean |

- **`R1` and `R2` bracket the pattern from both sides**: too narrow misses a real offender form, too broad
  refuses legitimate code. A pattern can only be shown correct by killing both.
- **`R3` and `D2` are the false-null guards**, and they are different mechanisms: `R3` breaks the instrument,
  `D2` removes the population. A control needle handles the first; the second needs the population to be
  non-empty, which is why `D2` is a separate mutant.
- **`R4` is the deepest mutation**: with the scratch canon named `constitution`, the live half passes trivially
  and the whole point of the test (a differently-named canon) disappears. Its survival would mean the file only
  ever tests the easy shape.
- **`D1` asserts two things**, not one: the RED test fails **and** its output names the reverted file. A census
  that failed with an unhelpful message would be unmaintainable.
- The mutants file is written to `$tmp/mutants` and the generated copy is cleaned up by the trap
  (`rm -f "$here/.con097_mut_$$.sh"`), so no mutant is left beside the real test.

## Edge cases

- **An anchor that no longer matches** (after an edit to the RED test) would make a mutant a no-op and it would
  "survive" — which the runner reports as `SURVIVED`, correctly failing the sweep rather than silently testing
  nothing.
- **`FC_CON097_LIVE_TESTS` set for only some runs** would make `R5`/`R7` uneven; both sides read the same
  variable.
- **`R2`'s replacement text contains a quoted `'=>`** in the mutants file, which is why the heredoc is quoted
  (`<<'EOM'`) — an unquoted heredoc would expand `$` and corrupt the pattern.
- **Not covered:** mutants for the `live_n >= 5` guard or for the `ALLOW`-row reason requirement; those rows are
  present in the RED test but have no paired mutant here.

## Related scripts

- `test_canon_root_rename_con097_red.sh` — the guarded test; the two files are one mechanism seen from both
  sides.
- `scripts/fastcycle/tests/lib/` — the helper layer the live tests resolve canon through.
