# Next Action Guide — one printed action per open PR (WP-S11)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T14:58:56Z |
| Status | active |
| Status summary | Task guide for `scripts/review/next_action.py`. |
| Authority | Work package S11 of the review and delivery speed plan; tooling only, relaxes no rule. |
| Scope | Universal (§11.4.17). |
| Issues | none |
| Issues summary | — |
| Fixed | initial creation |
| Fixed summary | — |
| Continuation | — |

## Table of contents

- [What it is for](#what-it-is-for)
- [Use](#use)
- [State table](#state-table)
- [Claims](#claims)
- [Which round to record](#which-round-to-record)
- [Honest limits](#honest-limits)

## What it is for
So an agent never waits idly between review rounds, the printer turns the S0 journal into one next action per open PR. It reads the journal only; it never edits it.

## Use
`python3 scripts/review/next_action.py --journal J` (all open PRs) or `--pr N`. Events are recorded with `scripts/speed/pr_metrics.py record` (see [PR Metrics Guide](pr_metrics_guide.md)). Script reference: [next_action.md](../scripts/next_action.md).

## State table
Latest event of the highest round decides: first_commit, fix_end, base_merge → run-precheck; precheck_end → dispatch-review; review_end → read-verdict; reopened → start-fix; merged → verify-upstream-parity; harness_end → read-harness-result; every `*_start`, review_dispatch and queue_wait → a wait action naming what to do meanwhile. parity_done = closed, prints nothing.

## Claims
`--claim --claims-dir D --owner NAME` creates one file per state with an exclusive create. Of N concurrent callers one gets `claimed=yes`; a new event makes a new state claimable. `D` must be outside a git work tree and not under a `.git` directory.

- A claim has no release and no expiry: once a state is claimed it stays claimed until the PR's next event creates a new state. A crashed owner is not detected; re-check after the wait.
- A caller that loses sees `claimed=no owner=<holder>` with the holder's name when the claim file is readable, `UNKNOWN` otherwise.
- `--claim` without `--pr` claims every open PR, wait states included. Use `--pr N` to claim one.
- All selected PRs are validated before the first claim is created, so a BLIND PR never leaves earlier claims stranded.

## Which round to record
The printer takes the highest round of a PR. Record `merged` and `parity_done` at the PR's current highest round (the round of its last review or fix event); a lower round loses to the older higher-round event and the PR would keep showing a stale action.

## Honest limits
- A lone surrogate in the journal is BLIND (exit 2). If the action line cannot be written (full or closed stdout) or the claim file cannot be written, the claim just made is removed and the exit is 2, so no claim exists that the caller did not see.
- Wait states are claimable and `--claim` without `--pr` claims all open PRs; this is intended and matches the Claims section above.
- Unknown event, malformed, empty or unreadable journal → BLIND (exit 2), no action printed.
- `precheck_end` does not carry the receipt colour either; the action text says "if receipt GREEN dispatch review, else fix" and leaves the decision to the reader.
- Unreadable inputs (non-UTF-8 or unreadable journal, claims dir that cannot be created, missing git) are BLIND exit 2.
- `review_end` does not carry the verdict in the journal, so the action is "read the report"; it does not decide GO or NO-GO.
- The journal is only as current as its writers; a missing event reads as the older state.
- Measured printer latency (200 PRs, one run on a loaded host) is in the test output; the value of the wait reduction stays UNCONFIRMED until S14 measures it.
