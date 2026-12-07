# mechanical/tests/test_mutation_harness.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Cases it asserts](#cases-it-asserts)
- [Output and exit codes](#output-and-exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The test suite for `scripts/mechanical/mutation_harness.sh`. It is organised around the harness's **failure paths**,
because those are where a mutation loop bluffs when run by hand: a mutation that did not apply, a suite that could not
be parsed, a suite that timed out, and an env knob the suite never reads all produce confident, wrong greens.

It is **hermetic**: it builds its own miniature source tree and its own suites, so it makes no claim about, and has no
dependency on, any real project's test harness.

14 test cases, 40 assertions.

## Prerequisites
- `bash`, `md5sum`, `sed`, `timeout`, `mktemp`.
- A writable temp area — the suite creates a miniature tree per case and, in one case, deliberately lets a suite
  write into it.

## Usage examples
```bash
bash scripts/mechanical/tests/test_mutation_harness.sh
bash scripts/mechanical/tests/run_all.sh
```

No arguments and no environment configuration.

## Cases it asserts
- Baseline on an unmutated tree reports `EXPECTED-PASS`, exit `0`.
- A mutation the suite **catches** is `OK`, exit `0`.
- Counts are read **by label**, so the swapped failure order (`3 failed, 55 passed`) is not transposed.
- A mutation the suite does **not** catch is a `VIOLATION`, exit `1` — the §1.1 finding, not a pass.
- A mutation whose `--from` is **absent cannot run** (exit `2`), and is never reported as a green suite.
- A suite with **no parseable summary** cannot run (exit `2`, not `0`).
- A suite that exceeds `--timeout` cannot run (exit `2`), and is **not** a failure result.
- **THE SILENT-GREEN TRAP:** an env knob the suite never reads is **refused** (exit `2`), because a suite that
  ignores the knob grades the *real* tree and returns a green describing code the mutation never touched.
- An env knob the suite **does** read is accepted, and demonstrably redirects the suite.
- Argument validation is `CANNOT_RUN`, never a silent default.
- A suite that **writes into the original tree** (possible only in env-knob mode) is caught, and the **paths are
  named** — a bare "something changed" would not be actionable when the tree belongs to someone else.
- Env-knob mode **warns up front** that the suite executes in the original tree.
- The **source tree is byte-identical after every run above** (§11.4.119) — asserted across the whole suite, not per
  case.
- The harness **reports the fingerprint it verified**, so the identity claim is auditable rather than asserted.

## Output and exit codes
`[PASS]`/`[FAIL]` per assertion, then `40 passed, 0 failed` → exit `0`; any failure → exit `1` with a `Failures:`
block.

## Edge cases
- **This suite is the reason `--env-knob` is trustworthy.** The knob's premise is that the suite stays where it lives
  and is *pointed* elsewhere, so the process runs inside `--tree` and can write there. Measured 2026-09-08: an
  env-knob run rewrote a tracked proof file in a repository under independent review. The up-front warning, the
  post-run detection and the named paths all exist because of that incident.
- **The suite does not use the real repository tree.** A `mutation_harness.sh` run against the repository root was
  measured **failing** on 2026-12-05 (`ERROR: scratch restore was not byte-identical to the pristine copy`) while the
  subsystem form succeeds; the suite's miniature trees avoid that class of interference entirely.
- **A `VIOLATION` (exit `1`) is the expected outcome for a well-designed negative fixture**, so a reader who sees
  `assert_rc 1` should read it as "a mutation the suite failed to catch", not as a broken suite.
- Counted by the §11.4.18 ratchet under the guide name `test_mutation_harness`.

## Internal behaviour
1. Sources `lib/assert.sh`; per case, builds a `mktemp -d` miniature tree with a tiny suite that prints a summary in
   one of the two field orders and, for the write case, writes a file beside itself.
2. Drives the real harness with `assert_rc <expected> bash "$TOOL" --tree … --suite …` and asserts on `LAST_OUT`
   for the verdict word, the `mode=`, `replacements=` and `traps`-related text.
3. After the individual cases, compares the source tree's fingerprint against the value taken before the suite began.
4. `summary` provides the exit status.

## Related scripts
- `scripts/mechanical/mutation_harness.sh` — the tool (see `docs/scripts/mutation_harness.md`).
- `scripts/mechanical/lib/mech_common.sh` — fingerprinting and summary parsing.
- `scripts/mechanical/tests/lib/assert.sh`, `scripts/mechanical/tests/run_all.sh`.
- `Constitution.md` §1.1, §11.4.50, §11.4.119, §11.4.201.

## Last verified
2026-12-05T09:00:00Z — `40 passed, 0 failed`, exit `0`, via
`bash scripts/mechanical/tests/run_all.sh` (`test_mutation_harness.sh rc=0 40 passed 0 failed`).
