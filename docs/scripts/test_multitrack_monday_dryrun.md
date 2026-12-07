# test_multitrack_monday_dryrun.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [How to run](#how-to-run)
- [The acceptance criteria it drives](#the-acceptance-criteria-it-drives)
- [What RED proves](#what-red-proves)
- [Exit codes and evidence](#exit-codes-and-evidence)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.115 / §11.4.50 / §11.4.187 / §11.4.289
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_monday_dryrun.sh`

## Overview

The **end-to-end chain proof** for the whole ruler bridge. It chains spawn →
fallback/reuse → ruler self-supervisor → bootstrap → auto-conductor into ONE
scratch-environment run, so that "Monday activation" is a **config flip** (swap
the mock `claude` for the real binary plus real tokens) rather than a first run.

## Prerequisites

- POSIX `sh`, `bash`, `git`, `date`, `mktemp`, `diff`, `sed`, `awk`, `grep`,
  `kill`, `wait`.
- The RB-05 mock worker (`scripts/multitrack/rb05_fixtures/mock_claude.sh`) for the
  GREEN path. It is read, never modified.
- Nothing live: no real account, no real token, no network, no device.

## How to run

```text
RED_MODE=1 sh test_multitrack_monday_dryrun.sh   # RED (the default)
RED_MODE=0 sh test_multitrack_monday_dryrun.sh   # GREEN
```

## The acceptance criteria it drives

1. spawn captures `session_id` from the mock init; resume/drive re-invoke at the
   SAME cwd (the storage-collision gotcha);
2. success is read from `result.is_error`/`subtype`, never the exit code;
3. `ANTHROPIC_API_KEY` is unset in the CHILD before every launch, proven via a
   private env-probe wrapper;
4. a simulated headless quota event fires `orchestrator fallback --track T`; the
   target is deliberately a REUSE case (the alias already serves another track);
5. when every alias is cooled, a further fallback exits `5` — a bounded park;
6. the configured `conductor:` alias never resolves to a worktree and never
   appears in `bindings.snapshot`;
7. a simulated ruler crash is detected by `watch --once`, which rehydrates every
   track from the live registry;
8. the "Monday flip" itself is honestly SKIPPED this week — never faked as tested.

## What RED proves

RED stubs the worker target (`MT_CLAUDE_BIN` → a no-op that emits zero
stream-json) so the chain breaks LOUDLY at the first missing link (`rc=6`, "no
session_id captured"). It deliberately does **not** strip `claude` from `$PATH`:
this suite can run under Claude Code itself, and invoking that recursively would
be an unbounded, account-consuming subprocess.

## Exit codes and evidence

Exit `0` iff FAIL is 0. Per-link logs and normalised results under
`$EV` (override `MT_RB13_TEST_EVIDENCE_DIR`). GREEN runs the full chain three
times for §11.4.50 determinism.

## Edge cases and failure modes

- **A SKIP is not a pass.** Criterion 8 is the standing example: the evidence says
  "not tested this week", and the summary line must be read that way.
- One throwaway `sleep 30` is started and explicitly killed+reaped per GREEN
  iteration to simulate a ruler crash — never a real ruler process.
- Every scenario runs against its own scratch `MT_CONFIG` / `MT_ALIAS_DIR` /
  `MT_SESSIONS_DIR` / `MT_RULER_STATE_DIR` / `CMA_CWD_HOOK` / `PROJECT_ROOT`.

## Related scripts

- [`multitrack_sessions.sh`](multitrack_sessions.md),
  [`multitrack_alias_orchestrator.sh`](multitrack_alias_orchestrator.md),
  [`multitrack_fallback_monitor.sh`](multitrack_fallback_monitor.md),
  [`multitrack_supervisor.sh`](multitrack_supervisor.md),
  [`multitrack_bootstrap.sh`](multitrack_bootstrap.md),
  [`multitrack_resolve_worktree.sh`](multitrack_resolve_worktree.sh) — the chain.
- [`test_multitrack_ruler_suite.sh`](test_multitrack_ruler_suite.md) — the
  aggregator that runs this among the roster.

## Last verified

2026-12-04 — the eight acceptance criteria, the RED stub choice and the exit rule
re-read from the working tree.
