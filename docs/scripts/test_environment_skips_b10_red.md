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
as FAIL and never as PASS. It proves the guards: `test_token_attribution_red.sh` skips when `sqlite3` is not on
`PATH`, and the five precheck tests skip (wholly or on their all_pass leg) when `systemd-run --user --scope` cannot give a hard memory cap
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
| **E2** | a failing `systemd-run` first on `PATH`, for each of the six precheck tests (pack_build, shellcheck, multi_slice_sibling_search_r5, sibling_blast_radius, slicer, slicer_c2a_mutants) | each exits 77 with the same reason |
| **P1** | stub `sqlite3` / pass-through `systemd-run`, 20 s bound | no test takes the guard's SKIP when its dependency is present (kills an unconditional skip or a probe replaced by `true`) |
| **S1a/S1b** | first line of `test_run_all.sh`; a one-off test with that first line run through `run_all.sh` under `setsid` | the file starts under bash and a background child under `set -m` keeps SIGINT unignored with no tty (dash refuses job control there) |

The shared probe is `scripts/fastcycle/tests/fixtures/memory_cap_probe.sh`. Three of the five tests skip only the all_pass leg
(the per-check verdicts stay asserted); the other three skip the whole file because every check needs the capped linter.

## Edge cases

- P1 cuts a long real run after 20 s; a run that is still going (rc 124) or ends otherwise counts as past the guard.
- On the unmodified suite E1/E2 fail (the status is not 77).

## Related scripts

- [test_token_attribution_red](test_token_attribution_red.md)
- [test_precheck_pack_build_red](test_precheck_pack_build_red.md)
- [test_precheck_shellcheck_red](test_precheck_shellcheck_red.md)
