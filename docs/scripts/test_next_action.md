# tests/review/test_next_action.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T22:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)

## Overview
Fixture-journal tests of `scripts/review/next_action.py`: one fixture per state, closed PR, BLIND cases, latest-round rule, 8 concurrent claimers, claims-dir refusal, and review-round cases (lone surrogate in the journal, stdout and claim-write failures remove the claim, uncreatable claim file, empty or unreadable claim file shows UNKNOWN, `python3 -OO`), round-5 cases R4-1..R4-12 (broken gitdir, non-UTF-8 work tree, older unknown event, loser keeps the holder claim, one fixture per claim-key field, symlinked claims dir, offset times, non-object line, blank owner, item imitating fields, null item, negative round), and a measured printer latency. Fixtures prove the printer's decisions only (gate-logic class).

## Usage
`bash tests/review/test_next_action.sh` (override the script with `NEXT_ACTION=path`). Exit 0 only when every check passes.
