# test_catchset_compare_red.sh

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

`test_catchset_compare_red.sh` is the T050 RED baseline (SpecKit-004 "fast-dev-cycles", User Story 2) for
`constitution/scripts/fastcycle/gates/catchset_compare.py` and its sibling `gates/gate_audit.py`, per
`contracts/catch-set-comparison-harness.md` and plan.md task T-C00.

It proves the tool is absent today by **genuinely invoking it** (never merely `[ -f ... ]`), and it ships the
full RED-fixtures table — 8 contract rows plus 1 task-line-driven addition — under
`fixtures/catchset_compare/` as real, self-consistent, executable inputs for T064's implementer to consume, per
contract C-005 (self-validation triple).

## Prerequisites

- `bash`, `python3`, `mktemp -d`. No network.
- The fixture corpus under `fixtures/catchset_compare/`.
- Read access to the absent-tool path — the absence check runs against the real path, not a fixture.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_catchset_compare_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every fixture's expected outcome matched (`exit "$fail"` with `fail = 0`). |
| `1` | At least one did not (`failx() { fail=1; }`). |

`fail` is a **capped flag**, not a count, so `exit "$fail"` yields only `0`/`1`. There is no `77` skip path and no
`2`; a missing fixture fails rather than skipping.

## Internal behaviour

The four behaviours tasks.md's own T050 line names are each a fixture:

| Behaviour | Fixture |
| --- | --- |
| (1) golden-good — a defect caught today is recorded caught | `cs_good_equal` |
| (2) golden-bad — a new run **missing** one defect FAILs and **names it** | `cs_bad_dropped_gate` |
| (3) negative control — a run catching **more** PASSes | `cs_negctrl_gained_catch` |
| (4) determinism — two baseline runs identical | (the determinism row) |

- **The negative control is the anti-over-correction guard.** A comparison harness that refuses any difference
  would satisfy (2) and fail (3); catching *more* than the baseline is an improvement and must pass. This is the
  §11.4.201(1) shape applied to a catch-set comparison.
- **(2) must NAME the dropped gate**, not merely exit non-zero — so a harness that reported "some difference
  found" would fail the fixture, which is what makes the output usable by a reviewer.
- **The fixture corpus is proven self-consistent independently of the absent tool**; the RED phase is therefore
  not "everything fails because nothing exists", it is "the fixtures agree with each other while the tool's
  absence is separately demonstrated".
- **8 contract rows plus 1 task-line-driven addition**: the extra row exists because tasks.md's own T050 line
  names a behaviour the contract's table did not, and the file records that provenance rather than folding it
  into the contract silently.
- **`gate_audit.py` is exercised as a sibling**, so the pair is pinned together — a catch-set comparison needs the
  gate inventory to know what "the baseline caught" even means.

## Edge cases

- **A run that catches nothing at all** is a total regression, not a missing-defect case; `UNCONFIRMED:` whether
  a dedicated fixture covers the empty-catch shape.
- **Two baseline runs differing on ordering only** must be identical for the determinism row — a harness that hashes
  an unordered structure could pass or fail depending on iteration order.
- **The absence check must not be satisfiable by a shell accident**, which is why the file mirrors
  `test_affected_set_red.sh`'s rule of refusing to open the nonexistent script directly.
- **Not covered:** the real tool's performance or its behaviour on a live gate suite; every fixture is a toy.

## Related scripts

- `fixtures/catchset_compare/` — the corpus; `cs_good_equal`, `cs_bad_dropped_gate`, `cs_negctrl_gained_catch`
  are the named fixtures.
- `test_affected_set_red.sh` — the sibling RED baseline with the same "invoke, never `[ -f ]`" absence discipline.
- `scripts/fastcycle/gates/catchset_compare.py`, `scripts/fastcycle/gates/gate_audit.py` — the absent tools
  (T064) this baseline pins.
