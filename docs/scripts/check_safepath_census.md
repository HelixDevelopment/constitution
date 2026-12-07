# check_safepath_census.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:33:00Z |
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

`check_safepath_census.py` is the **census of the trusted-parent rule's path operations**, fail-closed. It reads
`cycle/fc_supervisor.py` and `cycle/baseline_replay.sh` (the files under test) and classifies every operation it
**models**; anything it does not model is a **VIOLATION (exit 1)** until it is added to a table here with its
reason.

That inversion is the design: *the census does not have to recognise a dangerous form in order to refuse it.* A
name-list census is blind by construction to forms nobody thought of, and this one replaces exactly such a list —
round 6's name-list census missed **20 of 24** Python forms and **16 of 32** shell forms (V4 round-6 review §4).
Every one of those 36 is now a needle tagged `[R13CENSUS-*]`.

T048 V4; round 12 finding V4R12-1; round 13 finding V4R13-3 (fail-closed).

## Prerequisites

- `python3`, and the two files under test (overridable with `--sup` / `--br`, or the `FC_SUP_UNDER_TEST` /
  `FC_BR_UNDER_TEST` variables).

## Usage examples

```bash
python3 scripts/fastcycle/tests/check_safepath_census.py
python3 scripts/fastcycle/tests/check_safepath_census.py --sup path/to/fc_supervisor.py --br path/to/baseline_replay.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every operation in scope is modelled and classified as safe. |
| `1` | At least one operation is **not modelled** — a violation until it is added with its reason. |
| `2` | The census could not read its inputs (an unreadable or missing file under test). |

Note the polarity difference from a linter: exit `1` does not mean "found a bug", it means "found something I do
not have a rule for". Treating `1` as noise is precisely how round 6's 36 blind spots accumulated.

## Internal behaviour

- **The scope is a closed list, and a PASS is a statement about that list.** Modelled: every IMPORT; every `os` /
  `os.path` / `subprocess` / `ctypes` / `importlib` attribute; every call of a path-acting method name;
  `getattr` / `eval` / `exec` / `__import__`; the builtin `open()` of `fc_supervisor.py`. For
  `baseline_replay.sh`: every SIMPLE COMMAND, at top level and inside `$( )`, backticks, `<(` `)`, subshells,
  groups, `if`/`while`/`for`/`case` bodies, `trap` actions, `"$BASH" -c '<literal>'`, and the command after the
  `--` of `_fc_run_child`, including through `env` / `exec` / `command`.
- Each modelled entry carries its **reason** inline, so the table is also the argument for why an operation is
  safe — a reader can audit the safety claim, not just the classification.
- The needles are tagged so a specific blind spot can be cited in a review without re-deriving it.

## Edge cases

- **A harmless new construct** (a new `os.path` helper) is `1` on first contact. That is intended: adding one
  line with a reason is the cost of the census's blindness protection.
- **A file with a syntax error** yields `2`, not a partial classification — a half-parsed file would produce a
  misleadingly short operation list.
- **A shell construct split across lines** is handled through the same simple-command extraction the real script
  uses, so line continuations do not hide a command.
- **`--sup` naming a different file** is allowed, which is how the census's own needles are proven against
  fixtures.

## Related scripts

- `scripts/fastcycle/cycle/fc_supervisor.py` — one of the two files under test; owns the trusted-parent rule.
- `scripts/fastcycle/cycle/baseline_replay.sh` — the other.
- `scripts/fastcycle/tests/check_mutation_anchors.py` — the sibling static census for mutation anchors.
