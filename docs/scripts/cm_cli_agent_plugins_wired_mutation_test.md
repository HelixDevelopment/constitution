# cm_cli_agent_plugins_wired_mutation_test.sh — the §1.1 proof that the CLI-agent plugin wiring gate catches all four regression classes

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:26:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Specificity](#specificity)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_cli_agent_plugins_wired.sh` (§11.4.140 / §11.4.164). The gate asserts
that every action/command a CLI agent is told it can invoke is actually wired: the command file
exists, its SKILL/action metadata is populated, it is documented, and the installer is called from
the post-update hook so a fresh clone gets it.

Four mutations, one per invariant, applied to a **copy of the constitution tree** inside a
`mktemp -d` sandbox (§11.4.14 / §11.4.84 — the real tree is never mutated, so no mutation residue
can ever be staged):

| Case | Mutation | Invariant attacked |
| --- | --- | --- |
| GOLDEN-GOOD | pristine copy | gate MUST PASS |
| `M1` | delete one action's `<name>.md` command file | invariant 3 |
| `M2` | strip the CONFLICT note from `bug.md` | invariant 5 |
| `M3` | remove the `install_cli_agent_plugins.sh` call from `post_update_hook.sh` | invariant 9 |
| `M4` | blank a `SKILL.md` `description:` | invariant 6 |

`M3` is the one that protects a fresh clone: without the installer call in the post-update hook,
every plugin the gate is happy about is absent on a machine that has just pulled.

## Specificity

Each mutation additionally asserts the gate **names the right invariant**. A gate that failed for
an unrelated reason would otherwise be a false-positive pass of this test — the §11.4.201(1)
failure mode in the *test* rather than in the gate.

## Prerequisites

`bash`, `sh`, `cp`, `sed`, `mktemp`, `grep`. The gate script and the constitution tree this script
lives in are read-only inputs. The gate parses clean under `bash -n` and `sh -n` (§11.4.67).

## Usage examples

```bash
bash scripts/gates/cm_cli_agent_plugins_wired_mutation_test.sh
bash scripts/gates/cm_cli_agent_plugins_wired_mutation_test.sh --quiet
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | PASS — the gate is proven non-bluff (1 golden-good + 4 mutations) |
| `1` | FAIL — a mutation did not make the gate fail (the gate itself is defective) |
| `-` | **no environment/BLIND code** |

**Finding — no `2`.** An unreadable tree or a missing gate lands on `1`, i.e. it reads as "the
GATE itself is defective, fix the gate" — a false accusation against the gate when the harness is
what could not run. Reported to the conductor.

Output: one `PASS`/`FAIL` line per mutation, then the verdict line.

## What a FAIL means, and the top three causes

1. **`M3` passed** — the post-update hook no longer installs the plugins, and the gate did not
   notice. Treat it as a §11.4.228/§11.4.164 defect: the wiring exists in the repo and not on a
   fresh clone.
2. **`M4` passed** — an empty `description:` is accepted, so an agent is shown a command with no
   usable trigger text. The action registry then advertises something the agent cannot choose.
3. **A mutation failed but named the wrong invariant** — the invariants have drifted; align the
   gate's invariant numbering with the header before touching either.

## Related scripts

- `scripts/gates/cm_cli_agent_plugins_wired.sh` — the gate.
- `scripts/install_cli_agent_plugins.sh`, `scripts/post_update_hook.sh` — the installer and the hook whose call `M3` removes.
- `scripts/gates/cm_agent_type_label_mutation_test.sh` — the neighbouring agent-surface §1.1 pair.
- `Constitution.md` §1.1, §11.4.140, §11.4.164, §11.4.228, §11.4.84.

## Last verified

2026-12-05T03:26:00Z — read directly from
`scripts/gates/cm_cli_agent_plugins_wired_mutation_test.sh` (lines 1–60 and the tail). Not executed here.
