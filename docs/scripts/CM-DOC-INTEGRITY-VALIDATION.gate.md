# CM-DOC-INTEGRITY-VALIDATION.gate.sh — reference pre-build gate stub for the doc-integrity validator

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:42:00Z |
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

A self-contained **reference implementation** of the pre-build gate that a consumer pastes into its
`pre_build_verification.sh`. It asserts five design invariants:

1. the `doc_integrity` module exists **and** the binary builds;
2. `doc-integrity selfcheck` exits 0 — the golden fixtures are wired, which is the anti-bluff
   self-validation;
3. the export seam (`sync_all_markdown_exports.sh`) contains the `doc_integrity_gate.sh` /
   `doc-integrity verify` invocation literal;
4. the consumer checkset exists and parses;
5. `doc-integrity verify <checkset>` over the **live** doc-set exits 0, or the failure is surfaced.

Invariants 3–5 depend on consumer wiring — a seam edit plus a checkset authored by the data stream.
Until that lands, the stub reports those as **PENDING** (honest) and never as a fake PASS. That is the
whole reason the file is shipped as a stub rather than an assertion: a gate that claims 5/5 on a
consumer that has not wired anything is the bluff this family exists to remove.

## Prerequisites

`go` 1.21+ and the `doc_integrity` module in the same tree (the gate resolves the module directory as
the parent of its own `wire/` directory). `bash`.

## Usage examples

```bash
bash scripts/doc_integrity/wire/CM-DOC-INTEGRITY-VALIDATION.gate.sh
bash scripts/doc_integrity/wire/CM-DOC-INTEGRITY-VALIDATION.gate.sh .atmosphere/doc_integrity/checkset.yaml .
```

Exit `0` when every **applicable** invariant passes; `1` when a hard invariant fails.

## Edge cases

**PENDING is not PASS.** A consumer with no checkset and no seam edit gets PENDING on 3, 4 and 5 and
the run still exits 0 for 1 and 2 — the report distinguishes them, and a caller reading only the exit
code will overstate what was proven. Read the per-invariant lines.

**Arguments are positional and both optional.** The first is the checkset path, the second the
repository root; the root defaults to the current directory, so the gate can be run from anywhere the
paths are still correct.

**An unbuildable module is a hard failure.** Invariant 1 includes the build, because a module that
exists but does not compile fails every downstream assertion for an unrelated reason and would
otherwise look like a checkset problem.

## Internal behaviour

The script resolves its own directory (`BASH_SOURCE`) and the module directory above it, then evaluates
each invariant in order, short-circuiting only where a later invariant depends on an earlier one. It
does not build the binary a second time for invariant 5 — the build from invariant 1 is reused. The
seam literal check greps the export script for the invocation string rather than importing anything
from it, because the seam is a shell file the gate must not execute.

## Related scripts

`doc_integrity_gate.sh` (the seam the consumer wires, which this gate checks for) · the
`doc_integrity` module · `scripts/testing/sync_all_markdown_exports.sh` (the export seam).

## Last verified

2026-11-02.
