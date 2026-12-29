# guard-review-precheck — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-28 |
| Last modified | 2026-12-28 |
| Status | active |

## Overview

A PreToolUse guard that refuses a reviewer dispatch (Agent or Task whose description or subagent type mentions review) unless its prompt carries `PRECHECK-RECEIPT: <receipt.json> HEAD: <40-hex sha>` and that receipt verifies green for that head. It is seam (b) of work package S3. **Shipped, not registered**: no settings file is edited by this repository; registering it is operator decision D7.

## Usage

Claude Code runs it with the tool call as JSON on stdin. Exit 0 allows; exit 2 blocks and the reason goes to stderr. Environment: `PRECHECK_DISPATCH_BYPASS=<reason>` allows with an audited line on stderr (for a dispatch that reviews no repository head).

## Inputs

The JSON payload; the receipt file named in the prompt; `scripts/review/precheck.sh verify`.

## Outputs

Exit status and one stderr message. Nothing is written.

## Side effects

None.

## Dependencies

`python3` (payload parsing; if absent a review dispatch is refused as BLIND), `bash`, `scripts/review/precheck.sh`.

## Honest boundary

The match on the word "review" is wide on purpose: a false positive costs one cited receipt. The hook proves a green receipt exists for the cited head, not that the dispatch reviews that head and not that the receipt is unforged. Without it registered, the engine seam (`pr_precheck_gate`) still refuses to record a review. Guide: [precheck receipt guide](../guides/precheck_receipt_guide.md).

## Evidence

`scripts/hooks/test_guard_review_precheck.sh` (11 assertions) and the hook mutations H01 and H02 in `tests/review/test_precheck_mutations.sh`.
