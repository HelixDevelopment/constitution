# mutate_tier_legs.py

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

`mutate_tier_legs.py` generates **mechanical single-edit mutants of the `review_record.py` TIER decision
legs** (CON-033 round 5, the structural round; §11.4.274 — deterministic enumeration belongs in a script).

Why it exists, precisely: the sub-clause sweep (`sweep_review_record_subclauses.sh`) flips one `and`/`or`
operand of every decision construct. It **cannot** write the other single-edit mutants a reviewer writes by
hand — a comparison operator swapped, an `in (a, b)` tuple narrowed, `any` → `all`, a returned constant
changed, a whole `if` condition forced, an exception tuple narrowed, a `|` of two mode bits reduced to one.
Rounds 2 to 5 each found such a mutant **by hand** (R2-F2, R3-F1, R3-F2, RV5-A, RV5-C, RV5-D) that no suite
killed. This script generates the whole **class** instead of waiting for the next reviewer.

## Prerequisites

- `python3` with `ast`.
- The `review_record.py` source, plus the tier suites that must kill each mutant.
- A scratch mirror — the real tree is not mutated.

## Usage examples

```bash
python3 scripts/fastcycle/tests/mutate_tier_legs.py scripts/review/review_record.py
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every generated mutant was KILLED, or listed `EQUIVALENT` with a proof. |
| `1` | At least one mutant survived, or an `EQUIVALENT` claim lacked its proof (`UNCONFIRMED:` which of the two the code distinguishes; the header's contract is "killed or listed EQUIVALENT with a proof"). |
| `2` | Usage / unreadable source. |

The header states the acceptance rule as "requires every one to be KILLED or listed EQUIVALENT with a proof" —
the proof requirement is the load-bearing half, since an unproven `EQUIVALENT` entry is how a mutant silently
stops being tested.

## Internal behaviour

Mutations are applied by **AST position**, one site at a time, across the tier decision functions: sub-id
ranges, ACL probe, path components, the resolution chain, owner-only check, owner declaration, path tier,
store tier. Kinds, one per site:

| Kind | Mutation |
| --- | --- |
| `cmp` | one comparison operator of a `Compare` swapped (`==`/`!=`, `<`/`<=`, `>`/`>=`, `in`/`not in`, `is`/`is not`) |
| `bool` | one `and`/`or` operator swapped |
| `not` | one `not` removed |
| `cond` | one `if`/`elif` condition replaced by `True`, and by `False` |
| `const` | a `True`/`False` flipped; an int `n` → `n+1`; a str constant inside a `Compare` gets `"x"` |
| `call` | `any` ↔ `all` |
| `ret` | a returned `(tier, reason)` tuple's tier flipped; `None` → `"mut"`; any other returned expression → `False` and → `True` |
| `tuple` | one element dropped from a tuple used as the right side of `in`/`not in` |
| `exc` | one element dropped from an `except (A, B)` tuple; a single `except E` → `except KeyError` |

- **Every kind yields one mutant per site**, so the catalogue is a cross-product of construct × kind rather
  than a curated list — that is the "generate the class" property the hand-written rounds lacked.
- **`const`'s `n → n+1`** is what catches an off-by-one boundary in a sub-id range, a defect class no
  operand flip can express.
- **`exc`'s `except E → except KeyError`** narrows an error handler; if no suite notices, an error path was
  untested.

## Edge cases

- **A site where the mutation is a no-op** (e.g. flipping a constant that is later overwritten) yields an
  unkillable mutant; this is what the `EQUIVALENT` category exists for, and the header insists it carry a
  proof.
- **The tier suites, not the full suite set, are run** — this script is narrower than the sub-clause sweep,
  which runs the FULL review_record suite set against every mutant.
- **Not covered:** non-tier logic in `review_record.py`. Mutations are confined to the tier decision, so a
  defect elsewhere in the tool needs the sweep or a hand-written mutant.

## Related scripts

- `sweep_review_record_subclauses.sh` — the `and`/`or` operand flipper; this script covers the kinds it
  cannot express. Same mechanism family, complementary mutation grammar.
- `review_record_guard_analyzer.py` — derives the sub-clauses the sweep consumes.
- `scripts/review/review_record.py` — the tool under mutation.
