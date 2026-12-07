# test_multitrack_cwd_hook_owner_guard.sh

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
- [Exit codes](#exit-codes)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.119 / §11.4.201 / §11.4.107(10) / §1.1
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_cwd_hook_owner_guard.sh`

## Overview

Proves two things about the checkout-owner advisory check inside
[`multitrack_cwd_hook.sh`](multitrack_cwd_hook.md):

- **(A) it can never break a session.** The toolkit invokes the hook as
  `cd "$(hook <alias>)" 2>/dev/null || true`, so the only harm modes are a wrong
  path, a hang, or failing to print the worktree when it should. The suite drives
  every constructible failure — tool absent, unreadable, crashing, unexpected exit
  code, hanging, lock dir unwritable, owner dead, owner alive, resolver missing,
  resolver silent, malformed policy — and asserts the hook always exits 0 and
  behaves as it did before the check existed, except in the deliberate
  `enforce`-on-contention case.
- **(B) it is not decorative.** The golden-bad case (a REAL live owner holding the
  REAL checkout-owner lock, including via the symlink alias) must produce the
  warning, and under `enforce` must withhold the worktree. The negative control (a
  genuinely free checkout) must stay silent — a warn-everything hook cannot pass.

## Prerequisites

- `bash`, `flock`, `readlink`, `sha256sum`, `mktemp` — the same set the tool under
  test needs.
- Fully hermetic: each run builds its own engine dir, stub resolver, lock dir and
  log under a fresh `mktemp -d`, and reaps its own short-lived lock holders.

## How to run

```text
test_multitrack_cwd_hook_owner_guard.sh            # full suite
test_multitrack_cwd_hook_owner_guard.sh --no-slow  # skip the hang test
```

## Exit codes

`0` iff every case passes. Nothing else is a pass.

## Edge cases and failure modes

- **The hang case needs the slow path.** `--no-slow` skips it — convenient while
  iterating, unacceptable as a final verification run.
- The §1.1 mutation here must be **semantic** (blind the probe), not a grepped
  literal deletion: the golden-bad case must fail when the probe is blinded.
- This suite's `hold_lock` flake is what exposed the probe-vs-acquire race; see
  [`test_multitrack_owner_lock_probe_race.sh`](test_multitrack_owner_lock_probe_race.md).
- Writes only under its own temp dir (removed on every exit path).

## Related scripts

- [`multitrack_cwd_hook.sh`](multitrack_cwd_hook.md) — unit under test.
- [`multitrack_checkout_owner_lock.sh`](multitrack_checkout_owner_lock.md) — the
  lock tool.
- [`test_multitrack_owner_lock_probe_race.sh`](test_multitrack_owner_lock_probe_race.md)
  — the race guard this suite's flake motivated.

## Last verified

2026-12-04 — the two proven properties, the `--no-slow` flag and the exit rule
re-read from the working tree.
