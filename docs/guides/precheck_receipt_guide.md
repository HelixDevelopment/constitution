# Precheck receipt guide — run the mechanical check before you ask for a review

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-28 |
| Last modified | 2026-12-28 |
| Status | active |

## Table of contents

- [What it is for](#what-it-is-for)
- [Run it](#run-it)
- [Read the result](#read-the-result)
- [What the engine does with it](#what-the-engine-does-with-it)
- [The dispatch hook](#the-dispatch-hook)
- [Roll back](#roll-back)
- [Limits](#limits)

## What it is for

Reviewers lose rounds on defects a script can find: commit trailers, revision headers, counts that do not match, new documents nobody links, missing manifest rows, oversized changes, shellcheck findings. `scripts/review/precheck.sh` finds them first and writes a receipt for the exact head. Reference: [precheck.sh](../scripts/precheck.md).

## Run it

```
scripts/review/precheck.sh run --base origin/main            # head defaults to HEAD
scripts/review/precheck.sh run --base origin/main --protocol v3 \
    --class-inventory <path> --scope-manifest <path>          # protocol v3 also needs both files
```

Fix what it names, commit, run again: a new head needs a new receipt.

## Read the result

Each line is `PASS`, `FAIL`, `SKIP` (with a reason) or `BLIND`. `RESULT: GREEN` exits 0, `RED` exits 1. `BLIND` (exit 2) means an instrument could not see, for example `shellcheck` is not installed; install it, never treat it as green.

## What the engine does with it

`pr_deliver.sh review` checks for a green receipt for the pull request head before it posts anything. It refuses with `precheck_receipt_absent`, `precheck_red`, `receipt_invalid:*`, `receipt_head_mismatch` or `receipt_unreadable`. The receipt is not the review and does not replace any reviewer.

## The dispatch hook

`scripts/hooks/guard-review-precheck.sh` would refuse a reviewer dispatch whose prompt lacks the line `PRECHECK-RECEIPT: <receipt.json> HEAD: <40-hex sha>` or whose receipt does not verify. It is shipped and **not registered anywhere** (operator decision D7 is open). Until it is registered a review can be started without a receipt; the engine still refuses to record it.

## Roll back

Set `precheck_required=off` in `config/delivery.conf`. The engine writes a `precheck_skipped` journal line for every review it lets through that way.

## Limits

A receipt is a hash, not a signature, and says nothing about design correctness. See the honest boundary in [precheck.sh](../scripts/precheck.md).
