# scripts/review/risk_tier.py

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T16:30:00Z |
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
- `risk_tier.py -` reads one path per line from stdin; `--paths-file F` reads them from a file; `--diff A B` uses `git diff --name-only -z --no-renames --no-relative --ignore-submodules=none A B` with every `GIT_*` variable removed and the system and global git config ignored, so neither the ambient environment nor repository settings such as `diff.relative` or `diff.ignoreSubmodules` change the listing. Refs that start with `-` are BLIND.
- Map: `--map F` or `--map-from-git REF` (the BASE map via `git cat-file blob REF:config/review_risk_tiers.tsv`, so a diff that edits the map is judged by the map it started from); the two flags are mutually exclusive (usage error, exit 64). With neither flag, the `RISK_TIER_MAP` env var, else `config/review_risk_tiers.tsv` next to the tool. An explicit flag always beats the env var.
- Output on success: `<tier>` TAB `<path count>` TAB `<deciding path>` TAB `<reason>`. Output is deterministic and independent of input order.

## Exit codes
0 = a tier was printed. 2 = `BLIND`: empty or blank diff, a path that is absolute, contains `..`, `.`, an empty segment, a backslash, NUL or leading or trailing whitespace (CR included), an unreadable input or map, a map with no rules or a malformed map, or a git failure. A BLIND result prints no tier. 64 = usage error (unknown flag, `--map` together with `--map-from-git`); it is distinct from BLIND.

## Tier definitions
A path takes the highest tier of all matching map globs; a diff takes the highest tier of its paths; a path matching no glob is T3. T0 = non-binding prose and generated twins, by file extension only (`docs/**/*.md` and the like; the rest of `docs/` is not prose: executables and data there are at least T2, databases, ratchets and `docs/qa/release-evidence/**` are T3); T1 = tests only and binding records (qa evidence, operator decisions, requests, continuation); T2 = ordinary scripts, plugins and non-critical config; T3 = gates, the Jev decision layer and calibration (thresholds, ledgers, hooks, timers), release seam, security, host safety, governance text, review and landing machinery, full-suite manifests, the map and this tool, and anything unknown. The map file and the tool are T3 themselves.

## Honest boundary
The golden table `tests/review/fixtures/risk_tier_golden.tsv` (48 diffs of merged PRs) was first labelled by the implementer; an independent reviewer relabelled it and the differences are resolved row by row in comment lines of that file (two disagreements, rows a4042bad9 and d7e6c88dd, are kept and recorded, not resolved). Judgement calls made conservatively as T3: the workable-items engine (`scripts/workable-items/**`) and `scripts/{setup,update,install}*.sh`. The map can only raise a path, never lower it (highest matching tier wins). The tiers are a proposal for the speed plan, not an approved protocol.

## Related scripts
[test_risk_tier.md](test_risk_tier.md), [test_risk_tier_mutation.md](test_risk_tier_mutation.md).
