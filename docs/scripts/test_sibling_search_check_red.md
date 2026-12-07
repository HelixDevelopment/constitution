# test_sibling_search_check_red.sh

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

T088 RED test, shell half (SpecKit-004, Phase 5 / User Story 3; plan.md T-D03; contract
`closure-refusal.md` CR-004; FR-011, SC-004).

It proves three things about `closure/sibling_search_check.sh` **before** T096 implements it:

- **(A)** the tool is genuinely absent today — measured, not assumed (§11.4.6):
  `constitution/scripts/fastcycle/closure/` is confirmed to hold nothing but `.gitkeep`;
- **(B)** the underlying MECHANISM the real tool will validate artefacts of — a grep-style search plus a
  control-needle proof that the search genuinely works — is itself sound on this host, proven by a REAL grep
  against a REAL known-present symbol in this repo (§11.4.273: "the path is part of the instrument");
- **(C)** once T096 lands, invoking the real tool through the SAME shared self-validation harness
  (`lib/triple_harness.sh`, C-005) against the 5 fixtures under `fixtures/sibling_search_check/` produces each
  scenario's expected outcome — self-flipping from RED to GREEN with no edit to this file.

The contract requirement CR-004 is: *"Every Bug closure requires a valid SiblingSearchArtefact … Absent or
invalid ⇒ REFUSED(missing: sibling-instance search)"*.

## Prerequisites

- `sh`, `grep`, and `lib/triple_harness.sh` plus `fixtures/sibling_search_check/` (README included, which
  documents the assumed CLI contract).
- No network. The suite's own grep needle targets a symbol that exists in this tree, so a trimmed checkout
  could break (B) for reasons unrelated to the tool.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_sibling_search_check_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All checks held (or, in the RED state, the RED baseline was confirmed as documented). |
| `1` | Any check failed, or the tool is absent in a way the file does not expect. |

The harness's own statuses, which the suite asserts, are `0` for all-expected, `1` for a scored mismatch, and
`2` for "harness cannot run" (e.g. `bad --tool`). The suite emits only `0`/`1` itself and has no SKIP path.

## Internal behaviour

- **(A)** is a directory-content check, not a bare `[ -f ]`: the file explicitly notes that a
  directory-existence test would be a §11.4.201 false-positive refusal.
- **(B)** runs `grep` for a known-present symbol and requires a hit; a zero-hit result is only trustworthy
  after that needle.
- **(C)** drives `lib/triple_harness.sh --tool <exe> --fixtures <dir>` over the fixture classes
  `golden-good/`, `golden-bad/`, `negative-control/`, each with an `input` file, expecting rc `0`, non-zero,
  and `0` respectively. Each golden-bad variant must be refused, and the harness prints one JSON object per
  fixture.
- The **assumed CLI contract** for `sibling_search_check.sh` is UNCONFIRMED by the contract text — neither the
  contract nor `data-model.md` §6.4 names an argv shape — so it is DEFINED here and in the fixtures README,
  binding on T096's implementer unless an evidenced deviation is recorded (§11.4.6).

## Edge cases

- If the tree is a sparse checkout without the symbol (B) greps for, the needle fails and the suite reports
  `1` — blindness would otherwise be indistinguishable from a missing tool.
- The fixtures README is the real contract for the argv shape; reading this suite alone is not enough to
  implement the tool.
- This is the shell half of a two-language RED pair (see tasks.md T088): the Go half is
  `scripts/workable-items/cmd/workable-items/fastcycle_sibling_search_test.go`.

## Related scripts

- `lib/triple_harness.sh` — the shared harness all five fixtures run through.
- `test_triple_harness_red.sh` — the harness's own self-test.
- `test_shipped_workable_items_us3_red.sh` — the shipped-binary counterpart for the same US3 seam.
