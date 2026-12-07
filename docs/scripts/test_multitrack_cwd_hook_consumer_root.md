# test_multitrack_cwd_hook_consumer_root.sh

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
- [The precedence it pins](#the-precedence-it-pins)
- [The eight cases](#the-eight-cases)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.177 / §11.4.6 / §11.4.115 / §11.4.201(1)
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_cwd_hook_consumer_root.sh`

## Overview

Pins the **consumer-root resolution precedence** for
[`multitrack_cwd_hook.sh`](multitrack_cwd_hook.md), the one engine entry point
that runs from outside any consumer checkout.

The bug class: a globally installed hook derived its consumer project root solely
from the engine script's own location, so it always resolved to whichever checkout
physically held the engine and **shadowed every sibling consumer** on the host
that ships its own `config/multitrack/`. Self-location is correct for a repo-local
invocation and meaningless for a global one.

## Prerequisites

- `bash`, `git`, `findmnt`, `mktemp`, `hostname`.
- Fully hermetic: every fixture lives under a fresh `mktemp` dir; nothing touches
  `$HOME`, the operator `PATH` or a real checkout.

## How to run

```text
test_multitrack_cwd_hook_consumer_root.sh
```

No arguments, no environment inputs.

## The precedence it pins

1. `MT_REPO_ROOT` env pin (explicit override);
2. invocation context — the nearest ancestor of `$PWD` with `config/multitrack/`;
3. the operator-owned binding file (alias key, then `default`);
4. nothing resolvable ⇒ export nothing and behave exactly as before
   (self-location), so no existing consumer changes behaviour.

## The eight cases

| Case | Asserts |
| --- | --- |
| C1 | binding names consumer B while the engine lives in A ⇒ B (RED→GREEN) |
| C2 | no binding, neutral cwd ⇒ A (negative control) |
| C3 | `MT_REPO_ROOT` pin wins over everything ⇒ B (negative control) |
| C4 | cwd inside consumer B, no binding ⇒ B (RED→GREEN) |
| C5 | binding points at a NON-consumer path ⇒ IGNORED, resolves A |
| C6 | alias-specific key beats the `default` key ⇒ B |
| C7 | stdout purity: hook mode emits EXACTLY one line (the toolkit contract) |
| C8 | cwd inside consumer A (context agrees with self-location) ⇒ A |

## Edge cases and failure modes

- **C5 is the honesty case**: a binding that does not point at a real consumer is
  ignored rather than trusted, so a stale binding cannot redirect a session to a
  non-existent directory.
- **C7 protects the toolkit contract.** One extra line on stdout breaks
  `cd "$(hook ...)"` in a way that is easy to introduce and hard to notice.
- Exit `0` iff every case passes; the temp dirs are removed on exit.

## Related scripts

- [`multitrack_cwd_hook.sh`](multitrack_cwd_hook.md) — unit under test.
- [`multitrack_resolve_worktree.sh`](multitrack_resolve_worktree.sh) — the
  delegate.
- [`multitrack_config.sh`](multitrack_config.sh) — `mt_repo_root` base logic.

## Last verified

2026-12-04 — the eight case descriptions and the precedence order re-read from the
working tree.
