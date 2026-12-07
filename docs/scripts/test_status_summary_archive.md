# test_status_summary_archive.sh — behaviour + paired-mutation test of `status_summary_archive.py`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:28:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The test suite for the tool that moves the older entries of a governance carrier's `Status summary` cell
into an on-demand archive so the always-loaded preamble stays small. The tool's only value is that the
move is **lossless, ordered and re-verifiable** — so that is exactly what the suite proves, through the
tool's real command line on a synthetic carrier, and then proves the checks can fail by running them
against deliberately broken copies (paired mutants, §1.1).

A second job in the same suite (2026-10-27) proves the standalone
`tests/independent_lossless_rebuild.py` helper — golden-good plus six negative fixtures plus paired
mutants of the helper — and exercises the **real carriers** `QWEN.md` and `GEMINI.md` of this checkout:
verify, independent figure re-computation, the section anchor staying outside the preamble, an idempotent
re-run, and five corruption mutants on copies.

## Prerequisites

`bash`, `python3`, `sha256sum`, `diff`. Everything is written under a `mktemp` directory removed on exit.
The tool must exist at `../status_summary_archive.py` relative to the suite; a missing tool is an
environment error, not a test failure.

## Usage examples

```bash
bash scripts/amendment_log/tests/test_status_summary_archive.sh
CARRIER_ROOT=/path/to/pre-move/snapshot bash scripts/amendment_log/tests/test_status_summary_archive.sh
```

Exit `0` when every check and every mutant kill passed · `1` when a check failed or a mutant survived ·
`2` on an environment error.

## Edge cases

**Exit `2` is an environment error, kept distinct from a failure.** A missing tool, `python3` or a
temp dir that cannot be created means the suite could not run; reporting that as `1` would file a host
problem as a defect in the tool.

**`CARRIER_ROOT` is what proves the real-carrier section can go red.** Pointing it at a pre-move snapshot
makes the section fail, which demonstrates that section is a check rather than a ritual.

**A surviving mutant names the check it should have killed.** The mutation legs run against copies, so
the real tool is untouched and the message points at the guard rather than at the runner.

**The real carriers are exercised, not only synthetic ones.** The synthetic carrier proves the mechanics;
`QWEN.md` and `GEMINI.md` prove the tool works on the documents it actually runs against, including the
anchor that must stay outside the preamble.

**Idempotency is asserted.** Re-running the archive step on an already-archived carrier must produce the
same bytes, otherwise a nightly run would keep moving text.

## Internal behaviour

The suite builds a synthetic carrier with a known multi-entry `Status summary` cell, runs the tool's real
CLI to move entries, and asserts the resulting archive and carrier with small inline `python3` snippets
that reconstruct the expected text (each snippet exits `0`/`1` on its own comparison). The mutation legs
copy the tool, apply one edit, and require the corresponding check to fail. The real-carrier section runs
verify and the independent figure re-computation against `CARRIER_ROOT`'s documents, then applies five
corruptions to copies and requires each to be detected.

## Related scripts

`scripts/amendment_log/status_summary_archive.py` (the tool under test) ·
`tests/independent_lossless_rebuild.py` (the producer-independent verifier this suite also exercises) ·
`docs/amendment-log/status-summary-agents.md` (the archive the tool maintains).

## Last verified

2026-10-27.
