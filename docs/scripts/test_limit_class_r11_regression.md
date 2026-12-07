# test_limit_class_r11_regression.sh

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

T140 Round 11 review regression guard for `constitution/scripts/fastcycle/orchestration/limit_class.py`,
covering three findings:

| Finding | Defect |
| --- | --- |
| `I1` | `operational` / `near_cap` / `kind` had **zero type validation** and silently **misclassified** an alias |
| `I3` | a **stale `--out` survived a handled refusal** — the caller reads an old document as this run's answer |
| `I4` | AR-005's rule ("a named reset means **cap**, even with a retry-after") and the **timezone-offset preservation** were never pinned by any test; plus the encoded decision for the ambiguous "weekly limit + retry-after + no date" signal |

`I4` is the one that stops this being a bug-fix suite: two of the three items are *behaviour that was already
correct and had no guard*, so any future refactor could have silently changed it. The third is an
**encoded decision** for a signal that is genuinely ambiguous — the test records which way the tool decided,
rather than pretending the ambiguity does not exist.

## Prerequisites

- `bash`, `python3`.
- `scripts/fastcycle/orchestration/limit_class.py`.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_limit_class_r11_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `=== R11 …: ALL CHECKS PASS ===`, preceded by `summary: N check(s) passed`. |
| `1` | Failures above — `see 'NOT ok' lines`. |

Clean `0`/`1` from an explicit `if [ "$fail" = 0 ]` branch.

## Internal behaviour

- **Real tool first, mutant second.** Every case runs the REAL tool; then every rule is deleted or weakened
  in a throwaway copy and the *same* case is re-run, with the mutant required to give the **wrong** answer.
  That is a stronger shape than "the mutant crashes": a deleted validation rule that still happens to
  produce the right answer on this case would be proven non-load-bearing.
- **Negative controls** prove no check is a blanket refusal — for a suite whose subject includes "stale
  `--out` must be invalidated", a check that refused everything would otherwise pass.
- **Canon-root resolution, CON-097:** the script resolves the canon root from **its own location** three
  levels up (`FC_CANON_ROOT`), never as `<consumer root>/constitution`. So the file runs correctly from a
  consumer checkout as well as from the constitution submodule itself.
- **`shellcheck disable=SC2015`** is justified inline rather than blanket-disabled: `ok`/`notok` always
  return `0` (they end in `echo`), so `A && ok || notok` can never run both branches. A reviewer reading the
  disable can check the reasoning instead of trusting it.
- Cases were derived from the round-10 reviewer's findings text and DEC-14/AR-005's wording — producer ≠
  verifier (§11.4.240).

## Edge cases

- **A rule that is correct but also correct when deleted.** The mutant half is what catches this; the real-
  tool half alone would pass.
- **Ambiguous input.** "weekly limit + retry-after + no date" has no uniquely correct answer. The suite pins
  the **encoded decision**; a future change to that decision must change this test, deliberately.
- **Timezone-offset preservation.** Pinned as an I4 item — a `resets_at` that loses its offset is
  distinguishable from one that keeps it only if a test asserts the string form.
- **Chain position.** Round 11 is where this guide set stops; later rounds are not covered by these files.

## Related scripts

- `docs/scripts/limit_class.md` — the tool under test.
- `docs/scripts/test_limit_class_r9_regression.md` — the previous round.
- `docs/scripts/test_limit_class_red.md` — the original RED baseline whose class-derivation rule `I4`
  extends.
- `docs/scripts/test_limit_class_r6_regression.md`, `…_r7_…`, `…_r8_…` — earlier rounds in the same chain.
