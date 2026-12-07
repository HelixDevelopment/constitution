# test_review_record_red.sh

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

T018 RED test for `review/review_record.py` (spec 004-fast-dev-cycles;
`contracts/review-batch-and-precheck.md` RB-001..RB-007; `data-model.md` §10.1 ReviewVerdictRecord; plan
T-A04; FR-023, SC-009, SC-001).

Its purpose is to pin the finding **classifier** (`mechanical | judgment | false-positive`, the T-A04 class
set) BEFORE T034 implemented it. At authoring time `review_record.py` was absent, so every fixture review
produced no record at all and every `chk` below was expected to FAIL until T034 landed.

The design constraint is stated in the file itself: every assertion reads its expected and observed values
from **files** (the `expected` fixture file, the tool's own `--out` JSON), never from an `if/else` branch
on "does the tool exist yet" — so there is exactly one code path for RED and GREEN (§11.4.115: one source,
two roles). Producer ≠ verifier (§11.4.240): the test and its fixtures were authored by a different task
than the one implementing the tool.

## Prerequisites

- `bash`, `python3`, and `tests/fixtures/review_record/` (the fixture set plus its `expected` files).
- The suite uses `fc_consumer_exit` from `tests/lib/consumer_section.sh`, so consumer-data sections that
  cannot resolve on this host are SKIPPED as sections, not as the whole suite.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_review_record_red.sh
```

The invocation it demands (and therefore pins for T034, absent an evidenced deviation) is:

```bash
python3 $FC/review/review_record.py record --batch batch.json --round 1 \
  --verdict-file verdict.json --tier opus --effort xhigh --out rev.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All fixtures classified as their `expected` file says. |
| `1` | Any check FAILed. |
| `2` | `fc_consumer_exit` rejects a non-integer verdict rc (a caller bug, not a product result). |
| `77` | Every section that ran passed, but at least one consumer-data section was SKIPPED. |
| `130` / `143` | The `INT` / `TERM` traps fired: children reaped, temp dir removed, and the signal's conventional status returned. |

The `77` here is **not** the `SKIP:`-leg convention the review_record regression suites use — it comes from
`fc_consumer_exit`'s section-skip counter, a different mechanism with the same number. Note also that
neither `3` nor `4` is ever emitted by the suite itself, even though C-001 reserves them.

## Internal behaviour

- The classifier signal source is a **fixture design choice**, documented as such and not asserted as the
  only valid implementation: any classifier reaching the same per-fixture verdict satisfies the test.
  - `mechanical` — the finding names a known lint/style rule (`"rule": "SC2086"`, a shellcheck code);
  - `judgment` — a substantive design/architecture concern with no lint rule and no already-fixed marker;
  - `false-positive` — the finding's file+line matches an entry in `precheck.json`'s
    `already-fixed-markers` evidence (DEC-33 "state-temporal misalignment": the code was already fixed by
    the time the reviewer filed the comment).
- `reap_children` is installed on both `INT` and `TERM`, so a Ctrl-C mid-run does not orphan the tool
  subprocess or leak the temp tree.
- The suite deliberately does **not** exercise the tier/effort refusal path (the tool's documented `1`);
  that belongs to `review-batch-and-precheck`'s own suite.

## Edge cases

- Because RED and GREEN share one code path, an absent tool makes every check fail with a "no record
  written" style message rather than a distinct "tool missing" status — intentional, but it means the RED
  state and a genuinely broken classifier are indistinguishable from the exit code alone.
- Three fixtures cannot exercise everything: the closed set's near-misses, `null` values and the
  `finding_layer` axis are covered by `test_review_record_finding_layer_red.sh` instead.
- UNCONFIRMED: the exact `tier`/`effort` values (`opus`/`xhigh`) are this test's choice, matching the pinned
  §11.4.209 substrate; the contract fixes flag names, not those values.

## Related scripts

- `test_review_record_finding_layer_red.sh` — the later, independent `finding_layer` axis.
- `test_review_record_gate_authority_r1_regression.sh` … `_r4_regression.sh` — the authority rounds that
  hardened `gate`/`record` after T034 landed.
- `tests/lib/consumer_section.sh` — provides `fc_consumer_exit` and the section-skip accounting behind the
  `77`.
