# tests/context/router_unseen.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T23:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Non-gating measurement of the router on the UNSEEN set: 56 prompts with 63 anchor labels written by the round-1 reviewer (`tests/context/unseen/reviewer_r1.json`, sets A unpinned plain, B paraphrase of a pinned rule, C canon words unpinned). The router was not tuned on them. It reports per set the labels found, the prompts fully met, the silent misses (nothing selected and no fallback flagged) and the misses that at least raised the bounded fallback. The labels are one reviewer's judgement, so the recall is a proxy, not ground truth.

## Prerequisites
`python3` (standard library only).

## Usage examples
```bash
python3 -I tests/context/router_unseen.py --root .
```

## Output and exit codes
`met` or `MISS` per prompt (`silent` or `fallback-flagged`) and one `SUMMARY` JSON line. Exit 0 when the set could be read and run, 2 when it could not (BLIND). It never fails on low recall: the number is reported, not gated.

## Edge cases
Current measured numbers: overall 23 of 63 labels = 0.3651; A 0.2308, B 0.1176, C 0.75; 19 silent misses and 15 fallback-flagged misses over 56 prompts. Do not read the golden recall of 1.0 as this number: the golden labels are author-written and the tables were tuned against them.

## Internal behaviour
Runs the router once per prompt (UserPromptSubmit, unknown window) and compares the selected ids (`must`, `should`, `pending`) with the labels.

## Related scripts
[router](router.md), [router_golden](router_golden.md), [shell_allow_cases](shell_allow_cases.md).

## Last verified
2026-12-25: see `docs/qa/ctx_wp3_allowlist/README.md` for the captured runs. PROVISIONAL: independent review owed.
