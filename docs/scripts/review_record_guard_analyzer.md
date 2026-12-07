# review_record_guard_analyzer.py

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

`review_record_guard_analyzer.py` is the **mechanical guard inventory** for `review/review_record.py` (T048
restart, V3 round 4, R4-F3; §11.4.276(C)/(D), §11.4.194(6)(d)).

It exists because round 3's meta-check was too weak: it looked only at `if` statements whose body returned or
appended, inside a **hand-maintained list of 19 functions**, and bound one test case to a **whole compound
condition**. Reviewer mutations R4-A..R4-H then survived in code that list never reached. This module replaces
the hand list with facts derived from the source itself.

## Prerequisites

- `python3` with the `ast` module (stdlib).
- The `review_record.py` source to analyse, readable on disk.
- Every decision construct in the guarded set must already carry an annotation comment — the analyzer reports
  unannotated constructs rather than guessing their intent.

## Usage examples

```bash
python3 scripts/fastcycle/tests/lib/review_record_guard_analyzer.py scripts/review/review_record.py
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The inventory was produced, or the requested subcommand completed (lines 248 and 251). |
| `2` | Usage / unreadable or unparseable source (lines 241 and 253). |
| `3` | A structural precondition the analyzer itself requires was not met (line 246). |

Only `0`, `2` and `3` are emitted. Notably **`3` is a self-test-class failure here, not "self-test failed at
emit time"** as in `fc_common.py`, and `4` (BLIND) is never emitted — so this tool is narrower than C-001 and a
caller cannot distinguish "source unparseable" from "no honest verdict" by code alone.

## Internal behaviour

- **GUARDED SET is derived from the call graph**, not a list: every module-level function reachable from the
  roots `cmd_gate` and `cmd_record`. A function counts as reached when its name is **called or referenced** —
  the "referenced" half is what catches a function passed as `object_pairs_hook`, which a call-only walk
  misses. That single detail is why the round-3 list failed.
- **DECISION CONSTRUCTS, enumerated inside every guarded function**: `if`/`elif`, `while`, `assert`,
  conditional expressions (`x if c else y`), comprehension filters (`[... if c]`), `except` handlers (an error
  converted into an outcome), and boolean-valued `return`s/assignments (`BoolOp`, `Compare`, `not`,
  `isinstance`/`any`/`all`/`hasattr`/`callable` calls).
- **Annotation contract**: each must carry, on the line directly above its statement (or above its `except`
  line), either `# guard: <ID>` or `# not-a-guard: <reason>`. Requiring a *reason* for the negative case is
  what stops a construct being waved away silently.
- **SUB-CLAUSES are decomposed by AST**, not by text: every operand of every `and`/`or` at any depth —
  including inside calls and comprehensions — is one sub-clause; a condition with no `and`/`or` at its root is
  one sub-clause; an `except` handler is one sub-clause. This is the direct fix for round 3's "one test case
  bound to a whole compound condition".
- **MUTANTS are one per sub-clause, applied by AST position**, flipping just that sub-clause: an `and` operand
  becomes `True`, an `or` operand becomes `False` (i.e. removed from its condition), and a root
  `if`/`while`/`assert`/filter condition becomes `False` so the guard never fires. AST-position application is
  what makes the mutants robust against formatting changes.

## Edge cases

- **An unannotated construct** is reported rather than assigned a default — the analyzer refuses to decide
  whether something is a guard.
- **A function reachable only via a decorator or a dynamic getattr** is not in the guarded set;
  `UNCONFIRMED:` whether the reference-tracking heuristics cover every such shape.
- **A construct whose sub-clause mutation is semantically equivalent** (e.g. an operand that is already a
  constant) would produce an unkillable mutant; the analyzer does not itself record equivalents.
- **Not covered:** whether an annotated `# guard:` is *meaningful*. The analyzer proves each sub-clause is
  reachable by a mutant, not that the guard protects the right thing.

## Related scripts

- `sweep_review_record_subclauses.sh` — drives the mutant sweep over the sub-clauses this tool enumerates.
- `review_record_genuine.sh` — the CLI-driving sibling that builds real records for the same gate.
- `scripts/review/review_record.py` — the analysed source.
