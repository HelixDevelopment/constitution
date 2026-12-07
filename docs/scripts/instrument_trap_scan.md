# instrument_trap_scan.sh — matchers for the five measured instrument-trap classes

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:41:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The five classes, each measured on this host](#the-five-classes-each-measured-on-this-host)
- [Consumed by](#consumed-by)
- [What a wrong result means](#what-a-wrong-result-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A POSIX-sh library (`#!/bin/sh`) providing matchers for the five **measured** instrument-trap classes
(T220, §11.4.201(7)(c) "the path is part of the instrument").

**Why it exists:** each class below returns a **clean, confident, wrong** answer **without crashing**. That
is what makes them invisible to every other layer — §11.4.1's script-bug clause only catches a crash, and
§11.4.67's parse check only reads the file at parse time. Nothing in the toolchain notices an instrument
that silently could not see, so it has to be matched for **by name**.

## The five classes, each measured on this host

| Matcher | The trap | Countermeasure |
| --- | --- | --- |
| `trap_pipeline_exit_status` | `( exit 1 ) \| cat; echo $?` → `0`. The rc belongs to the **last** stage, so a probe piped into a pager reports the **pager's** success | capture the rc from the command itself, or read `PIPESTATUS` |
| `trap_relative_date_predicate` | `find` here is **bfs 4.1.1**: `-newermt '-1 day'` → rc `1` "Invalid timestamp"; behind `2>/dev/null \| wc -l` that reads as `0` and "nothing changed" is believed | an **absolute** timestamp |
| `trap_inverted_match` | `grep -qv alpha f` → rc `1` on a file that **does** hold a non-matching line; `-q` + `-v` reports the wrong status whenever any line matches | `grep -cv` + a **count** compare |
| `trap_query_class_mismatch` | a **bare-literal** needle crosses fewer layers than an ERE query, so it certifies a zero the query never really searched for | a class-matched needle (`chain_control_needle.sh`) |
| `trap_greedy_display_transform` | a greedy display transform, where the displayed value differs from the measured one — the matcher body carries the exact shape | display the raw measurement, never a transformed rendering |

The pattern across all five is the same: a tool's answer is trusted without checking that the **path** could
have produced a correct answer. `§11.4.201(7)(c)`: *the path is part of the instrument.*

## Consumed by

- `cm_instrument_trap_scan.sh` (`CM-INSTRUMENT-TRAP-SCAN`) — the gate that runs these matchers over a repo;
- `scripts/testing/anti_slop/us2_trap_scan_red.sh` — the RED test whose per-class assertions
  `cm_instrument_trap_scan_mutation_test.sh` mutates.

**The library deliberately carries no env-var suppression knob.** A scanner that can be blinded by an
environment variable **is the defect it exists to detect**, so the only way to disable a matcher is to edit
code — which is also why the mutation test edits rather than switches off, and why it targets class 5 rather
than class 3 (class 3 is the control needle's own path, so removing it blinds the scanner entirely and
proves nothing attributable).

## What a wrong result means

1. **A matcher not firing on its own fixture** — the class is present in the tree and reported clean. Every
   measurement made through that path is void.
2. **A matcher firing on innocent code** — a false-positive refusal (§11.4.201(1)), which gets the scan
   disabled and restores the original blindness.
3. **A suppression knob appearing** — the scanner can then be turned off in CI, which is worse than absent
   because it still reports a verdict.

## Related scripts

- `scripts/gates/cm_instrument_trap_scan.sh`, `cm_instrument_trap_scan_mutation_test.sh` — the gate and its §1.1 proof.
- `scripts/gates/lib/chain_control_needle.sh` — the live needle layer for class 4.
- `docs/guides/shell_instrument_footguns.md` — the standing reference catalogue these classes come from.
- `Constitution.md` §11.4.201(7)(c), §11.4.273, §11.4.1, §11.4.67.

## Last verified

2026-12-05T05:41:00Z — read directly from `scripts/gates/lib/instrument_trap_scan.sh` (lines 1–30). Not
executed here.
