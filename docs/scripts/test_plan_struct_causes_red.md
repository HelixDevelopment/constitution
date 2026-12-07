# test_plan_struct_causes_red.sh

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

T025 RED baseline (SpecKit-004 "fast-dev-cycles", User Story 1) for the `causes` subcommand of
`plan_struct_check.py`, per contract `plan-research-structural-check.md` **SC-C-001** (FR-002).

Two-sided, like the other RED baselines in this family:

- It proves the tool is **absent today**, verified directly (2026-09-28): `constitution/scripts/fastcycle/verify/`
  exists only as an empty scaffold directory — one `.gitkeep`, no `.py` file — and `plan_struct_check.py`
  exists nowhere in the tree. T046 is the later, separate task that creates it (`tasks.md` line 130).
- It independently proves, via a **self-contained audit instrument that is not the tool under test**, that
  four real, well-formed `research.md`-shaped fixtures genuinely encode the four checks the task names.

The four fixtures are the substance of the file:

| # | Fixture | Role |
| --- | --- | --- |
| 1 | an RC row with **no class** | golden-bad |
| 2 | an **orphan RC with no task** | golden-bad |
| 3 | §2.2 class counts **disagreeing** with §2.1's real tally | golden-bad |
| 4 | the **current, real, live register** at `specs/004-fast-dev-cycles/research.md` | negative control |

Fixture 4 is the reason to trust the other three: the live register has **zero** of these three defects
today, so it is expected to PASS once T046 lands. A RED baseline whose negative control is a hand-written
"good" file can always be satisfied; one whose negative control is the project's own real document cannot.

## Prerequisites

- `bash`, `python3`.
- `specs/004-fast-dev-cycles/research.md` — the live register used as the negative control.
- Fixtures under `tests/fixtures/` for the three golden-bad cases.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_plan_struct_causes_red.sh
```

```bash
# the contract's own documented CLI shape, against the tool today
python3 scripts/fastcycle/verify/plan_struct_check.py causes --doc /nonexistent --out /tmp/x.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Zero failures. |
| `N` | **The status is the failure count** — the file ends `exit $fail`. |

**Flagged as a contract deviation.** With `exit $fail`, two failures exit `2` (C-001: usage/config), three
exit `3` (C-001: self-test failed), four exit `4` (C-001: `BLIND`). Only `0` is unambiguous — and this is the
worst family for the confusion, because the *tool under test* here genuinely uses `0/1/2/4` as a verdict
vocabulary (see Internal behaviour), so a caller cannot distinguish "the census harness found 2 problems"
from "the tool reported a usage error" by status alone.

The file's own `SUMMARY` line is the reliable signal: it prints `control_needle`, `tool_absent`,
`fixtures_verified`, `causes_real_invocation_verified`, `live_register_real_exit0` and `negative_control`
explicitly, ending with `fail=$fail`.

## Internal behaviour

- **Producer ≠ verifier.** The audit instrument that checks the fixtures is self-contained and **not** the
  tool being tested, so a fixture cannot be graded by the code whose contract it encodes.
- The tool's verdict vocabulary, as the file itself describes it: `0` both registers real-exit 0; `1` any
  structural violation (listing each); the golden-bad fixtures must **real-exit 1 with the expected violation
  named on stderr** — never merely "some rc=1 fired". That substring requirement is asserted per fixture in
  the numbered `(9)` assertion block.
- The live register is invoked for real (`TOOL_RC`), and `live_register_real_exit0` in the summary is honest
  about the pre-landing state: it prints `n/a` when the tool is still absent rather than claiming a pass.
- The header reproduces the reproduction command and its failure output, so the gap claim is evidenced rather
  than asserted (§11.4.6).

## Edge cases

- **"NOT exercised" is stated explicitly.** The file's closing note says the negative real-exit-1-with-named-
  violation path is *not* exercised in the pre-landing state — a suite that names its own blind spot.
- **The tool is absent, so most assertions are about fixtures.** A green run before T046 lands means the
  fixtures and the audit instrument are sound, not that `causes` works.
- **Live register drift.** The negative control depends on the real `research.md` staying defect-free; if
  someone edits it into a violation, fixture 4 fails for a reason unrelated to the tool.
- **Exit status.** See the Exit-codes warning.

## Related scripts

- `docs/scripts/plan_struct_check.md` — the tool this baseline predicates.
- `docs/scripts/test_plan_struct_full_red.md` — T178, the `research` and `plan` subcommands.
- `docs/scripts/test_plan_struct_landing_rulediff_red.md` — T156, `landing` and `rule-diff`.
- `docs/scripts/test_plan_struct_triple_red.md` — the `triple` (self-validation) subcommand, ATM-1109.
