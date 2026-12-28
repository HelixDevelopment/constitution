# scripts/speed/pr_metrics.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-28 |
| Last modified | 2026-12-28T12:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Related scripts](#related-scripts)

## Overview
Records PR measurement events to an append-only journal outside the work tree, reports git-derived and journal-derived delivery metrics for merged PRs, and compares a report with the frozen baseline `config/speed_baseline_2026_12.json`. Missing data prints `UNKNOWN`; an empty range is BLIND (exit 2). Trend metric only. See [the guide](../guides/pr_metrics_guide.md).

## Related scripts
[test_pr_metrics.md](test_pr_metrics.md), [test_pr_metrics_mutation.md](test_pr_metrics_mutation.md).
