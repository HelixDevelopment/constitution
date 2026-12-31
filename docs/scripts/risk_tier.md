# scripts/review/risk_tier.py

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
- [Tier definitions](#tier-definitions)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)

## Overview
WP-S2 of the speed plan (`docs/superpowers/plans/2026-12-30-speed-waves-post-v74.md`): computes a risk tier T0 to T3 from the changed paths of a diff and the tracked map `config/review_risk_tiers.tsv`. It is UNWIRED: it only prints a tier, no review, landing or release path consumes it, and it relaxes nothing.

## Usage
- `risk_tier.py -` reads one path per line from stdin; `--paths-file F` reads them from a file; `--diff A B` uses `git diff --name-only --no-renames A B`.
- Map: `RISK_TIER_MAP` (env), else `--map F`, else `--map-from-git REF` (the BASE map, so a diff that edits the map is judged by the map it started from), else `config/review_risk_tiers.tsv`.
- Output on success: `<tier>` TAB `<path count>` TAB `<deciding path>` TAB `<reason>`. Output is deterministic and independent of input order.

## Exit codes
0 = a tier was printed. 2 = `BLIND`: empty or blank diff, a path that is absolute, contains `..`, an empty segment, a backslash or NUL, an unreadable input or map, or a malformed map. A BLIND result prints no tier. 64 = usage error from argparse.

## Tier definitions
A path takes the highest tier of all matching map globs; a diff takes the highest tier of its paths; a path matching no glob is T3. T0 = non-binding prose and generated twins; T1 = tests only and binding records (qa evidence, operator decisions, requests, continuation); T2 = ordinary scripts, plugins and non-critical config; T3 = gates, the Jev decision layer and calibration (thresholds, ledgers, hooks, timers), release seam, security, host safety, governance text, review and landing machinery, full-suite manifests, the map and this tool, and anything unknown. The map file and the tool are T3 themselves.

## Honest boundary
The golden table `tests/review/fixtures/risk_tier_golden.tsv` (48 diffs of merged PRs) was labelled by the implementer, NOT by an independent labeller; three labels were corrected after the first tool run (see the PR text). An independent relabel is still owed: UNCONFIRMED. The tiers are a proposal for the speed plan, not an approved protocol.

## Related scripts
[test_risk_tier.md](test_risk_tier.md), [test_risk_tier_mutation.md](test_risk_tier_mutation.md).
