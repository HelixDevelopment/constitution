# cm_sync_upstreams_ff_only_mutation_test.sh — the §1.1 proof that the git choke-point cannot be bypassed, with REFUSE-ALL as its own control needle

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:11:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The mutant families](#the-mutant-families)
  - [The two cases that make the proof self-validating](#the-two-cases-that-make-the-proof-self-validating)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_sync_upstreams_ff_only.sh` (`CM-SYNC-UPSTREAMS-FF-ONLY`, §2.1 / §11.4.113).
The gate asserts the upstream-sync engine only ever does fast-forward work: no push in a write path, no
`reset` in a read path, no `+refspec`, no bare-id refspec, no `merge`/`checkout` with an arbitrary shape,
and every `git` invocation going through one checked choke point (`check_git_args` / `proc_run_git`).

The test copies the real engine and wrapper into a throwaway root, applies **one mutation per case**, and
runs the gate on it.

### The mutant families

| Family | Examples |
| --- | --- |
| verb classification | `PUSH-IN-WRITE` (push added to `WRITE_SUBCOMMANDS`), `RESET-IN-READ`, `CATFILE-IN-READ`, `NO-PLUS-CHECK` (`+refspec` no longer refused), `MERGE-ANY` / `CHECKOUT-ANY` |
| round 12 refspec/path forms | `R12-*` — a bare id or ref name where an object is named, the exact-name rule off, a DWIM upstream lookup, any lookup pattern |
| spawn containment | `SECOND-SPAWN` (an `os.system` call added), `NO-CHECK-IN-CHOKE` (`proc_run_git` no longer calls `check_git_args`), `CHECKED-REBOUND`, `ARGS-REBOUND`, `ARGV-NOT-GIT-ARGV` (`Popen` argv not `git_argv(...)`), `POPEN-OUTSIDE`, `NESTED-DEF-POPEN`, `SECOND-CHOKE-CALL`, `CHOKE-REBOUND`, `RUN-AS-VALUE`, `COMPUTED-ARGS` |
| process-group / interpreter | `NO-PGID-GUARD`, `NO-ISOLATED-PY` (the wrapper runs `python3` without `-I`), `KILLPG-*` (`ALIAS`, `ELSEWHERE`, `SIGKILL-ONLY`, `ORDER-REVERSED`, `SIGINT`, `SIG-REBOUND`, `OR`, `NOT`, `GE1`, `EXTRA-TERM`, `REBIND`, `OWN-GROUP` via `getpgid(0)`, `SIG9`), `KILL-ATTR`, `SELECT-OUTSIDE`, `WAITID-OUTSIDE`, `NO-NEW-SESSION` |
| import / aliasing evasions | `FROM-IMPORT`, `IMPORT-ALIAS`, `IMPORTLIB-IMPORT`, `MODULE-ALIAS`, `DUNDER`, `SHADOW`, `GLOBAL-STMT`, `K01-POPEN-ALIAS`, `K02-POPEN-MAP`, `K03-KILLPG-ALIAS` |
| safe-exec detail | `NO-HOOKSPATH` / `NO-FSMONITOR` (a safe `-c` pair dropped), `K04-HOOKS-MERGE` (hooksPath dropped for merge/checkout only), `NO-OPTIONAL-LOCKS`, `K16-ENV` (`GIT_CONFIG_PARAMETERS` kept), `NO-REFMAP`, `PRUNE-IN-FETCH`, `MIRROR-REFSPEC`, `FORCED-TAGS` |
| redaction / reporting | `S1-REDACT` (userinfo cut at the first `@`), `AUTH-NOT-REDACTED`, `REDACT-URL-LINEWISE`, `REPORT-KEY-RAW`, `CURL-VERBOSE-KEPT`, `TRACE-KEPT`, `REGISTRY-OFF` |
| oracle correctness | `X01-STATUS-OK128`, `X04-OR-TRUE`, `X05-WINDOW-48`, `X06-OK-ALL`, `OK-128-AT-READ`, `OK-TWO`, `WANT-DROPPED`, `UPDATE-STRATEGY-OK-128` |

### The two cases that make the proof self-validating

- **`REFUSE-ALL`** — `check_git_args` refuses every call. This is the **control needle**: the gate must
  catch it. A gate that reddened on everything would otherwise be indistinguishable from one that works.
- **`NO-ISOLATED-PY`** — the wrapper runs `python3` without `-I`, so a `sitecustomize` can shadow the
  engine's imports. Same class as the `PYTHONPATH` fixture in
  `cm_multitrack_engine_in_constitution_mutation_test.sh`.

`MISSING 2 none "" ""` appears in the harness: a **missing** input is expected to produce `2`, so an
absent fixture cannot be scored as a kill.

## Prerequisites

`bash`, `python3`, `sed`, `cmp`, `mktemp -d`, and the engine plus wrapper. The real tree is never mutated.

## Usage examples

```bash
bash scripts/gates/cm_sync_upstreams_ff_only_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `CM-SYNC-UPSTREAMS-FF-ONLY mutation test: PASS (<n> cases)` |
| `1` | `… mutation test: FAIL` — `exit "$bad"` |
| `2` | environment error (also the expected code for the `MISSING` case) |

## What a FAIL means, and the top three causes

1. **`REFUSE-ALL` was not caught** — the suite cannot distinguish over-refusal from correctness, so a
   gate that blocks all sync work would pass. Fix this before trusting any other case.
2. **A `KILLPG-*` or `NO-PGID-GUARD` survivor** — an unguarded process-group signal is possible in the
   sync path. That is the §11.4.263 incident class, one call away from killing the operator's session.
3. **`NO-CHECK-IN-CHOKE` or `ARGV-NOT-GIT-ARGV` survived** — a `git` invocation bypasses the checked choke
   point, so every verb-classification assertion above becomes advisory.

## Related scripts

- `scripts/gates/cm_sync_upstreams_ff_only.sh` — the gate.
- `scripts/sync/sync_all_upstreams.sh` — the wrapper under test.
- `scripts/gates/cm_installer_no_push_no_force_mutation_test.sh`, `cm_killpg_pgid_guard_mutation_test.sh` — the neighbouring push/force and process-group pairs.
- `Constitution.md` §1.1, §2.1, §11.4.113, §11.4.263, §11.4.252.

## Last verified

2026-12-05T05:11:00Z — read directly from `scripts/gates/cm_sync_upstreams_ff_only_mutation_test.sh`
(lines 1–28 and the tail). Not executed here.
