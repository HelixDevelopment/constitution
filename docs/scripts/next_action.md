# scripts/review/next_action.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T09:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [Related scripts](#related-scripts)

## Overview
Prints exactly one next action per open PR from the S0 journal (`scripts/speed/pr_metrics.py record`). See [the guide](../guides/next_action_guide.md).

## Usage
`next_action.py --journal J [--pr N] [--claim --claims-dir D --owner NAME]`. One line per open PR: `pr= item= round= event= action= text [claimed= owner=]`. The state is the latest event of the PR's highest round. `parity_done` PRs print nothing. With `--claim`, an exclusive file create under `D` (outside any git work tree) makes exactly one caller `claimed=yes` for one state.

## Exit codes
0 ok (possibly nothing open); 2 BLIND (unknown event, malformed or empty or unreadable journal, bad usage). Never a guess.

## Related scripts
[test_next_action.md](test_next_action.md), [test_next_action_mutation.md](test_next_action_mutation.md).
