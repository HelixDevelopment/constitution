# test_doc_header_scaffold.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:36:44Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Behavioural test for `scripts/testing/doc_header_scaffold.py` and, specifically, for its **no-H1 exemption fence**.

§11.4.44 requires every IN-scope document to carry a `**Revision:**` / `**Last modified:**` header. Some documents are
genuine fragments (templates, includes) with no H1 to carry one; the scaffold tool refuses to invent a heading, so
those are covered by a checked-in, justified exemption list. The danger is obvious: an exemption mechanism that
silently swallows NEW documents would let the rule decay into nothing.

## Prerequisites

- `bash`, `python3`.
- A writable temp directory; the suite builds throwaway fixture trees and never touches the repository.

## Usage examples

```bash
bash scripts/testing/tests/test_doc_header_scaffold.sh
```

## Exit codes

| code | meaning |
| --- | --- |
| 0 | every case behaved as required |
| 1 | at least one case failed |
| 2 | harness precondition missing (e.g. no `python3`) |

## Edge cases

The cases that matter, and why:

- **A new no-H1 document that is NOT exempted is still REFUSED.** This is the fence. Without it, adding one exemption
  would quietly extend to everything.
- **A malformed or unjustified exemption row is a CONFIGURATION ERROR (exit 2)** — never "everything exempt".
- **An ABSENT exemption file means zero exemptions**, which is the safe reuse default for another project.
- **A stale exemption row** (naming a document that no longer needs it) is reported, so the list cannot rot.
- **The flag contract is unchanged**: `--check` combined with `--apply` is a usage error; a malformed `--timestamp` is
  a usage error.

## Internal behaviour

Builds a fixture tree per case, runs the real scaffold script against it with `--root`, and asserts exit status plus
the emitted summary counters (`refused-noh1`, `exempt-noh1`, `stale-exempt`). One case is a paired mutation proving
the suite can fail.

## Related scripts

- `scripts/testing/doc_header_scaffold.py` — the tool under test.
- `scripts/testing/doc_header_scaffold_exemptions.tsv` — the closed, justified exemption list it reads.
- `docs/scripts/doc_header_scaffold.md` — the tool's user guide.

## Last verified

2026-12-04 — `bash scripts/testing/tests/test_doc_header_scaffold.sh` → `SUMMARY total: PASS=54 FAIL=0`, `VERDICT: PASS`.
