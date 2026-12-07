# test_fc_common_red.sh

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

The T007 RED test for `lib/fc_common.{py,sh}` — spec 004-fast-dev-cycles, contract `common-conventions.md`
**C-001..C-004**. It pins the library's behaviour **before T008 implements it**, and it is the origin of the C-001
table every other fastcycle tool is documented against.

Its header is a specification, not a description: because the contract fixes **semantics but not the CLI shape**, the
file declares the shape it chose, explicitly labelled `UNCONFIRMED (contract fixes semantics, NOT the CLI shape) ->
shape chosen here, for the T008 implementer`. That is the honest way to write a RED test whose subject's interface is
underdetermined, and it is why the emitted vocabulary survived into the implementation.

The declared shape (condensed):

| Command | Contract |
| --- | --- |
| `emit --schema S --body-json J [--run-meta-json J] --out PATH [--code N]` | writes a canonical doc (sorted keys, compact, `ensure_ascii=False`); `body_hash = sha256(canonical(body + schema))` **excluding `run_meta`** |
| `--code 0\|1` | writes the file |
| `--code 3` | writes **NO** file, exits `3` |
| `--code 4` | writes the file with `"BLIND": true`, exits `4` |
| `body-hash --doc PATH` | prints `body_hash` recomputed from the doc (excluding `run_meta`) |
| `needle --present L --fabricated L --haystack L` | `0` ok; **`3`** if any present value is missing or any fabricated value is found (C-004 set-member coverage) |
| `determinism-check -- CMD…` | runs CMD twice; `0` equal `body_hash`; **`1`** with a diff on mismatch |
| `require-as-of [--windowed] [--as-of D]` | windowed without `--as-of` ⇒ **`2`** |
| `. lib/fc_common.sh` | defines `fc_body_hash PATH` |

## Prerequisites

- `bash`, `python3`, `mktemp`.
- The library under test at `tests/../lib/fc_common.py` and `.sh` — resolved relative to the test's own directory.
- The `git-env-hermetic` prelude unsets the 14 repository-locating `GIT_*` variables (list = `CL_GIT_SCRUB_VARS`),
  which matters because the determinism cases run arbitrary commands.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_fc_common_red.sh
```

```bash
# the individual shapes, by hand
python3 scripts/fastcycle/lib/fc_common.py needle --present '["x","y"]' --fabricated '["zz"]' --haystack '["x","y"]'; echo "rc=$?"
python3 scripts/fastcycle/lib/fc_common.py needle --present '["x","y"]' --fabricated '["zz"]' --haystack '["x"]';   echo "rc=$?"
```

No flags, no documented environment variables (the suite *unsets* `FC_DETERMINISM_TIMEOUT_S` before it finishes).

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All assertions held — `SUMMARY: <n> pass-lines / FAIL=0 of <N> assertions`. |
| `1` | `FAIL` count non-zero (`[ "$FAIL" = 0 ]` is the terminal statement). |

The codes it **asserts** are the interesting part, and one of them contradicts the later guide:

- **`needle` returns `3`, not `1`, when a needle fails** — both "a present set member is missing" and "a fabricated
  value was found" are asserted as `3`. This is a genuine departure from C-001's `1 = finding` row, and it
  contradicts `docs/scripts/fc_common.md`, which documents a needle failure as exit `1`. The live code
  (`cmd_needle` in `fc_common.py`) returns `3`, matching this test. So the **guide is wrong, not the test** —
  recorded as a documentation defect, and the reason this suite must be read as the authority.
- **`needle --present null` ⇒ `2`, "not 1"** — the type check on the JSON argument is a usage error, and the
  assertion's wording ("2 not 1") shows the distinction was deliberate.
- **`--code 3` writes no file**, which is what makes `3` a self-test code rather than a verdict with a document.
- `--code 4` writes a file flagged `"BLIND": true` — blindness with a document, versus blindness without one.
- `determinism-check` mismatch is **`1`**, so within one library `1` and `3` both mean "something failed" but with
  different provenance. A caller must know which subcommand produced the status.

## Internal behaviour

- `run <subcommand> …` invokes the Python tool and captures `rc`; `chk "<description>" "<0|1>"` records one assertion.
  The summary counts **assertion lines** (`N`), not cases, so `SUMMARY … of N assertions` is the only place the total
  is visible.
- The hash contract is tested from both sides: `emit` writes a doc, `body-hash` recomputes it, and the
  `run_meta` exclusion is asserted by mutation of `run_meta` alone (the same exclusion the shell `fc_body_hash`
  accessor must reproduce — a shell caller inlining its own `sha256sum` would diverge forever without either being
  obviously wrong).
- `needle`'s C-004 **type semantics** are exercised separately: numbers compare by value (`1 == 1.0`), a **bool never
  equals a number**, and a **string never equals a number** — so a needle tested against the wrong JSON type fails
  rather than coincidentally passing. F9 additionally asserts the inputs are type-checked (`needle --present '["x"]'
  --fabricated '["q"]' --haystack '"xyz"'` is refused, because a string is not a set of scalars).
- `determinism-check` runs the command twice and compares `(body_hash, rc)`; the `§FC_DETERMINISM_TIMEOUT_S` variable
  is unset at the end so a later test in the same shell is unaffected.

## Edge cases

- **The CLI shape here is `UNCONFIRMED` by contract**, so a later implementation that chose a different flag name
  would be "not wrong" by the contract yet fail this file. The header's framing (binding on the implementer unless an
  evidenced deviation is recorded) is what makes that a documented decision rather than an accident.
- **`needle` empty-set behaviour returns `3`**, not `2`, even though an empty set is arguably a usage error. It is
  the same bucket as a failed needle, which is defensible (both mean "no usable needle") but indistinguishable by
  status.
- **The determinism cases require the command under test to write to `$FC_OUT`**; a command that writes elsewhere
  makes the comparison vacuous without failing loudly.
- `SUMMARY` counts assertion lines rather than cases, so "pass-lines" and "assertions" are the same number and the
  reader should not read it as a case count.

## Related scripts

- `docs/scripts/fc_common.md` — the guide for the library; note its `1`-for-needle-finding row contradicts both this
  test and the live code.
- `test_fc_common_atomic_backup_collision_r5_regression.sh`,
  `test_fc_common_run_gate_reaped_r5_regression.sh`, `…_r6_regression.sh` — the later regression guards for two
  specific `fc_common` primitives this RED test declared but did not stress.
- `scripts/fastcycle/lib/fc_common.py` — the implementation (`cmd_needle`, `cmd_emit`, `cmd_determinism_check`).
