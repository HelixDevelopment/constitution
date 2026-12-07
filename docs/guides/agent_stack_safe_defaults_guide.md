# Agent-stack safe defaults — the guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:00:00Z |
| Status | active |

## Table of contents

- [Why you are here](#why-you-are-here)
- [The safe defaults, in one table](#the-safe-defaults-in-one-table)
- [Do it in three commands](#do-it-in-three-commands)
- [How to opt out of a safe default on purpose](#how-to-opt-out-of-a-safe-default-on-purpose)
- [Rolling back](#rolling-back)
- [What to keep in mind afterwards](#what-to-keep-in-mind-afterwards)

**Audience:** an operator (or an agent acting for one) who has just pulled this
constitution onto a host whose agent stack was wired by hand.

## Why you are here

Cloning a repository is normally a safe read. In a stack configured the way the
2026-12-05 audit measured it, it was not: `enableAllProjectMcpServers: true` meant
**any** cloned repository's `.mcp.json` server commands launched with no approval
prompt, and Qwen's `trustDirectories: ["$HOME"]` + `defaultPermissionMode: dont_ask`
meant every checkout under your home directory was pre-trusted with every tool
pre-approved. Add four hooks with no timeout (two of them doing network I/O) and a
hung endpoint can stall every tool call with no bound.

None of that is a bug in a tool. It is a set of defaults, and defaults are fixable.

## The safe defaults, in one table

| platform | key | safe value | what breaks if you leave it permissive |
| --- | --- | --- | --- |
| Claude Code | `enableAllProjectMcpServers` | `false` | a cloned repo's `.mcp.json` runs its commands unprompted |
| Claude Code | `permissions.defaultMode` | `default` | `bypassPermissions` never asks again |
| Qwen | `mcp.enableAllProjectMcpServers` | `false` | same as Claude Code |
| Qwen | `general.defaultPermissionMode` | `ask` | `dont_ask` approves every tool |
| Qwen | `permissions.trustDirectories` | an explicit list | listing `$HOME` trusts every checkout under it |
| opencode | `permission` | `ask` | `allow` approves everything |
| Claude Code | every hook's `timeout` | 5..300 s | an unbounded hook stalls every tool call |

## Do it in three commands

```bash
# 1. look (nothing is written; this is the default)
python3 scripts/agent_stack/apply_agent_stack_policy.py \
        --home "$HOME" --root "$PWD" --trust-root "$PWD"

# 2. write it (the operator's explicit act)
python3 scripts/agent_stack/apply_agent_stack_policy.py \
        --home "$HOME" --root "$PWD" --trust-root "$PWD" --apply

# 3. verify
python3 scripts/agent_stack/verify_agent_stack_policy.py --home "$HOME" --root "$PWD"
```

`--trust-root` is repeatable; pass each project root you actually work in. The
applier writes **only** those paths into `trustDirectories`. An empty list trusts
nothing, which is the safe direction.

## How to opt out of a safe default on purpose

Three legitimate routes, in ascending order of visibility:

1. **Scope it.** Put the permissive key in a settings file this policy does not
   govern — for example a project-local `.claude/settings.local.json` for one
   throwaway repository. The gate's repo-scope assertion does not read your home.
2. **Declare it.** Add a row to `scripts/agent_stack/policy.tsv` for your platform
   with your tolerated value, and say why in the `note` column. A declaration is a
   decision on the record; a silent default is not.
3. **Waive it.** Record a §11.4.271 waiver: a rostered non-producer authoriser, an
   unelapsed expiry, and a tracked §11.4.197 item naming the debt. A waiver is the
   only path that leaves the danger in place while still shipping.

What is **not** a route: flipping the default back and saying nothing. That is the
fail-open class this module exists to catch, and the gate will report it.

## Rolling back

Every write leaves a recoverable artefact next to the file:

```bash
# the pre-change bytes (mode 0600)
ls ~/.claude/settings.local.json.agent-stack.bak.*
cp ~/.claude/settings.local.json.agent-stack.bak.<UTC> ~/.claude/settings.local.json

# a retired duplicate config / plugin directory
mv ~/.config/opencode/opencode.jsonc.superseded.<UTC> ~/.config/opencode/opencode.jsonc
mv ~/.config/opencode/plugin.superseded.<UTC> ~/.config/opencode/plugin
```

The applier never deletes. It MOVES a duplicate aside and copies before it writes.

## What to keep in mind afterwards

* **The decision-layer (Jev) hooks need the same budget.** Their SDK timeout must
  be strictly smaller than the hook timeout, or the hook times out before the SDK
  answers and every call records a degradation.
* **A permissive switch you cannot see is still a switch.** Qwen has no
  `PreToolUse` guard equivalent to `scripts/hooks/guard-destructive-paths.py`; on
  Qwen the destructive-command class is unguarded (§11.4.280 honest gap).
* **The gate does not enforce your home by default.** It reports. Enforcement is
  `HELIX_AGENT_STACK_ENFORCE=1`, which the release/QA path sets; that is a
  deliberate seam, because a build cannot fix your home and a hard failure on an
  un-applied host would only teach you to bypass the gate.

Related: [`../manuals/agent_stack_policy_manual.md`](../manuals/agent_stack_policy_manual.md) ·
[`../faq/agent_stack_faq.md`](../faq/agent_stack_faq.md) ·
[`security_hardening_scripts.md`](security_hardening_scripts.md)
