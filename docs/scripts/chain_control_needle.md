# chain_control_needle.sh — the shared control-needle helper that makes an absence evidence

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-18T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why a bare-literal needle is not enough — three measured traps](#why-a-bare-literal-needle-is-not-enough-three-measured-traps)
- [Carrier decision table and seam scope](#carrier-decision-table-and-seam-scope)
- [Public API](#public-api)
- [Consumed by](#consumed-by)
- [What a wrong result means](#what-a-wrong-result-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A POSIX-sh library (`#!/bin/sh`) mechanising §11.4.201(7)(b): **a null is not evidence until a control
needle proves the instrument can see through the same path.** Every absence a gate reports must cite a
class-matched needle result; a zero with no needle is reported as `INSTRUMENT_BLIND`, never as a clean
artifact.

The reason is stated in the header and is the most important sentence in the file: *a blind instrument and a
genuinely clean artifact return the identical quiet zero*, so "0 hits" alone can never distinguish "the
thing is not there" from "I could not have seen it".

## Why a bare-literal needle is not enough — three measured traps

§11.4.201(7)(b) requires the needle to share the certified query's **load-bearing features**. A literal
needle certifies only the layers a literal crosses. Three traps measured on this host with `ugrep 7.8.4`,
each of which a literal needle sails straight through while the real query dies:

| Trap | Measurement |
| --- | --- |
| **Anchoring** | `^\[PASS\]` counted **1** against a file holding **three** present `[PASS]` verdicts, because two were indented. The answer was an artifact of the anchor, not of the content. |
| **ERE dialect** | `foo\|bar` counted **0** against a file holding both `foo` and `bar`: under ERE `\|` is a LITERAL pipe, so the query searched for a string nobody wrote. `foo\|bar` counted **2**. |
| **Pipeline** | `grep -q X file \| head -1` reports status 0 even when grep found nothing — a pipeline returns its **last** stage's status. |

This is why the same file must provide both a live needle runner (`cn_count`) and the class-matching
predicates (`cn_pattern_class`, `cn_needle_covers`) rather than a single "does the needle match" helper.

## Carrier decision table and seam scope

`cn_count_noncarrier` strips carriers per property, for shell and Go, before counting (`CN_LANG=sh|go`, default by `*.go`). Whole-line and trailing comments, `/* */` bodies and `: <<'DOC'` / `true <<` doc blocks are carriers; text in quotes or raw strings, `${#x}`, `*)` case arms, `*p = f()` dereferences and bodies of other heredocs are code. `CN_SCOPE_FUNC=<name>` limits both needle and query to that shell function's body, so seam identity is part of the instrument and an absent seam is `INSTRUMENT_BLIND`. The self-test carries a fixture for each shape (`CAR-*`, `SCOPE-*`).

## Public API

| Function | Purpose |
| --- | --- |
| `cn_pattern_class` | classify a query by the layers it crosses (anchoring, dialect, quoting, encoding) |
| `cn_needle_covers` | does this needle share the query's load-bearing features? |
| `cn_count` | run a needle and return the count, with the **exit status captured directly, never through a pipeline** |

The direct-status rule is load-bearing: `cn_count` is the one place in the chain gates where a pipeline's
status cannot be mistaken for the command's.

## Consumed by

- the evidence-chain gates `cm_chain_integrity_detects_alteration.sh` and `cm_chain_entry_union_rule.sh`;
- `control_needle.sh`, which **sources** this file rather than forking its pattern classifier (§11.4.251).

## What a wrong result means

1. **A zero reported without a needle citation** — the gate is asserting an absence it never proved
   observable. §11.4.201 requires `INSTRUMENT_BLIND` instead.
2. **A needle that does not share the query's class** — the needle certified a narrower path than the real
   query crosses, so the zero says nothing about the real query (the anchoring and ERE-dialect traps).
3. **A status read through a pipeline** — the rc belongs to the last stage. This is the trap that makes a
   failing probe look successful.

## Related scripts

- `scripts/gates/lib/control_needle.sh` — judges a **recorded** control result; sources this file.
- `scripts/gates/lib/instrument_trap_scan.sh` — the five-class matcher for the same traps, statically.
- `docs/scripts/control_needle.md`, `docs/scripts/instrument_trap_scan.md` — their guides.
- `Constitution.md` §11.4.201(6)(7)(b)(7)(c), §11.4.251.

## Last verified

2026-12-05T05:32:00Z — read directly from `scripts/gates/lib/chain_control_needle.sh` (lines 1–30).
Not executed here.
