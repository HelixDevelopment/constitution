# test_handoff_r11_regression.sh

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

T140 Round 11 review regression guard for `constitution/scripts/fastcycle/orchestration/handoff.py`, covering findings
**`I2`** (an all-fields-missing record was VALID), **`I3`** (a stale `--out` survived a **handled** refusal) and
**`I5`** (the DONE-with-pending rule and the one-phase-skip transition were never exercised by any fixture), plus the
MINOR **`random`** keyword gap.

Every case runs the **REAL tool**; every rule is then **deleted or weakened in a throwaway copy** and the **same case
re-run** — the mutant must give the **wrong** answer while the real tool gives the **right** one. **Negative controls**
(golden-good records) prove no check is a blanket refusal.

The file makes two structural declarations worth noting. **Producer ≠ Verifier (§11.4.240):** the cases are derived
from the round-10 **reviewer's findings text**, not from `handoff.py`'s own code paths — so a case cannot be
"whatever the code happens to do". **`SC2015` justification:** `ok` / `notok` always return 0 (they end in `echo`),
so the `A && ok || notok` idiom can never run both branches; the `# shellcheck disable=SC2015` is attached to a
reason, not a blanket silencing.

## Prerequisites

- `bash`, `python3`, `git`.
- The real `handoff.py`.
- `repo_root()` resolves four levels above the test (`$(dirname "$0")/../../../..`), so the file must stay at its
  current depth.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_handoff_r11_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held; `=== R11 REGRESSION GUARD (handoff.py): ALL CHECKS PASS ===`. |
| `1` | At least one check failed; `FAILURES ABOVE -- see 'NOT ok' lines`. |

C-001-compatible `0`/`1` only.

## Internal behaviour

- **`I2`** — an **all-fields-missing** record previously validated. The assertion is that the validator **refuses** it
  now, and the paired mutant (restore the permissive path) must accept it. A validator that refuses everything would
  satisfy the first half, which is why the golden-good negative controls are load-bearing.
- **`I3`** — the stale-`--out` case, but for a **handled refusal** rather than a crash. This is the complement of
  `test_handoff_r9_regression.sh`'s `_invalidate_stale_out` case: r9 covers the pre-parse **crash** window, r11
  covers a **deliberate** refusal. A fix that only invalidates on the crash path leaves the handled-refusal path
  stale, and the two files exist precisely because a single fix in `main()` would not cover both.
- **`I5`** — the **DONE-with-pending** rule and the **one-phase-skip** transition had **no fixture at all**. A rule
  with no fixture is the "green means unexercised" shape this project records repeatedly; the cases are written from
  the reviewer's findings text so the rule and its test are not the same source.
- The MINOR `random` keyword gap is included because a keyword silently dropped from a record is a data-loss path
  that does not announce itself.
- Each rule is **deleted/weakened in a throwaway copy** and the same case re-run — the mutant must produce the wrong
  answer. A rule whose removal leaves the case green is decoration.

## Edge cases

- **`SC2015` is a real dependency here**: if `ok`/`notok` ever gain a non-zero return, the `&&`/`||` idiom starts
  skipping the `notok` branch and every case silently reports PASS. The disable comment's justification is the only
  thing that documents this coupling.
- The throwaway-copy mutation means the file **writes** to a temp tree and runs the tool from there; a tool that
  resolves its own sibling modules by absolute path may pick up the **real** module instead of the mutant, in which
  case the mutation is a no-op and the case passes for the wrong reason. `UNCONFIRMED:` whether `handoff.py` resolves
  `fc_common` absolutely.
- `I3` (handled refusal) and r9's `_invalidate_stale_out` (pre-parse crash) are two windows of the same class; a third
  window — a crash **after** a fresh document is written — is not covered by either.
- `repo_root()`'s four-level assumption means moving the test file breaks every path silently rather than loudly.
- The cases are derived from findings text, which is the right producer/verifier split — but it also means a finding
  whose text is ambiguous yields an ambiguous case, and nothing here detects that.

## Related scripts

- `scripts/fastcycle/tests/test_handoff_r9_regression.sh` — the stale-`--out` crash window (`_invalidate_stale_out`).
- `scripts/fastcycle/tests/test_handoff_r8_regression.sh`, `_r7_`, `_r6_` — the earlier rounds of the same series.
- `scripts/fastcycle/tests/test_handoff_i4_regression.sh` — the `resume-check` fail-open guard.
- `scripts/fastcycle/orchestration/handoff.py` — the validator, the DONE-with-pending rule and the one-phase-skip
  transition.
