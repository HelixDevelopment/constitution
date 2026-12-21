# Base-sweep verdict cache — parked (CON-PENDING-CYCLE-TIME-CACHE)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-21 |
| Last modified | 2026-12-21T20:30:00Z |
| Status | active |

## Table of contents

- [What was parked](#what-was-parked)
- [What a safe redo must do](#what-a-safe-redo-must-do)
- [Where the code is](#where-the-code-is)

## What was parked

Idea: store the default section 11.4.32 sweep verdict set of a clean `main` commit and replay it, so reviewers and landers stop
re-running the ~21 minute base sweep (cycle-time analysis item 4). It was implemented in commit 67aa66cd of branch
`task/v74-cycle-time` and removed again (revert) after independent review round 1 returned NO-GO on it, to land the
other cycle-time wins small and fast. Placeholder item: CON-PENDING-CYCLE-TIME-CACHE (not yet minted in the tracker).

## What a safe redo must do

From the review (`/mnt/DATA7TB/claude-tmp/reviews/cycle_time_review/report.md`), each finding is a requirement:

- **F2 (important, poisoning):** the sha256 sits beside the data it protects, so it detects accidents, not tampering (a forged
  record plus a recomputed meta hash replays as a HIT). The sweep-override seam (`SWEEP_BASE_CACHE_SWEEP`) stored a stub
  verdict under the production key. Redo: never store when the override is set (or use a separate test namespace); put the
  sweep script's identity in the key; word the honest boundary as "integrity against accidental change only, same-uid writes
  are trusted, a reviewer uses only a cache they produced themselves (independence tier `instance`, section 11.4.240(F))".
- **F3 (important, fail-open):** a failing `git status` was read as a clean tree and a verdict for a non-matching tree was
  stored. Redo: capture the status exit code; non-zero is BLIND (exit 2).
- **F4 (minor):** `HOME` unset aborted with exit 1, the FAIL code. Redo: HOME unset and no cache dir is BLIND (exit 2).
- **F5 (minor):** the cache directory used the caller's umask and fixed temp names. Redo: create it 0700, refuse a directory
  that is group/other-writable or not owned by the user, use `mktemp` names.
- **F9 (note):** the key does not cover gitignored files (invisible to `status --porcelain`) or time-dependent checks
  (expiries) inside the freshness window; state both in the guide.
- **F10 (test):** cover the record-plus-meta forge, the override-store case and the `git status` failure case, each RED first.

## Where the code is

`git show 67aa66cd` holds the script, test (21 checks) and guide as reviewed; start from it.
