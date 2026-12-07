# cm_label_sync_hooks_mutation_test.sh — the §1.1 proof that a fail-soft hook, a dry-run default and a CANNOT-DETERMINE path are all enforced

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:37:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_label_sync_hooks.sh` (`CM-LABEL-SYNC-HOOKS`, §11.4.182). The gate asserts
the label-sync event hooks: each declared hook exists, is executable, carries a Purpose header, that
`HOOKS.md` documents the tokens, that `post_update_hook.sh` carries the wiring, and that the hooks are
**fail-soft**.

A CLEAN disposable fixture root (stub scripts with §11.4.18 headers, the documentation tokens, a
`post_update_hook.sh` carrying the wiring tokens) that MUST PASS under `--structural-only`, then
fifteen mutations on fresh copies:

| # | Mutation |
| --- | --- |
| 1–3 | an event hook missing / installer not executable / a hook without a Purpose header |
| 4–5 | `HOOKS.md` missing the `statusLine` token / `HOOKS.md` absent |
| 6 | `post_update_hook.sh` without the wiring |
| 7 | `post_update_hook.sh` default is **not** dry-run (a destructive default) |
| 8 | a hook that **exits 1** on garbage stdin (fail-soft broken) |
| 9 | a hook that **prints noise** on garbage stdin |
| 10–11 | toolkit wrapper missing / a hook with a syntax error |
| 12–13 | the mutant table missing / the mutant table does not compile |
| 14 | `jq`/`git`/`go` absent **without** `--structural-only` → gate MUST exit `2` |
| 15 | the hermetic suite exits `2` (environment) → gate MUST exit `2`, not FAIL `1` |

Case 8/9 is the fail-soft contract: a hook runs on every tool call, so a hook that dies or chatters on
unexpected input degrades the whole session. Case 14 is the review-2 finding — it **was** an
honest-looking SKIP that produced `rc 0`, which is exactly the false-null class this family keeps
closing. Case 15 is subtler: an *environment* failure inside the suite must propagate as `2`, not be
laundered into a content FAIL `1`.

## Prerequisites

`bash`, `jq`, `git`, `go`, `sed`, `mktemp -d`, and the gate. Temp fixture under `$TMPDIR`, removed on
`EXIT`. No network, no real-tree edit.

## Usage examples

```bash
bash scripts/gates/cm_label_sync_hooks_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | gate FAILs on every mutation AND PASSes on the clean fixture |
| `1` | an expectation was violated |
| `2` | the gate script is missing |

As with its siblings, the gate's own `2` (cannot determine, cases 14/15) and this test's `2` (gate
missing) share a number; the printed lines are the unambiguous record.

## What a FAIL means, and the top three causes

1. **Case 14 returned `0`** — an absent toolchain reads as a pass. That was a real, reviewed defect
   and its return would silently disable every hook check on a machine missing `jq`.
2. **Case 8 or 9 survived** — a hook is no longer fail-soft: it fails or prints on garbage stdin. Since
   hooks run on every tool call, this degrades the operator's session rather than reporting a problem.
3. **Case 7 survived** — the post-update hook defaults to applying rather than dry-run, so a pull
   rewrites configuration without consent.

## Related scripts

- `scripts/gates/cm_label_sync_hooks.sh` — the gate.
- `scripts/gates/cm_label_sync_adapters_mutation_test.sh`, `cm_label_sync_core_mutation_test.sh`, `cm_label_sync_mcp_mutation_test.sh`, `cm_label_sync_render_mutation_test.sh` — the other four label-sync pairs.
- `scripts/post_update_hook.sh` — the wiring seam case 6 attacks.
- `Constitution.md` §1.1, §11.4.182, §11.4.201, §11.4.252.

## Last verified

2026-12-05T04:37:00Z — read directly from `scripts/gates/cm_label_sync_hooks_mutation_test.sh`
(lines 1–34 and the tail). Not executed here.
