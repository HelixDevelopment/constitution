# covenant_propagation_suite_default_root_test.sh — the SUITE also defaults to the repo root

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:18:43Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [How §1.1 proves it is not decoration](#how-11-proves-it-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

The suite-level sibling of `covenant_propagation_default_root_test.sh`. v72.1
review finding IMPORTANT-1 was that only the *engine* was covered: the
`covenant_propagation_suite.sh` runner could still resolve a cwd-relative root
when invoked with no `--root`.

It ASSERTS: **a no-`--root` suite run from an unrelated cwd prints the same
carrier-set line as an explicit `--root "$REPO"` run.**

It uses a one-row anchors data pack so the check finishes in seconds — the run is
then cut off by `timeout 20`, which is irrelevant to the assertion because only
the first printed line is read.

## Prerequisites

- `bash`, `timeout` (GNU coreutils), `grep`, `mktemp`.
- The suite and the data pack beside it.

## Usage examples

```bash
bash scripts/gates/covenant_propagation_suite_default_root_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | both assertions passed (`# pass=N fail=0`) |
| `1` | an assertion failed (`# pass=N fail=M`) |
| `2` | environment error — `mktemp` failed, or `cd` into the scratch dir failed |

No SKIP code: the dependency is `timeout`, which the harness either has or
reports as an error.

## What a FAIL means, and the top three causes

1. **The suite re-derives the root per gate.** It prints a carrier-set line, so a
   per-gate `..` resolution shows up as a *different* carrier set than the
   explicit-root run. Fix in the suite, not in a wrapper.
2. **The carrier-set line is missing entirely.** Assertion 1 requires exactly one
   `carrier set computed once` line. If the suite's output format changed, update
   this test and the suite together — do not loosen the assertion to a substring
   that a different line could satisfy.
3. **The data pack override is ignored.** The test injects a one-row pack via
   `HELIX_TEST_MODE=1 COVENANT_PROPAGATION_ANCHORS=…`. If the guarded override
   stopped working, both arms run the full family and the comparison becomes
   meaningless (and slow) — the `timeout 20` would then cut both.

## How §1.1 proves it is not decoration

The two arms differ only in `--root`, so they can only agree if the default
resolution is correct; making the default return an unrelated directory makes
them disagree. To confirm the test is not vacuous, temporarily point the explicit
arm at a subdirectory and verify it fails.

Note the `timeout 20`: it deliberately kills the suite after the first line. That
is safe for this assertion and would be wrong for one that needed a verdict; do
not copy the pattern into a gate that reads a summary.

## Control-needle aspect (§11.4.201(7)(b))

The `first()` helper strips `gate_env_override:` chatter and reads only line 1, so
a run that died before computing a carrier set yields an empty string — and
assertion 1 (`exactly one 'carrier set computed once'`) fails rather than
comparing two empty strings as equal. That is the needle: two empty outputs would
otherwise be a false PASS.

## Internal behaviour

Writes a one-row pack to a `mktemp` dir, `cd`s to an unrelated scratch dir, runs
the suite twice (once bare, once with `--root "$REPO"`), captures only the first
non-chatter line of each, compares them, and prints `# pass=N fail=M`.

## Related scripts

- `covenant_propagation_suite.sh` — the runner under test.
- `covenant_propagation_default_root_test.sh` — the engine-level sibling that also
  covers the helper directly.

## Last verified date

2026-12-04 (read against `scripts/gates/covenant_propagation_suite_default_root_test.sh`, 19 lines).
