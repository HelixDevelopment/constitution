# dispatch_prefix.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:28:00Z |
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

`dispatch_prefix.py` orders every dispatch prompt as **`[core]` then `[subset]` then `[per-item]`**, always and
unconditionally, so that the second of two same-class dispatches can be served by a provider **cache read**.

A cache read is served only when the byte prefix up to the cache breakpoint is byte-identical to a previously
cached prefix. That is why the ordering is not configurable: there is no correct alternative ordering this
tool produces, so `compose` takes no "order" flag. A caller that wants the broken ordering builds it itself —
the RED test does exactly that with its own `derive_prompt()` oracle rather than asking this tool to misorder
on purpose (§11.4.240 producer ≠ verifier).

Plan task T-E03 / T115. Interim contract: `tests/test_prefix_cache_red.sh` plus `tests/fixtures/prefix_cache/`
— no `contracts/*.md` file names this tool, and `common-conventions.md`'s open-gap list names it explicitly.

## Prerequisites

- `python3`, an ingested transcript DB for `cache-status`.
- For `compose`: `--core`, `--subset`, `--per-item` and `--out`. For `verify-class`: a set of pairs.
  For `cache-status`: `--transcript` and `--msg-id`.

## Usage examples

```bash
python3 scripts/fastcycle/context/dispatch_prefix.py compose \
  --core core.txt --subset subset.txt --per-item item.txt \
  --class-id implement-fix --out prompt.txt
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Success — including `cache-status` reaching the honest **UNMEASURED** state, which is an answer, not a failure. |
| `1` | A finding — a different `core+subset` prefix previously recorded for the same `--class-id`, or `verify-class` seeing two prefixes that differ. |
| `2` | Usage / argument / IO error — a named file missing or unreadable, malformed arguments. |
| `4` | `BLIND` — `cache-status` only: the named `--msg-id` was never found in the ingested transcript, so no state can be reported. |

The `4`-versus-`0` distinction is the subtle one: **found but UNMEASURED is success (`0`)**; **never found is
`BLIND` (`4`)**. Collapsing them turns "we never ingested that message" into "the cache did not help".

## Internal behaviour

- **Tool lists are kept byte-identical within a class.** `compose --class-id` records the composed
  `core+subset` prefix for that class in a small JSON record under `--class-state-dir` (default
  `.dispatch_prefix_classes/` beside `--out`), and a later run for the same class that produces a *different*
  prefix is a finding (`1`). This is the mechanical guard against a per-run tool-list drift quietly
  destroying every cache hit.
- **Writes are atomic** (write-temp-then-rename, §11.4.205(6)), the same pattern the sibling `tier_route.py`
  uses, so a killed run never leaves a truncated prompt.
- **`cache-status` only appends** to its `--db` (created if absent) and never truncates or deletes it;
  `verify-class` is fully read-only. Nothing here edits the class-state of another class.

## Edge cases

- **Two different classes sharing one `--class-state-dir`** are independent records, keyed by class id.
- **The same class run from a different working directory** with the default state dir finds no prior record
  and treats this run as the first — pass `--class-state-dir` explicitly when comparing across checkouts.
- **`--per-item` content that changes per item** is fine and expected; only `core+subset` is pinned.
- **An ingested transcript with no usage rows** yields UNMEASURED (`0`), not `4`.

## Related scripts

- `tokens/transcript_ingest.py` — produces the transcript DB `cache-status` reads; source of the UNMEASURED
  vocabulary.
- `tier_route.py` — sibling context tool, same atomic-write pattern, same open-gap contract status.
- `lib/fc_common.py` — `body_hash` and the canonical emit path this tool's documents follow.
