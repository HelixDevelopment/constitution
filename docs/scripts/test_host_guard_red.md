# test_host_guard_red.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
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

T011 RED test (FR-018, C-007) for `scripts/fastcycle/lib/host_guard.sh`: the limiter that reduces or
serialises parallelism **with a named reason** and derives `N` from live (injectable) values, never from a
literal.

This is the suite that *defines* the guard's CLI, because contract C-007 is silent on it. The header states
that explicitly — `UNCONFIRMED: contract C-007 is silent on the CLI shape and env-var names; these are
defined HERE and are binding on T012`. So this file is both test and specification, and the guide below
reproduces the contract it pins.

It runs under `/bin/sh` (not bash), which is itself part of the assertion surface: the guard must work in
the shell it declares.

## Prerequisites

- `/bin/sh`, plus whichever of `awk`, `ps -L`, `nproc` the live-read path needs.
- The guard at `scripts/fastcycle/lib/host_guard.sh`; a missing guard exits `1` immediately with
  `RED: host_guard.sh absent`.
- No network, no repository state.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_host_guard_red.sh
```

```bash
# the contract this suite pins, exercised directly
sh scripts/fastcycle/lib/host_guard.sh 32 --kind agents --per-job-mem-kb 262144 --threads-per-job 8
```

The pinned contract:

| Aspect | Value |
| --- | --- |
| Invocation | `sh lib/host_guard.sh <requested_N> [--kind jobs\|agents] [--per-job-mem-kb K] [--threads-per-job T]` |
| Stdout | exactly two lines: `N=<int>=1` and `REASON=<name>` |
| `REASON` set | `none`, `thread_headroom`, `memory_ceiling`, `agent_cap`, `nproc`, `unreadable_ulimit` |
| Side effects | never raises any limit (no `ulimit -u <bigger>`); exit `0` on success |
| Injectable env | `FC_GUARD_NPROC`, `FC_GUARD_ULIMIT_U`, `FC_GUARD_THREADS`, `FC_GUARD_MEM_TOTAL_KB`, `FC_GUARD_MEM_AVAIL_KB`, `FC_GUARD_ACTIVE_AGENTS` |
| Rules | memory budget = 60% of `MemTotal` minus `(Total - Avail)` (§12.6); thread budget = `ulimit_u - threads` (§12.12); agent cap 6 minus active (§11.4.58, `kind=agents` only); `N` never exceeds `nproc`; floor `N=1` |

## Exit codes

| Code | Emitted by | Meaning |
| --- | --- | --- |
| `0` | this suite | Every assertion passed. |
| `1` | this suite | The guard is absent, or any assertion FAILed (final verdict is `[ $FAIL -eq 0 ]`). |
| `2` | **the guard**, asserted by this suite | A dangling flag with no value; a huge or non-decimal request; a bad numeric flag value; a garbled `FC_GUARD_*` value. |

The `2` row is the interesting one and it is *not* this suite's own exit code. The suite deliberately
grades the guard's `2` because a refusal that hangs instead of erroring is the failure mode being excluded —
the header notes that a timeout would surface as `124`, and `124` is treated as a hang, distinct from a
clean `2`.

There is no `3` or `4` here. This suite does not follow C-001 and does not claim to; it is a shell
assertion harness whose only verdict is pass/fail.

## Internal behaviour

- `collect_envs <env...> -- <args...>` splits a trailing `KEY=VALUE` list from the guard arguments, so
  every probe can pin a fully synthetic host state. `CE_ENVS`/`CE_SHIFT` carry the split.
- `rawrun` captures the guard's raw `(rc, stdout)` and derives `RAW_N`/`RAW_R` so a check can assert the
  exact `N=<int>` and `REASON=<name>` pair rather than a substring. `chk` is the thin assertion wrapper
  (expected rc, expected `N`, expected reason).
- Several fixtures are **space-separated env-assignment lists** (`$AMPLE`, `$FULL`, `$MEMOK`) that must
  word-split when passed to `env $vars …`. The file carries a file-wide `shellcheck disable=SC2086` for
  exactly that reason; the header explains that quoting any of them would collapse the list into a single
  malformed token (a T014 round-11 MINOR-4 sweep finding).
- `FC_GUARD_PROC_LIMITS` fixtures drive the `/proc/<pid>/limits` parsing branch: a three-field
  `Max processes 5` line must be skipped, a full soft-888 line must win, a directory path must behave like a
  file with no line, a four-word line without units is read as `5`, soft `777` wins over hard `999`, soft
  `unlimited` produces no thread clamp, and a garbled soft value yields `N=1 REASON=unreadable_ulimit`.
- A **control needle** closes the parsing section: the live read under `sh` must reproduce the soft value
  the test itself read, so a guard that silently returned `unreadable_ulimit` for every input cannot pass.

## Edge cases

- **`ps -L -U <numeric uid>`.** Round 7 changed this from `ps -L -u`/`id -u`; the header records that a
  `-U <name>` form answers only for a real numeric uid, so a user-keyed census fails. A guard that reverts
  to the old form fails here.
- **Three-field `Max processes 5` lines.** Skipped on purpose, not parsed leniently — the assertion
  compares against the "no line" baseline rather than against a magic number.
- **`/proc/<pid>/limits` unreadable.** `FC_GUARD_PROC_LIMITS` pointing at a directory makes `awk` warn on
  stderr; the guard must swallow that warning (asserted: stderr empty) and fall back as for a file with no
  matching line.
- **Not covered.** The suite asserts the guard's scheduling arithmetic and refusal codes; it does not
  measure whether the reported `N` was actually used by a caller. Measured adherence is a different suite's
  job.

## Related scripts

- `docs/scripts/host_guard.md` — the guard under test.
- `docs/scripts/test_host_limits_red.md` — T144, which consumes this guard through
  `host_report.py limits` and inherits the whole `FC_GUARD_*` convention from here.
- `docs/scripts/host_report.md` — the reporting tool that shells out to the guard.
