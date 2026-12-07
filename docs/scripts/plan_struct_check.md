# plan_struct_check.py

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

`plan_struct_check.py` (5229 lines) performs structural checks over `research.md` / `plan.md` / `tasks.md` and
over the constitution landing (spec-004 "fast-dev-cycles", plan T-H08 / T-A11 re-run; contract
`contracts/plan-research-structural-check.md`; `contracts/common-conventions.md` C-001..C-004;
data-model.md #2 Root Cause, #14; FR-002/003/004/019/022; SC-001/007/008).

It began (T046) with only the `causes` subcommand against research.md's §2.1 register table and §2.2
register-counts table. T159 added `landing` and `rule-diff`; T179 added `research` and `plan`; `triple` was
added afterwards. The header records each landing round explicitly, which is why the file reads as an
accumulated instrument rather than a single-purpose checker.

## Prerequisites

- `python3` (stdlib; the landing/rule-diff paths shell out to `git show` and to `gate_ledger.sh`).
- For `causes`: a research.md carrying a `| RC-` register table with **exactly 11 pipe-split parts** per data
  row (9 data cells plus the empty strings either side of the leading/trailing `|`).
- For `landing` / `rule-diff`: a constitution directory, plus `gate_ledger.sh` resolvable — its absence is
  reported BLIND, not silently empty.
- Optional `--root <dir>` for `triple`.

## Usage examples

```bash
plan_struct_check.py causes --doc research.md --out causes.json
plan_struct_check.py research --log research.md --plan plan.md --out research.json
plan_struct_check.py plan --plan plan.md --tasks tasks.md --causes causes.json --out plan.json
plan_struct_check.py landing --constitution ../constitution --anchors 11.4.240,11.4.250 --out landing.json
plan_struct_check.py rule-diff --constitution ../constitution --base 0d1b9afe --out rule_diff.json
plan_struct_check.py triple --plan plan.md --tasks tasks.md --contracts contracts --out triple.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All checks pass. |
| `1` | Any structural violation, listed by RC id or `CLASS:stated=N,actual=M`, or as a `malformed_row` naming the best-effort-recovered id or the raw line number and text. |
| `2` | Usage error — including an anchor number with no referenced decision record, which is never silently accepted. |
| `3` | The tool's **own** orphan-cause detector, run against a synthetic in-memory fixture *before* `--doc` is read, did not behave as expected — so no honest verdict on the real document is possible until the detector is proven (§11.4.201/§11.4.273). Nothing is written. |
| `4` | BLIND: the document is unreadable, **or** it decodes but contains zero lines starting with `\| RC-` at all. |

Two boundaries are load-bearing. **Exit 1 vs exit 4 for a malformed row:** a line that starts with `| RC-` but
fails to split into a genuine data row still counts as "a row was found" and is reported as a
`malformed_row` **structural violation under exit 1** — only the true zero-`| RC-`-lines-anywhere case is
BLIND. **Exit 3 is a self-test of the instrument, not of the document**, so it precedes any reading of
`--doc`; this is stricter than most fastcycle tools, which reserve `3` for their own self-test only at emit
time.

## Internal behaviour

- **The `--out` document is written on exit 0 AND exit 1** — a finding is still a real, inspectable verdict
  (the `emit --code 1` convention). It is NOT written on exit 2/3/4, per C-001.
- **BLIND is not folded into FAIL.** Line 1687's comment is explicit: when a run's only violation is of the
  un-instrumented class, the honest overall verdict is BLIND (exit 4, `BLIND: true` still emitted) rather
  than a generic FAIL — because a check that has never actually run a propagation gate MUST NOT be able to
  exit 0, and equally must not accuse the document.
- **`triple` consumes `gate_ledger.sh generate`** and treats its own BLIND exit `2` as *this* tool's BLIND
  (exit 4), never as a silently-empty ledger — so a missing ledger tool cannot become a zero-violation pass.
- **`rule-diff` reads the base document via `git show <base>:Constitution.md`** and reports BLIND when
  `git show` faults or when both sides yield zero parseable anchor blocks.
- **Subcommand dispatch is a table**, and any uncaught exception maps to exit 4 with the exception type and
  message on stderr — "an internal error is never a finding (1)" (C-001).

## Edge cases

- **`causes` on a document with a 10- or 12-cell row** produces a `malformed_row` finding, not a crash.
- **`--post-a11`** shifts the register semantics to the post-T-A11 half of FR-002; the same document can
  therefore pass or fail depending on the flag, which is intended.
- **An empty register is BLIND**, so an unpopulated research.md cannot masquerade as a clean run.
- **UNCONFIRMED:** the header does not state what happens when `--anchors` names an anchor that exists but
  whose block is unparseable; the rule-diff BLIND-on-zero-blocks path is the nearest documented analogue.

## Related scripts

- `scripts/fastcycle/lib/fc_common.py` — the canonical emit path, `body_hash` and the `emit --code N`
  convention this tool follows, including the BLIND-with-document case.
- `gate_ledger.sh` — consumed by `triple`/`landing`; its own BLIND is re-exported as this tool's exit 4.
- `scripts/fastcycle/gates/backstop.sh` — the DEC-17 drift gate whose verdict pairs
  `tests/lib/dec17_drift_ref.py` models.
