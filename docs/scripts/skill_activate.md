# skill_activate.sh — the operator/agent CLI for dynamic skill activation

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:58:00Z |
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

The command surface over `skill_activation_lib.sh`. Seven subcommands, each taking an optional
`PROJECT_ROOT` that defaults to `$PWD`:

| Subcommand | Effect |
| --- | --- |
| `list` | the full catalogue, always — discoverability is never traded away |
| `status` | the active set plus the byte budget |
| `activate NAME` | hot-load one skill **now** |
| `deactivate NAME` | release the claim; unlink only if nothing else holds it |
| `prune` | demote every non-core skill to the attic |
| `session-init` | prune, then apply the baseline |
| `gc` | reap claims whose session is dead |

**PRUNE IS THE DEFAULT** in `session-init` (operator decision 2026-09-07) and it **deletes nothing** —
it moves skills aside. Opt out with `HELIX_SKILL_PRUNE=0` for the session, or `prune: false` in the
manifest.

## Prerequisites

`bash`, `jq`, and the sibling `skill_activation_lib.sh`, which is sourced — never duplicated. The
consumer manifest declares the skill sources and the `core` list.

## Usage examples

```bash
scripts/skill_activation/skill_activate.sh list
scripts/skill_activation/skill_activate.sh status /path/to/project
scripts/skill_activation/skill_activate.sh activate my-skill
scripts/skill_activation/skill_activate.sh deactivate my-skill
HELIX_SKILL_PRUNE=0 scripts/skill_activation/skill_activate.sh session-init
scripts/skill_activation/skill_activate.sh gc
```

Exit `0` on success; `1` on failure, always with an explicit reason on stderr.

## Edge cases

**A name the library cannot resolve is a failure, not a no-op.** `activate` on an unknown name prints
the catalogue hint and exits `1`; a command that silently does nothing is indistinguishable from one
that ran and found nothing.

**A CORE skill cannot be deactivated.** The refusal names the manifest that declares it core, so the
fix (edit the manifest) is obvious rather than guessed at.

**Re-activating an already-active skill is a success no-op** that says so, and records the claim for the
current session — the claim registry is what keeps a second session from unlinking a skill the first is
using.

**`prune` on an empty active set says "nothing active to prune" and exits 0**, rather than treating an
empty queue as an error.

**Deactivation while another live session claims the skill unlinks nothing.** The skill stays until the
last claimant releases it; only then does `deactivate` (or `gc`) remove the link.

## Internal behaviour

The script resolves the project root through `sa_project_root`, sources the library, and dispatches on
the first argument. `activate` resolves the name in the catalogue, creates the active directory, links
the skill and records the claim. `deactivate` checks `core` status, then the live claimants, then
unlinks. `prune` enumerates the active set, keeps the core set, and moves the rest into the attic under
the state directory. `session-init` chains prune and the baseline. `gc` walks the claim registry and
reaps dead sessions. Every path prints what it did; nothing is silent.

## Related scripts

`skill_activation_lib.sh` (the engine) · `skill_budget_gate.sh` (refuses a surface that exceeds its
budget in either render mode) · `resolve_engine.sh` / `skill-activate-wrapper.sh` (invocation from a
host without the submodule) · `test_skill_activation.sh` (the paired-mutation suite).

## Last verified

2026-11-04.
