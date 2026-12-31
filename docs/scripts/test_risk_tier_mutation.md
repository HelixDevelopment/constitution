# tests/review/test_risk_tier_mutation.sh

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
Paired mutants applied to scratch copies: the unmutated copies must pass (control) and every mutant must make `test_risk_tier.sh` fail. Tool mutants: unknown defaults to T0, lowest tier wins, first match wins, empty diff not BLIND, `..` / `.` / backslash / surrounding whitespace accepted, malformed map tier accepted, input order leaks, git failure not BLIND, `--map-from-git` ignored, `--no-renames` / `--no-relative` / `--ignore-submodules=none` dropped, ambient `GIT_*` and git config not scrubbed, map with no rules accepted, env map beating an explicit `--map`, `--map` with `--map-from-git` accepted, usage error exit 2, option-like refs accepted, NUL-separated listing not split. Further tool mutants: unresolved or unverified `--diff` refs, empty flag values and refs accepted, several or no input sources accepted, stray positional accepted, newline in a path accepted, protected rows matched case-sensitively only, strict output encoding, `GIT_CONFIG_NOSYSTEM` dropped, internal error re-raised instead of BLIND, carriage return inside a path accepted, case-insensitive matching applied to every tier, undecodable bytes dropped (stdin, `--paths-file`, git listing). One row-lowered mutant per T3 row of the map (152 rows, each lowered to T0 and run against the rows-only section): every row with a representative must be killed, the 12 documented shadowed rows must survive. Map mutants delete rows (context router, issue_sync, Jev scripts, Jev directories, gates, the map's own row, prose extensions, docs databases, docs ratchets, release evidence, workable-items, credscan, setup scripts).

## Related scripts
[risk_tier.md](risk_tier.md), [test_risk_tier.md](test_risk_tier.md).
