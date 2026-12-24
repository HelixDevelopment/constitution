# test_environment_skips_b10_red.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-24 |
| Last modified | 2026-12-24T10:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

Triage B10 regression test (§11.4.3, §11.4.289(E), §11.4.201(1)). A test whose real dependency is missing from a
stripped unit environment must end as an honest SKIP (exit 77 with a closed reason code on a `SKIP:` line), never
as FAIL and never as PASS. It proves two guards: `test_token_attribution_red.sh` skips when `sqlite3` is not on
`PATH`, and `test_precheck_pack_build_red.sh` skips when `systemd-run --user --scope` cannot give a hard memory cap
(`precheck_pack.sh` fails closed BLIND there).

## Prerequisites

- `bash`, `env`, `python3`, `git` and a writable temp directory; no `sqlite3` is needed (the first case builds a `PATH` without it).

## Usage examples

```bash
bash scripts/fastcycle/tests/test_environment_skips_b10_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check passed. |
| `1` | A check failed. |
| `2` | Setup error (missing test file, `mktemp` failed, `sqlite3` leaked into the stand-in `PATH`). |

## Internal behaviour

| Case | Fixture | Assertion |
| --- | --- | --- |
| **E1** | `PATH` of symlinks without `sqlite3`, `env -i` | the token-attribution test exits 77 and prints `SKIP: ... reason=topology_unsupported` |
| **E2** | a failing `systemd-run` first on `PATH` | the precheck-pack build test exits 77 with the same reason |
| **E3** | static read of the guard | the sqlite3 guard is a presence test, so a host with `sqlite3` runs the real checks |

## Edge cases

- E3 is a source check, not a run: running the full token-attribution test on a host with `sqlite3` is the job of its own suite.
- On the unmodified suite E1 and E2 fail (exit is not 77), which is the RED this test was written against.

## Related scripts

- [test_token_attribution_red](test_token_attribution_red.md)
- [test_precheck_pack_build_red](test_precheck_pack_build_red.md)
