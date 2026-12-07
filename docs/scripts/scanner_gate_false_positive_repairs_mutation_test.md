# scanner_gate_false_positive_repairs_mutation_test.sh — the §1.1 proof that the false-positive repair suite is not decoration

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:27:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `scanner_gate_false_positive_repairs_test.sh` — the regression suite covering the
repairs made to scanner gates that were **refusing healthy code**.

Each mutant re-introduces **one** of the repaired defects in a private copy of the gates plus their lib, and
the repair suite MUST fail against it. A mutant the suite does not detect means the suite is decoration
(§1.1). The unmutated copy is also run and MUST pass — the **golden-TRUE** control, so a suite that fails on
everything cannot score full marks.

This is the mutation test for *another* mutation-shaped suite, and the double layer is deliberate: the
false-positive repairs were themselves a response to gates that refused correct work, so the thing that must
be proven is that the repairs stay in place. A repair can silently revert in any later refactor, and the only
way to notice is a mutant that puts the old behaviour back.

`m29_lib_symlink_dirs` is the last and most specific case: the mutant makes the scanner follow **symlinked
submodule directories**. Following them changes which files are scanned, and a scan set that silently grows
through symlinks is how a false positive (or a missed file) enters without any rule changing.

## Prerequisites

`bash`, `mktemp -d`, the gates, their lib, and the repair suite `scanner_gate_false_positive_repairs_test.sh`.
**Side effects: a `mktemp -d` sandbox only** — the repository is not touched.

## Usage examples

```bash
bash scripts/gates/scanner_gate_false_positive_repairs_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `META PASS — every mutant killed` (iff every mutant is killed by the suite) |
| `1` | `META FAIL` — a `FAIL <id> SURVIVED: <description>` line names it, or a mutation did not apply |
| `-` | **no environment/BLIND code** |

Two distinct failure messages appear and they mean different things: `FAIL <id> SURVIVED` (the suite missed
the defect) and `FAIL <id>: mutation did not apply` (the sed pattern no longer matches). The second is a
maintenance signal, not a gate defect, but both land on `1`.

## What a FAIL means, and the top three causes

1. **A mutant SURVIVED** — one of the repaired false positives can come back unnoticed. Every consumer of
   that scanner inherits a gate that refuses healthy work, which is a §11.4.201(1) FAIL-bluff.
2. **`m29` survived** — symlinked submodule directories are followed, so the scan set expands through links
   and both false positives and blind spots follow.
3. **`mutation did not apply`** — the sed expression drifted from the gate. Repair the mutant; a case that
   cannot mutate proves nothing.

## Related scripts

- `scripts/gates/scanner_gate_false_positive_repairs_test.sh` — the suite under test.
- `scripts/gates/cm_control_needle_required_mutation_test.sh`, `cm_no_nested_markdown_fence_leak_mutation_test.sh` — the carrier/false-positive discipline these repairs instantiate.
- `Constitution.md` §1.1, §11.4.201(1), §11.4.6.

## Last verified

2026-12-05T05:27:00Z — read directly from
`scripts/gates/scanner_gate_false_positive_repairs_mutation_test.sh` (lines 1–12 and the tail). Not executed here.
