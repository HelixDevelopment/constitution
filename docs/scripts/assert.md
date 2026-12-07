# mechanical/tests/lib/assert.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Exported surface](#exported-surface)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The assertion helpers used by the `scripts/mechanical/tests/test_*.sh` suites. This is a **library**, not a CLI: it
is sourced, has no entry point, and prints nothing until a test calls one of its assertions.

It is deliberately self-contained (§11.4.28). The mechanical tools are inherited **by reference** into projects that
have their own, different test harnesses, so their tests may not depend on any consumer project's harness.

It emits `[PASS]`/`[FAIL]` lines and a summary in the **order-independent shape the tools themselves parse** — which
has the useful side effect that these suites are their own smoke test for `mech_parse_summary`.

## Prerequisites
- `bash` ≥ 4 (uses arrays).
- Source it from the suite:
  ```bash
  source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/assert.sh"
  ```
  (from `scripts/mechanical/tests/test_*.sh`, `lib/` is a direct child of `tests/`.)

## Exported surface
| Symbol | Contract |
| --- | --- |
| `TESTS_PASSED`, `TESTS_FAILED`, `TESTS_FAILURES[]`, `CURRENT_TEST` | counters and the current test name; initialised to `0`, `0`, empty, `(none)` |
| `LAST_OUT` | the combined stdout+stderr of the last `assert_rc` command, so a test can assert on both the exit code and what was printed |
| `it "NAME"` | open a test case: sets `CURRENT_TEST` and prints a bulleted heading |
| `assert_eq WANT GOT [MSG]` | string equality; prints the actual pair on failure |
| `assert_contains HAYSTACK NEEDLE [MSG]` | substring presence |
| `assert_not_contains HAYSTACK NEEDLE [MSG]` | substring absence |
| `assert_rc EXPECTED CMD…` | run `CMD`, compare the exit code, capture output into `LAST_OUT` |
| `summary` | print the final counts; **returns 1** when any assertion failed |

## Usage examples
```bash
#!/usr/bin/env bash
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/lib/assert.sh"
TOOL="$HERE/../await_condition.sh"

it "a satisfied condition exits 0"
assert_rc 0 bash "$TOOL" --until 'true' --timeout 0 --quiet
assert_contains "$LAST_OUT" 'SATISFIED' "outcome word"

it "a timeout is not success"
assert_rc 3 bash "$TOOL" --until 'false' --timeout 0 --quiet
assert_not_contains "$LAST_OUT" 'SATISFIED' "must not claim success"

summary
```

## Exit codes
The library itself defines none. A suite's exit status comes from its last command, conventionally `summary`, which
returns `0` when `TESTS_FAILED` is `0` and `1` otherwise. `scripts/mechanical/tests/run_all.sh` relies on exactly
that: it parses the suite's summary line and treats an unparseable one as an instrument failure (exit `2`).

## Edge cases
- **`_fail` always returns 0.** A failed assertion does **not** abort the suite: every assertion runs and the
  failure is counted, so one run reports every problem rather than the first. Do not add `set -e` to a suite that
  sources this library — it would turn the first failure into a silent stop.
- **`assert_contains` / `assert_not_contains` take the haystack first.** Measured by reading the source: the
  signature is `(haystack, needle, message)`, matched with a shell `case` glob — so the needle is a **glob pattern**,
  and `[`, `*` and `?` in a needle have glob meaning.
- **`assert_rc` writes to `LAST_OUT` as a side effect.** Two `assert_rc` calls in a row leave only the second
  command's output; check `LAST_OUT` immediately after the call you care about.
- **`summary` prints `N passed, 0 failed` on success and `N failed, M passed` on failure** — the same field-order
  flip real harnesses exhibit, which is why the library's parse helper is label-anchored.
- Failure detail is retained in `TESTS_FAILURES[]` as `"<test name> :: <message>"` and reprinted under a `Failures:`
  block, which `tests/run_all.sh` extracts with `sed -n '/^Failures:/,$p'` when a suite reports failures.

## Internal behaviour
- `it` sets state only; assertions do the printing, two spaces into the heading so output nests readably.
- `_pass` increments and prints; `_fail` increments, records, prints, and prints the optional second-line detail.
- `assert_rc` runs the command with `2>&1` into `LAST_OUT` and compares `$?` to the expected code — the exit status
  is captured on the same line as the invocation, so it cannot be clobbered by a later command substitution
  (§11.4.273(g)).
- Everything is written to **stdout**; the suites redirect the whole run to a log that `mech_parse_summary` parses.

## Related scripts
- `scripts/mechanical/lib/mech_common.sh` — the tool-side library this one deliberately does **not** depend on.
- `scripts/mechanical/tests/run_all.sh` — the aggregator that parses each suite's `summary` line.
- `scripts/mechanical/tests/test_*.sh` — the seven consuming suites.
- `Constitution.md` §11.4.28, §11.4.201, §11.4.273 — the anchors.

## Last verified
2026-12-05T09:00:00Z — exercised indirectly by all seven suites:
`bash scripts/mechanical/tests/run_all.sh` → `ALL SUITES: 214 passed, 0 failed`, exit `0`, which is `summary`
returning `0` in every suite and `mech_parse_summary` parsing every summary line.
