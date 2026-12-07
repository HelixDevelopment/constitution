# mutation_test_deepwiki.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:05:45Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The mutations](#the-mutations)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The **paired mutation test** the Constitution requires for every load-bearing assertion (§1.1): it proves the
DeepWiki badge engine's own suite can actually fail. A suite nobody has ever watched fail is decoration, not a
gate.

For each of the eleven mutations it does three things, in order:

1. runs the targeted case against a **pristine** copy of `deepwiki.py` and requires it to **pass** (otherwise the
   case is broken and the mutation would prove nothing);
2. applies the mutation to a fresh copy, requiring its anchor to occur **exactly once** — a refactor that moves
   the anchor fails loudly here instead of silently mutating nothing;
3. runs the same case against the **mutated** copy and requires it to **fail**.

A mutation that leaves the case passing means the assertion is not load-bearing. A mutation whose anchor no
longer resolves means this file has drifted from the implementation. Both are reported as failures, never skipped.

The repository itself is never modified: every mutation is applied to a copy under a private temporary
directory.

## The mutations

| # | Mutation | Case that must flip | Property proven |
| --- | --- | --- | --- |
| M01 | unknown prose classified `NOT_INDEXED` | `detect_unknown_prose_is_cannot_determine_not_notindexed` | a null must never become a negative verdict |
| M02 | the `structuredContent` requirement dropped | `detect_positive_without_structured_content_is_cannot_determine` | the INDEXED anchor is structural, not `isError` alone |
| M03 | "Repository not found" read as INDEXED | `detect_notindexed_exit1`, `writer_never_badges_when_not_indexed` | a badge is never written from unverified data |
| M04 | the control needle ignored | `detect_control_needle_blind_blocks_a_negative` | a negative needs a visible positive control (§11.4.273) |
| M05 | single `Accept` type sent | `detect_sends_both_accept_types` | the endpoint answers 406 without both types (measured) |
| M06 | the identifier regex loosened | `detect_three_segment_id_rejected_locally` | `a/b/c` is served NOT-INDEXED, so local validation is the only guard |
| M07 | badge image swapped to `deepwiki.com/badge.svg` | `badge_passes_declared_image_host_rule` | the historical broken-picture defect |
| M08 | the no-op guard removed | `writer_noop_when_already_correct` | an already-correct badge is a byte-identical no-op |
| M09 | duplicate collapse disabled | `writer_collapses_duplicate_badges` | exactly one DeepWiki badge may survive |
| M10 | CRLF normalised away | `writer_crlf_preserved` | line endings are not ours to rewrite |
| M11 | `--offline` opt-out ignored | `writer_offline_makes_no_call_and_skips` | an explicit opt-out touches no network |

M03 and M11 are the two that guard the anti-bluff core: M03 is "a badge from an unverified positive" (the exact
§11.4 PASS-bluff this feature could commit) and M11 is "a silent network call behind a `--offline` flag".

## Prerequisites

- `bash`, `python3` >= 3.10 (stdlib only).
- `scripts/deepwiki/deepwiki.py` and `scripts/deepwiki/test_deepwiki.py` present (checked; exit `64` if not).
- No network. Each mutation re-runs only its own cases, so a full run takes a few minutes, not the full suite
  eleven times over.

## Usage examples

```bash
# full run
bash scripts/deepwiki/mutation_test_deepwiki.sh

# with the "why this matters" line for each mutation
bash scripts/deepwiki/mutation_test_deepwiki.sh --verbose
```

Output is one line per mutation plus a totals line:

```text
  PASS  killed   M01-unknown-prose-read-as-not-indexed        detect_unknown_prose_is_cannot_determine_not_notindexed now FAIL (as required)
  ...
mutation_test_deepwiki: PASS 11/11 mutations killed
```

Exit codes: `0` every mutation killed its case, `1` at least one mutation **survived** (or its anchor drifted),
`64` usage or a missing prerequisite.

A surviving mutation reads:

```text
  FAIL  survived M09-duplicate-collapse-disabled            still PASSING: writer_collapses_duplicate_badges
        why: exactly ONE DeepWiki badge may survive, or the README accumulates duplicates
```

## Edge cases

- **A drifted anchor.** If a refactor changes the anchored text, the occurrence count is no longer exactly one and
  the mutation reports `ERROR ... anchor occurs N times (expected exactly 1) — this file has drifted`. This is the
  intended behaviour: a mutation harness that silently mutates nothing would report a false "all killed".
- **A case that already fails on the pristine library.** Reported as `ERROR ... the case already fails on the
  PRISTINE library`, because a mutation cannot demonstrate anything about a case that was never green.
- **Multiple cases per mutation.** M03 lists two cases and both are required to flip; requiring all of them is
  strictly stronger than requiring one.
- **A mutation that makes the case ERROR rather than FAIL.** Any non-zero exit counts as "flipped": an assertion
  failure and a crash are both evidence the assertion is load-bearing, and the suite treats a crash as a failure
  rather than a silent pass.
- **Partial selection.** There is deliberately no `--only` flag. A mutation suite that can be run for a subset is
  a suite that will be run for a subset.

## Internal behaviour

1. Resolve `HERE` from `BASH_SOURCE`, verify `python3` exists and both inputs are present (else exit `64`).
2. `exec` an embedded Python driver (the heredoc is quoted so the shell cannot re-quote the anchors, which must
   stay byte-exact; `$HERE` is passed as an argument instead).
3. For each mutation: copy the pristine source into `$TMP/<mutation>/deepwiki.py`, run the baseline, apply the
   one-occurrence replacement, run the mutated library through the same case names with
   `test_deepwiki.py --lib-dir`.
4. Remove the temporary tree in a `finally` block and print the totals line last.

## Related scripts

- `scripts/deepwiki/test_deepwiki.sh` — the suite whose assertions this file proves can fail.
- `scripts/deepwiki/deepwiki.py` — the engine being mutated.
- `docs/scripts/mutation_test_deepwiki.md` (this file), `docs/guides/deepwiki_badge.md`, §1.1, §11.4.115.

## Last verified

2026-12-05 — `bash scripts/deepwiki/mutation_test_deepwiki.sh` → `mutation_test_deepwiki: PASS 11/11 mutations
killed` (exit 0).
