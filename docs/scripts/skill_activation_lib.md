# skill_activation_lib.sh — dynamic, on-demand skill/extension activation (the library)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:56:00Z |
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

The engine that keeps the agent's **active** skill surface at the minimum needed right now, so the
per-turn cost of the available-skills list stays small, while every other skill remains discoverable
and one command away.

The motivation is measured, not assumed: on this host (2026-09-07, claude 2.1.263) a 955-skill pool
renders as ~29 KB (~7.3K tokens) of skill names in **every** turn's system prompt, and a
description-eager render of the same pool would be ~423 KB (~106K tokens/turn) — a 14× cliff that an
upstream change could introduce with no gate watching.

It is project-agnostic: it knows no project name, no layout and no skill names. The consumer supplies
its manifest as DATA, and the library is inherited by reference rather than copied into a consumer.

## Prerequisites

`bash`, `jq` for the manifest and title parsing, and `CLAUDE_CONFIG_DIR` (or the session fallback) for
the session identity the claim registry is keyed on. The manifest is the consumer's declaration of its
skill sources and its `core` list.

## Usage examples

```bash
. scripts/skill_activation/skill_activation_lib.sh
root="$(sa_project_root "${1:-$PWD}")"
sa_find_skill my-skill "$root"          # resolve a name to its source SKILL.md
sa_is_active "$root" my-skill && …       # cheap presence test
sa_claim my-skill                        # record this session's claim
sa_live_claimants my-skill               # sessions still alive holding a claim
```

## Edge cases

**ACTIVATION hot-loads; DEACTIVATION does not hot-unload — and the library never pretends otherwise.**
Both facts were proven first-hand: creating `<project>/.claude/skills/<name>/SKILL.md` makes the skill
appear in an already-running session, while deleting it left the same session able to invoke the skill
from cache. The saving therefore is a minimal session-start baseline plus on-demand growth; claiming
that deactivation frees tokens in a live session would be a bluff.

**Every failure is loud.** `sa_die` prints `SKILL-ACTIVATION-FAILED: …` and returns non-zero, so the
agent is told the skill is unavailable instead of assuming it is present.

**Claims are per session and liveness is checked.** `sa_session_id` derives the session from
`CLAUDE_CONFIG_DIR`; `sa_session_alive` decides whether a claimant still exists, which is what makes
`gc` able to reap dead claims without touching a live one.

**Relative links are absolutized deliberately where the platform needs it.** `sa_absolutize_relative_links`
exists because an activated directory link must resolve when the platform reads it, and a relative link
evaluated from the wrong base silently points nowhere.

## Internal behaviour

`sa_*` helpers cover root resolution (`sa_project_root`), paths (`sa_active_dir`, `sa_state_dir`,
`sa_attic_dir`, `sa_pool_dirs`), manifest access (`sa_parse_manifest`, `sa_manifest_path`,
`sa_manifest_scalar`, `sa_is_core`, `sa_prune_enabled`), catalogue lookup (`sa_find_skill`,
`sa_is_active`), and the claim registry (`sa_claim`, `sa_unclaim`, `sa_live_claimants`). State lives
under `<project>/.claude/.skill-activation/`, with the demoted pool under `pool/`. Nothing here
deletes skill content: prune moves it aside.

## Related scripts

`skill_activate.sh` (the CLI) · `skill_budget_gate.sh` (the surface budget gate) ·
`resolve_engine.sh` (engine discovery for hosts without the submodule) · `skill-activate-wrapper.sh`
(the host-level shim) · `test_skill_activation.sh` (the anti-bluff suite).

## Last verified

2026-11-04.
