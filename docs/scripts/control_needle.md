# control_needle.sh — the E4 control-result evaluator: does a recorded certification actually certify its zero?

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:33:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Public API (the contract T216 asserts)](#public-api-the-contract-t216-asserts)
- [Return-code contract](#return-code-contract)
- [What a wrong result means](#what-a-wrong-result-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A POSIX-sh library (`#!/bin/sh`) that evaluates a **recorded** control result — the E4 artifact
`{needle, needle_hits, query_class_match, needle_command}` a producer writes alongside a null finding. Its
question is narrow and exact: *does this recorded certification actually certify the zero it is attached
to?*

It is deliberately **not** a second copy of the live pattern/target scanner. `chain_control_needle.sh`
already owns that layer (`cn_pattern_class`, `cn_needle_covers`, `cn_count`) and this file **sources** it
rather than forking — §11.4.251 refuses the near-identical fork, and a second, drifting copy of the
ERE-dialect classifier is precisely the bug that classifier exists to catch.

| Library | Layer |
| --- | --- |
| `chain_control_needle.sh` | **live** — run a needle NOW over real targets |
| `control_needle.sh` (this) | **recorded** — judge a needle result written earlier |

## Public API (the contract T216 asserts)

| Function | Contract |
| --- | --- |
| `cn_record <out.json> <needle> <needle_hits> <query_class_match> <needle_command>` | write an E4 control result **verbatim from caller-supplied values** |
| `cn_record_live <out.json> <grep-flags> <needle> <query> <target...>` | the **honest** form: actually run the needle through `cn_count` and **derive** `query_class_match` from `cn_needle_covers`, so neither field is a claim the caller simply asserted |
| `cn_evaluate <control_result.json>` | prints `SIGHTED` \| `BLIND` plus a reason; `rc 0` = certifies, `rc 1` = does not |

`cn_record` versus `cn_record_live` is the whole design in two functions. `cn_record` exists for
replay/fixtures and is honest about being a transcription; `cn_record_live` is the one a producer should
prefer, because it removes the two fields a claimant could simply get wrong or invent.

## Return-code contract

| Code | Meaning |
| --- | --- |
| `0` | `SIGHTED` — this control certifies the zero it is attached to |
| `1` | `BLIND` — it does not, and the reason is printed |

The consumer is `cm_control_needle_required.sh` (`CM-CONTROL-NEEDLE-REQUIRED`), whose mutation test flips
`CNR-A3` — the needle-hits comparison — and requires `CNR-A1` (the false-refusal guard) to stay green.

## What a wrong result means

1. **A `SIGHTED` verdict on a bare-literal needle** — the query class was not matched, so the certification
   covers a narrower path than the query crossed. The zero is uncertified while reading certified.
2. **A `BLIND` verdict on a valid control** — the evaluator is over-refusing, which gets the whole needle
   discipline switched off (a §11.4.201(1) FAIL-bluff).
3. **`query_class_match` transcribed rather than derived** — the caller asserted the field via `cn_record`
   where `cn_record_live` was available. That is a claim, not a measurement — the exact §11.4.6 shape.

## Related scripts

- `scripts/gates/lib/chain_control_needle.sh` — the live layer this sources.
- `scripts/gates/cm_control_needle_required.sh`, `cm_control_needle_required_mutation_test.sh` — the gate and its `CNR-A3` proof.
- `Constitution.md` §11.4.201(6)(7)(b), §11.4.251, §11.4.115(F).

## Last verified

2026-12-05T05:33:00Z — read directly from `scripts/gates/lib/control_needle.sh` (lines 1–30). Not executed here.
