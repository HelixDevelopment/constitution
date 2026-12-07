# test_limit_class_red.sh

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

T127 RED baseline (SpecKit-004 "fast-dev-cycles", User Story 5 / Phase B) for
`orchestration/limit_class.py` — the file T135 is meant to implement, per `plan.md` T-B06: *"classifies each
death from the real signal: rate-limited (retry-after present) → backoff then resume; weekly/subscription/
spend cap → never retry on that alias, cool it until its stated reset, resume elsewhere; context overflow →
re-dispatch with the governance subset (T-E01), never the same prompt; other → report."*

Unlike `test_limit_class_r*_regression.sh`, a **real contract exists** for this tool:
`specs/004-fast-dev-cycles/contracts/agent-registry-and-handoff.md`'s Components block fixes the CLI verb
(`limit_class.py --signal <raw> --out <class.json>`) and its AR-005 clause fixes the closed class set and exit
codes; `data-model.md`'s `limit_signal` entity fixes the output shape `{class, raw, resets_at}`. The header
notes the deliberate contrast with T109/`tier_route.py`, which had no contract at all — here the file
**borrows those field names and shapes** (the T104/T108 pattern) instead of defining the whole interface
itself.

## Prerequisites

- `bash`, `python3`.
- `fixtures/limit_class/` — 5 fixtures plus its `README.md`, which carries the closed class-derivation rule
  and the provenance discipline. **Read the README before touching this file.**
- The tool is expected to be **absent** initially; step (1) asserts exactly that.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_limit_class_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Zero failures — but note the shape: the file ends `exit $fail`, so the status is the **failure count**. |
| `N` | `exit $fail` — **the number of failures is the exit status**. |
| `2` | `mktemp -d` failed: `NOT ok cannot create temp dir (TMPDIR unusable)`. |
| `130` | The `INT` trap: `rm -rf "$TMP"; exit 130`. |
| `143` | The `TERM` trap: `rm -rf "$TMP"; exit 143`. |

**The `exit $fail` line is a contract deviation and must be called out.** Because the status is the failure
count, a run with two failures exits `2` — C-001's usage/config row — three failures exits `3` (C-001:
self-test failed, no document written) and four exits `4` (C-001: `BLIND`). A CI caller mapping statuses to
C-001 meanings therefore mis-reads a broken test run as a tool verdict. Only `0` is unambiguous. The same
pattern appears in `test_limit_class_place_r5i3_regression.sh`.

`130`/`143` are conventional signal-derived statuses and are honest here, but they too are outside C-001.

## Internal behaviour

The checks, in the file's own order:

- **Absence check** — `orchestration/limit_class.py` (T135) does not exist yet.
- **Four §11.4.273 control needles** — so the fixture and derivation machinery is proven able to see what it
  claims to see.
- **Fixture presence** — 5 fixtures plus `README.md`.
- **Independent re-derivation** — each fixture's `expected_class` is re-derived by this file's **own**
  `derive_class` from raw signal fields alone (§11.4.245, never T135's not-yet-written code) and
  cross-checked structurally against the recorded expectation:

| Fixture | Role | Expected |
| --- | --- | --- |
| `lc_golden_cap_weekly.json` | golden | REAL 2026-09-26 weekly-cap row → `cap` |
| `lc_golden_context_overflow.json` | golden | REAL haiku prompt-too-long row → `context-overflow` |
| `lc_bad_cap_via_429_no_retry_after.json` | **golden-bad** | REAL cap row — correct class is `cap`, **NOT** `rate-limited` |
| `lc_negctrl_rate_limited_retry_after.json` | **negative control** | CONSTRUCTED genuine transient 429 → `rate-limited` (not `cap`) |

- **Self-validation triple discrimination** (§11.4.107(10) / §11.4.201(1)) — the golden-cap,
  golden-context-overflow and negative-control fixtures must derive to genuinely **different** classes,
  proving the oracle is not decoration that always agrees.
- **Paired-mutation self-test** — tasks.md T130's own named mutation for T-B06, *"collapse limit classes into
  one backoff"*: dropping the cap disambiguator (retry-after absence / named reset) is proven live to flip
  `lc_bad_cap_via_429_no_retry_after.json` from the correct `cap` to the **wrong** `rate-limited`.

## Edge cases

- **The golden-bad fixture is the whole design.** A 429 with no retry-after is a *cap*, not a rate limit.
  Any implementation that keys on the HTTP status alone classifies it as `rate-limited` and fails here —
  that is the discrimination the tool must earn.
- **`derived` vs `recorded` expectations must agree.** Two independent computations of the same class; a
  disagreement is a fixture defect, not a tool defect.
- **The tool does not exist yet.** A green run before T135 lands means the fixtures, the derivation rule and
  the mutation proof are sound — not that anything works.
- **UNCONFIRMED:** the interim contract this file defines is binding on T135 only "to turn this GREEN"; the
  header states the exit codes come from AR-005, but the exact CLI surface is borrowed from the contract
  documents rather than re-derived here.
- **Exit status.** See the Exit-codes warning: a nonzero count is not a C-001 code.

## Related scripts

- `docs/scripts/limit_class.md` — the tool this baseline predicates.
- `docs/scripts/test_limit_class_place_r5i3_regression.md` — the first post-implementation guard.
- `docs/scripts/test_limit_class_r6_regression.md` … `…_r11_…` — the later review rounds.
- `docs/scripts/test_io_trace_red.md` — sibling RED baseline using the same absence-check + mechanism-probe
  structure.
