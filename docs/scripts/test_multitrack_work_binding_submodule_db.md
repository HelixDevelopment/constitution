# test_multitrack_work_binding_submodule_db.sh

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
- [The four cases](#the-four-cases)
- [Exit codes](#exit-codes)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.191 / §11.4.135 / §11.4.115 / §11.4.6
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_work_binding_submodule_db.sh`

## Overview

A permanent regression guard for
[`multitrack_work_binding.sh`](multitrack_work_binding.md)'s OWN
superproject-walk registry discovery.

The defect it closes: the resolver's DB auto-discovery bound only to
`git rev-parse --show-toplevel` (the *innermost* repo). A caller invoking the
resolver directly from inside a submodule, without an explicit `--db`, fail-closed
BLOCKed unconditionally — `<submodule-root>/docs/workable_items.db` never exists
there, because the real registry lives at the outermost project root. The fix
teaches the resolver itself to walk up through
`git rev-parse --show-superproject-working-tree` (depth-bounded to 10) and probe
each outer root outermost-first, so every direct caller benefits, not only the
guard hook that already had its own copy of that walk.

## Prerequisites

- Bash, `git`, a real `git submodule add` fixture (own `.git` file plus gitlink —
  never a bare nested `git init`), and a real schema-v4 sqlite registry
  (`logic_groups` + `group_paths`).
- Hermetic: one `mktemp -d`, removed via `trap ... EXIT`.

## How to run

```text
bash constitution/scripts/multitrack/test_multitrack_work_binding_submodule_db.sh
```

No arguments and no RED_MODE switch.

## The four cases

1. **GREEN/direct regression** — an unclassified file, invoked from cwd inside a
   real submodule, with `$WI_DB` unset and no `--db`, resolves the PARENT
   superproject registry and returns the correct verdict (exit 0), not a
   fail-closed "DB not found" (exit 2).
2. **The parent DB is genuinely consulted** — a classified file owned by a group
   whose canonical branch differs from the declared branch is still BLOCKED
   (exit 2) from submodule cwd, and the same file on the correct branch is ALLOWED.
3. **Fail-closed is unweakened** — the identical invocation against a fixture with
   no registry anywhere in the git chain still fail-closes (exit 2). The fix
   widens discovery; it never degrades "unverifiable ⇒ BLOCK".
4. **RED-polarity self-check** — a scratchpad-only mutated copy with the
   superproject walk neutralised re-runs case 1 and MUST fail closed (exit 2),
   proving the guard would catch a revert.

## Exit codes

`0` all cases pass (or a hermetic SKIP); `1` one or more cases failed.

## Edge cases and failure modes

- **This suite is distinct from `test_guard_work_track_binding.sh` §D.** That suite
  exercises the hook, which has its own walk and always passes an explicit `--db`;
  it never exercises the resolver's internal fallback. Here no hook and no JSON
  payload is involved — the resolver's own walk is the only thing under test.
- **The mutation must be verified to have landed** (a grep check) before being
  trusted as the RED baseline: a silently no-op mutation makes the RED assertion
  vacuously true, which is itself the bluff §11.4.115 forbids.
- The real working-tree resolver is never modified.

## Related scripts

- [`multitrack_work_binding.sh`](multitrack_work_binding.md) — unit under test.
- [`multitrack_claim.sh`](multitrack_claim.md) — the work-item registry sibling
  whose DB the resolver queries.

## Last verified

2026-12-04 — the four cases, the depth bound and the mutation-verified rule
re-read from the working tree.
