# tests/review/test_risk_tier.sh

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T20:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Related scripts](#related-scripts)

## Overview
Golden table of 48 merged-PR diffs (at least 40 required, with the independent-review notes as comment lines), unknown path is T3, BLIND cases (empty, blank, NUL, `..`, `.`, whitespace, CRLF, absolute, missing file, malformed or rule-less map, option-like refs, unknown refs, outside a repository), one T3 case per protected surface alone (governance twins, landing, sync, custody, full suite, rules sweep, delivery, post-update hook, ratchets, databases, release evidence, Jev directories, host safety, hooks, credscan, scanners, workable-items, setup scripts, unknown html/pdf/docx), prose and non-prose tiers under `docs/`, usage error 64 and map precedence, `--diff` and `--map-from-git` against a fixture git repository (base-map judgement of a map-editing PR, renames, `diff.ignoreSubmodules=all`, `diff.relative=true`, ambient `GIT_*` variables), determinism over 3 runs, order independence, the map and tool are T3, and no other file references the tool. A generated check gives every T3 row of the map a representative path (a tracked file or a synthetic path that only that row rates T3) that must classify T3, derives the hook dependencies from the registered hook sources and requires them all to be T3, and checks `--diff` arguments are commits (`HEAD docs`, `^HEAD~2` are BLIND), empty flag values and source counts (64), missing map files, case and depth variants, newline and non-UTF-8 paths, and the git environment (`GIT_CONFIG_NOSYSTEM`, `GIT_CONFIG_GLOBAL`) through a fake `git` on PATH. `RISK_TIER` and `RISK_TIER_MAP` select the tool and map under test; `RISK_TIER_SECTION=rows` runs only the generated map checks.

The last section also covers an unexpected internal error (BLIND, no traceback), a carriage return inside a path, case variants of the T0, T1 and T2 rows (case-sensitive, so unknown and T3), and undecodable bytes kept (not dropped) on stdin, in `--paths-file` and in a `--diff` listing. The "nothing else names it" check allows the golden table and the shadowed-rows fixture.

## Related scripts
[risk_tier.md](risk_tier.md), [test_risk_tier_mutation.md](test_risk_tier_mutation.md).
