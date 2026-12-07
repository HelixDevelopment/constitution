# test_install_agent_label_defs.sh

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
- [What it covers](#what-it-covers)
- [Exit codes](#exit-codes)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.182 / §11.4.231(F) / §11.4.164 / §11.4.224(A)
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_install_agent_label_defs.sh`

## Overview

Hermetic test suite for
[`install_agent_label_defs.sh`](install_agent_label_defs.md) **and its wiring into
`scripts/post_update_hook.sh`** — the §11.4.164 seam that must regenerate the label
definitions on every constitution pull.

It proves the installer derives the track→branch set from the consumer's
`config/multitrack/<host>.yaml` (resolving glob `branch_pattern:` entries from the
track checkout's git HEAD), writes into `<project>/.claude/agents`, is idempotent,
never touches hand-made agents, prunes only genuine generated files of
no-longer-configured tracks, and that the post-update hook actually runs it.

## Prerequisites

- `bash`, `git`, and a scratch dir under `${TMPDIR:-/tmp}` (removed on exit).
- No network and no real account.

## How to run

```text
bash scripts/multitrack/test_install_agent_label_defs.sh
```

No arguments, no environment inputs, no RED_MODE switch.

## What it covers

- **track→branch derivation** from the consumer config, including a glob
  `branch_pattern:` resolved from the track mount's HEAD, and an unresolvable
  track being *reported and skipped* rather than guessed;
- **idempotency**: a second install is byte-identical;
- **hand-made agents are never touched** (exit 3 territory) and hand-edited
  generated files are never overwritten (exit 4);
- **pruning is narrow**: only genuine `T<N>-*.md` files whose (track, branch) is no
  longer declared, and only those inside the run's `--models`/`--efforts` filter —
  a partial run must not prune files outside its filter;
- **the §11.4.164 hook** regenerates the definitions on a simulated pull.

## Exit codes

`0` only if every case passes.

## Edge cases and failure modes

- **Pruning with no usable consumer config prunes nothing.** That is deliberate:
  nuking a project's agent definitions because its config went missing would be
  far worse than leaving stale files.
- A **declared** track whose branch cannot be resolved keeps its files (reported,
  not pruned) — the distinction between "no longer declared" and "cannot resolve
  right now" is load-bearing.
- Two declared branches of one track that sanitise to the same type names are a
  COLLISION: the first is kept, the second skipped and reported, so reruns do not
  flip-flop.
- Nothing here proves the definitions' model/effort are honoured by a dispatch —
  see the honest boundary in
  [`install_agent_label_defs.sh`](install_agent_label_defs.md).

## Related scripts

- [`install_agent_label_defs.sh`](install_agent_label_defs.md) — unit under test.
- [`gen_agent_label_defs.sh`](gen_agent_label_defs.md) — the generator it drives.
- [`test_gen_agent_label_defs.sh`](test_gen_agent_label_defs.md) — the generator's
  own suite.

## Last verified

2026-12-04 — the asserted properties, the pruning rules and the collision handling
re-read from the working tree.
