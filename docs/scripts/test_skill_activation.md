# test_skill_activation.sh — anti-bluff proof for the skill-activation engine

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:06:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The test suite for the skill-activation mechanism. Every case runs against a **real scratch project with
real skill directories on a real filesystem** — no mocks, because this is an integration test. Each
guard is paired with a §1.1 mutation that must make it fail, so a guard that cannot fail is exposed as
decoration rather than trusted.

Coverage includes the CLI's seven subcommands, the claim registry (live versus dead claimaints), the
core-skill refusal, `prune`'s move-not-delete behaviour, the session-init default, `gc`, and **mode C**:
the engine genuinely unreachable, which must degrade loudly with exit `3` and never silently succeed.

## Prerequisites

`bash`, `jq`, `mktemp`, and a writable `$HOME` for the wrapper leg (`$HOME/.claude-shared/bin/skill-activate`
is probed when present). It also copies the library to read `sa_session_alive` directly.

## Usage examples

```bash
bash scripts/skill_activation/test_skill_activation.sh
```

Exit `0` when every case passed, `1` when any failed.

## Edge cases

**Session identities are fixtures, never the host's real sessions.** This was a real defect in the suite
and the fix is the interesting part: it used to assume a live `claude5` alias and inherited the caller's
`CLAUDE_CONFIG_DIR`, so its own `activate` claim was **live** — the caller's processes carry that
directory — which blocked both dead-claim mutations on every host but one. Each CLI call now runs with
its own `$T/ccfg-<session>` config dir, so a claim written by one session is provably dead to another.

**The peer session is a real live one.** Where the suite needs a live claimant it starts a `sleep`
process whose environment names the peer config dir — exactly what `sa_session_alive` reads. That is a
real liveness signal, not a stubbed answer.

**The `chk` helper is a control needle.** Every assertion goes through `chk`/`ok`/`no`, and the suite
prints the value it actually got, so a passing line is evidence rather than a claim.

**Mutations are applied to copies.** Each guarded behaviour is broken on a scratch copy so the real
scripts are never modified by a test run.

## Internal behaviour

`mk()` writes a minimal skill directory with a `name`/`description` front matter. The suite builds a
scratch project, a fake `cli` wrapper that pins `CLAUDE_CONFIG_DIR` per session, then runs each case as
a sequence of CLI invocations with `chk` assertions on exit codes and observed filesystem state. The
mutation legs re-run the same assertions against a deliberately broken copy and require the case set to
fail. `_lv()` is a small helper that sources the library to answer the liveness question directly.

## Related scripts

`skill_activate.sh` (the CLI under test) · `skill_activation_lib.sh` (the engine) ·
`skill_budget_gate.sh` (one of the gates it drives) · `skill-activate-wrapper.sh` (the mode-C leg).

## Last verified

2026-11-04.
