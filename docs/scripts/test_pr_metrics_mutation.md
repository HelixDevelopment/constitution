# tests/speed/test_pr_metrics_mutation.sh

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
Paired mutants of `pr_metrics.py` applied to a scratch copy: the unmutated copy must pass (control) and each of 10 mutants (all-to-any twin rule, missing data printed as 0, closed event set off, in-tree journal allowed, empty range not BLIND, baseline hash check off, regression not flagged, merge count dropped, rounds counted wrongly) must make the suite fail.

## Related scripts
[pr_metrics.md](pr_metrics.md), [test_pr_metrics.md](test_pr_metrics.md).
