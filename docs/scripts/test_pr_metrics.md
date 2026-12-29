# tests/speed/test_pr_metrics.sh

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
Acceptance test of `pr_metrics.py`: a golden fixture repository with known counts and wall hours, a negative control (a commit with a twin and a source file is not twin-only), UNKNOWN-not-zero, the closed event set, journal outside the tree, BLIND on an empty range, baseline hash check, and a reproduction of the 33 / 206 / 18 / 48 figures on the real history (SKIP when that history is absent). `PR_METRICS=<path>` selects the program under test.

## Related scripts
[pr_metrics.md](pr_metrics.md), [test_pr_metrics_mutation.md](test_pr_metrics_mutation.md).
