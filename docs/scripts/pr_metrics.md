# scripts/speed/pr_metrics.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-28 |
| Last modified | 2026-12-28T12:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [Definitions](#definitions)
- [Related scripts](#related-scripts)

## Overview
Records PR measurement events to an append-only journal outside the work tree, reports git-derived and journal-derived delivery metrics for merged PRs, and compares a report with the frozen baseline `config/speed_baseline_2026_12.json`. Missing data prints `UNKNOWN`; an empty range is BLIND (exit 2). Trend metric only. See [the guide](../guides/pr_metrics_guide.md).

## Usage
- `record --journal J --pr N --item ID --round R --event E --head SHA [--t ISO] [--seconds S]` appends one JSON line. `E` is one of
  the closed set (see the guide); `queue_wait` needs `--seconds`. A journal path inside a git work tree (judged on the nearest existing ancestor of the target directory) or under a `.git` directory is refused and nothing is created. A malformed journal row is exit 2.
- `report --repo . --ref REF --pr-min A --pr-max B [--journal J] [--reviews-dir D] [--json]` lists merged PRs found as first-parent
  `Merge pull request #N` commits, per PR and in total: non-merge commits, base merges, twin-only commits, twin-touching commits, wall hours.
- `compare --baseline B --current C [--lower-better a,b]` prints the delta of every numeric baseline value; exit 1 when a lower-is-better value rose
  or the baseline (values, metadata, quoted block) no longer matches its recorded sha256; exit 2 when a lower-is-better key is missing or
  `UNKNOWN` in the current report, or a `--lower-better` name is not a numeric baseline value.

## Exit codes
0 ok; 1 regression or edited baseline; 2 BLIND, usage error or unreadable input (never a pass).

## Definitions
One definition of twin-only (all files are `.html`, `.pdf` or `.docx`), of a review round (one report file) and of a verdict (the first
`GO`, `GO-with-follow-ups` or `NO-GO` after the word "verdict"). Missing data is `UNKNOWN`, never 0.

## Related scripts
[test_pr_metrics.md](test_pr_metrics.md), [test_pr_metrics_mutation.md](test_pr_metrics_mutation.md).
