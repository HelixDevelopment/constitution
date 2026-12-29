# Precheck receipt guide — run the mechanical check before you ask for a review

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-28 |
| Last modified | 2026-12-29 |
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

Fix what it names with a new commit and run again: a new head needs a new receipt. The check judges only the pull request's own commits (`merge-base(base, head)..head`); history behind the base is never judged. If one of your OWN old commits is wrong in a way no new commit can fix (a missing trailer, a wrong stated count), record it in `config/precheck_commit_exceptions.tsv` with a reason, in a new commit. A pull request that is legitimately over the size target either raises `precheck_size_target` in `config/delivery.conf` or records one row in `config/precheck_size_exceptions.tsv` (a commit of the PR, the allowed changed lines, a reason); see [precheck.sh](../scripts/precheck.md). When you do not run it by hand, the engine does it for you at review time.

## Read the result

Each line is `PASS`, `FAIL`, `SKIP` (with a reason) or `BLIND`. `RESULT: GREEN` exits 0, `RED` exits 1. `BLIND` (exit 2) means an instrument could not see, for example `shellcheck` is not installed, the pack has no memory cap, the range is empty, or `--pack off` was used on a change that touches shell files; fix the cause, never treat it as green.

## What the engine does with it

`pr_deliver.sh review` runs the check itself, for the configured base branch and the pull request head, before it posts anything, and verifies the receipt it just wrote. A commit the engine made itself (which carries `Roadmap-Item:` and no `Co-Authored-By:`) can therefore be green with no prior step. It refuses with `precheck_red`, `precheck_blind:*` or `receipt_invalid:*`. The receipt is not the review and does not replace any reviewer; a dry run uses a temporary receipt directory and removes it.

## The dispatch hook

`scripts/hooks/guard-review-precheck.sh` would refuse a reviewer dispatch whose prompt lacks the line `PRECHECK-RECEIPT: <receipt.json> HEAD: <40-hex sha>` or whose receipt does not verify. It is shipped and **not registered anywhere** (operator decision D7 is open). Until it is registered a review can be started without a receipt; the engine still refuses to record it.

## Roll back

Set `precheck_required=off` in `config/delivery.conf`. The engine journals every review it lets through that way as an event (`event=precheck_skipped`) on the task's current state, so `recover` still works; a dry run journals nothing.

## Limits

A receipt is a hash, not a signature, and says nothing about design correctness. See the honest boundary in [precheck.sh](../scripts/precheck.md).
