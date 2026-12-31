# Next Action Guide — one printed action per open PR (WP-S11)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T09:00:00Z |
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
- [Honest limits](#honest-limits)

## What it is for
So an agent never waits idly between review rounds, the printer turns the S0 journal into one next action per open PR. It reads the journal only; it never edits it.

## Use
`python3 scripts/review/next_action.py --journal J` (all open PRs) or `--pr N`. Events are recorded with `scripts/speed/pr_metrics.py record` (see [PR Metrics Guide](pr_metrics_guide.md)). Script reference: [next_action.md](../scripts/next_action.md).

## State table
Latest event of the highest round decides: first_commit, fix_end, base_merge → run-precheck; precheck_end → dispatch-review; review_end → read-verdict; reopened → start-fix; merged → verify-upstream-parity; harness_end → read-harness-result; every `*_start`, review_dispatch and queue_wait → a wait action naming what to do meanwhile. parity_done = closed, prints nothing.

## Claims
`--claim --claims-dir D --owner NAME` creates one file per state with an exclusive create. Of N concurrent callers one gets `claimed=yes`; a new event makes a new state claimable. `D` must be outside a git work tree.

## Honest limits
- Unknown event, malformed, empty or unreadable journal → BLIND (exit 2), no action printed.
- `review_end` does not carry the verdict in the journal, so the action is "read the report"; it does not decide GO or NO-GO.
- The journal is only as current as its writers; a missing event reads as the older state.
- Measured printer latency (200 PRs, one run on a loaded host) is in the test output; the value of the wait reduction stays UNCONFIRMED until S14 measures it.
