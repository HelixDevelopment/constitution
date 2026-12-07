# Partial §11.4.40 retest — stopped deliberately, and why

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T23:30:00Z |
| Status | active |

## Table of contents

- [What this is](#what-this-is)
- [Why it was stopped](#why-it-was-stopped)
- [What this record does NOT claim](#what-this-record-does-not-claim)
- [Failures captured (verbatim)](#failures-captured-verbatim)
- [One failure already explained](#one-failure-already-explained)

## What this is

A full-suite retest (`run_full_suite.sh --include-heavy`) was started on commit `0d4a01e0` and STOPPED BY THE
CONDUCTOR at 52 of 703 units. This is the partial record, kept because the failures it found are real.

## Why it was stopped

All 12 failures found in 52 units were in ONE cluster, `scripts/codegraph/tests/` — not scattered. Three of them
(`test_memfloor_mutate.py`, `test_resolve1_mutate.py`, `test_resolve2_mutate.py`) exit **rc=2 with `usage:` output**
when invoked with no arguments, which is the signature of a tool declared as a runnable `entry` in
`config/full_suite_manifest.tsv` when it in fact requires arguments. That is a manifest classification defect, not
a product regression.

Continuing would have spent ~6 hours producing a failure list dominated by one misclassified family. The honest
move was to stop, fix the class, and re-run once — a full retest whose result is predictable is not worth the
wall-clock, and §11.4.40 requires a retest of the FINAL tree, not of a tree we already know fails.

## What this record does NOT claim

No PASS. A stopped retest is not evidence of anything except the failures it captured. The §11.4.40 evidence for
the release must come from a COMPLETE run on the final commit.

## Failures captured (verbatim)

    [28/703] FAIL (rc_1) scripts/codegraph/tests/test_codegraph_mcp_mutations.sh
    [29/703] FAIL (rc_1) scripts/codegraph/tests/test_codegraph_mcp_preflight.sh
    [30/703] FAIL (rc_1) scripts/codegraph/tests/test_codegraph_mcp_preflight_mutations.sh
    [34/703] FAIL (rc_1) scripts/codegraph/tests/test_guard.sh
    [36/703] FAIL (rc_1) scripts/codegraph/tests/test_mcp_readonly_mutations.sh leaked=2
    [38/703] FAIL (rc_2) scripts/codegraph/tests/test_memfloor_mutate.py
    [+ 6 more in the same directory; see run.log]

## One failure already explained

`test_guard.sh` G9 flagged `scripts/codegraph/tests/test_mcpro1_shape.sh:159` for invoking a stock codegraph
binary directly. That line runs `"$DST/bin/codegraph" index` where `DST` is a temp BUILT runner, and the test
ASSERTS that it refuses with exit 78 and the word READ-ONLY. The invocation is the subject under test, so the
guard is producing a false-positive refusal (§11.4.201(1)) — to be resolved with the guard's own documented
inline allow-marker mechanism, not by weakening the guard.
