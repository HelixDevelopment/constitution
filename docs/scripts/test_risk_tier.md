# tests/review/test_risk_tier.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T16:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Related scripts](#related-scripts)

## Overview
Golden table of 48 merged-PR diffs (at least 40 required, with the independent-review notes as comment lines), unknown path is T3, BLIND cases (empty, blank, NUL, `..`, `.`, whitespace, CRLF, absolute, missing file, malformed or rule-less map, option-like refs, unknown refs, outside a repository), one T3 case per protected surface alone (governance twins, landing, sync, custody, full suite, rules sweep, delivery, post-update hook, ratchets, databases, release evidence, Jev directories, host safety, hooks, credscan, scanners, workable-items, setup scripts, unknown html/pdf/docx), prose and non-prose tiers under `docs/`, usage error 64 and map precedence, `--diff` and `--map-from-git` against a fixture git repository (base-map judgement of a map-editing PR, renames, `diff.ignoreSubmodules=all`, `diff.relative=true`, ambient `GIT_*` variables), determinism over 3 runs, order independence, the map and tool are T3, and no other file references the tool. `RISK_TIER` and `RISK_TIER_MAP` select the tool and map under test.

## Related scripts
[risk_tier.md](risk_tier.md), [test_risk_tier_mutation.md](test_risk_tier_mutation.md).
