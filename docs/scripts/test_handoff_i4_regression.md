# test_handoff_i4_regression.sh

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

T140 Round 1 (batched Opus-xhigh independent review of SpecKit-004 User Story 5) finding **`I4`** regression guard —
**extended** by Round 2's `I2` + `I3` fixes, Round 3's `R3-I1`, Round 4's `R4-I1`, and Round 5's `R5-I1` + `R5-I2`.
The header documents all five rounds so the guard's own history is legible from the file alone — a nineteen-hundred
line tree of per-round guards is unreadable without that.

`I4`, verbatim from the Round 1 review (recorded in `docs/CONTINUATION.md` ADDENDUM 78):

> "`handoff.py resume-check` fails **OPEN** (non-git-tree deps and a missing `ground_truth_effects.json` are silently
> skipped, reporting `safe_to_resume_without_reverification: true` with no skip recorded — a §11.4.201(6)
> false-null)."

That is the canonical false-null shape: a check that could not measure anything returns the same quiet result as a
check that measured everything and found it clean.

Fixed in `cmd_resume_check` (commit `cf0242a`) by two changes, each of which is a separate assertion here:

- **(a)** an `external_deps` entry whose `kind` is anything **other** than the only re-hashable kind, `git-tree`, is
  now recorded as its own `unverifiable-external-dependency` `unsafe_reasons` entry — with its declared
  `affects_verified` ids added to `facts_needing_reverification` — instead of being silently `continue`d past.
- **(b)** a **missing** `ground_truth_effects.json` sibling is now recorded as its own unsafe reason, so its absence
  is a fact the caller can see instead of an unmeasured silence.

## Prerequisites

- `bash`, `python3`, `git`.
- `fixtures/handoff/` with records exercising a non-`git-tree` dependency and a missing `ground_truth_effects.json`.
- The real `orchestration/handoff.py`.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_handoff_i4_regression.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held. |
| non-zero | At least one check failed; the final statement is `exit $fail`. |

`$fail` is the **failure count** — the family pattern — so `2` and `3` collide with C-001's usage/config and
self-test rows. There is no BLIND path; an absent fixture or tool is a failing assertion.

## Internal behaviour

- `I4(a)` is driven by an `external_deps` entry with a `kind` other than `git-tree`. The assertion is **two-part**:
  the entry appears in `unsafe_reasons` **and** its `affects_verified` ids appear in
  `facts_needing_reverification`. Recording the reason without propagating the affected facts would still let a
  caller conclude "safe", so one half alone is not enough.
- `I4(b)` removes `ground_truth_effects.json` entirely and requires its own distinct unsafe reason — not a
  merged "something unknown" entry, since a caller needs to distinguish "the ground truth is absent" from "a
  dependency's kind is unverifiable".
- The `safe_to_resume_without_reverification: true` value is the thing the guard exists to prevent from being **true**
  in these two fixtures — the assertion is on the value plus the recorded reasons, not on the exit code alone.
- Rounds 2–5's fixes are folded into the same file rather than split out; the header states which round contributed
  which, so a failure in a later-round case is attributable without a separate file per finding.

## Edge cases

- `I4` is a **fail-open** class, and fail-open classes recur: this guard covers the two named paths (non-`git-tree`
  kind, missing ground truth). A third unverifiable dependency shape added later is not covered until a case is
  added — the file reaches five rounds precisely because each review found one more member.
- `affects_verified` being present on the record is assumed; a record that omits it entirely is not exercised here.
  `UNCONFIRMED:` whether an entry with no `affects_verified` becomes an empty propagation or is itself an unsafe
  reason.
- The guard's history is documented in the header, but the **commit hashes** it cites are not re-verified at run
  time — a history rewrite would leave the prose stale while the assertions still pass.
- `exit $fail` count semantics shadow C-001's `2`/`3`.

## Related scripts

- `scripts/fastcycle/tests/test_handoff_red.sh` — the T125 RED baseline for `write` / `validate`.
- `scripts/fastcycle/tests/test_handoff_r6_regression.sh` — the next guard; `_r7_`, `_r8_`, `_r9_`, `_r11_` follow.
- `scripts/fastcycle/orchestration/handoff.py` — `cmd_resume_check`, and `resume`'s unsafe-reason recording.
- `docs/CONTINUATION.md` — ADDENDUM 78 carries the verbatim review text.
