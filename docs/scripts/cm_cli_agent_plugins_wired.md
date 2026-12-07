# cm_cli_agent_plugins_wired.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
The `CM-CLI-AGENT-PLUGINS-WIRED` gate for **§11.4.140** (the action-directive registry and its five invocation
forms) and **§11.4.164** (the post-update auto-propagation seam).

The constitution ships its action directives as **native CLI-agent artefacts**: a Claude Code plugin (`helix`)
whose slash commands are *generated* from `actions/registry.yaml`, a local marketplace that publishes it, and
Agent Skills that teach the agent when to reach for them. The auto-load seam is
`scripts/post_update_hook.sh` → `scripts/install_cli_agent_plugins.sh`.

The gate asserts **nine** invariants that together prove the wiring is real — a newly-registered directive is
provably reachable, no collision is silently shadowed, and the auto-load seam actually calls the installer.
Every invariant is a real condition on a real artefact; the drift check **re-runs the generator** rather than
trusting a mtime or a marker (§11.4.201 — no proxy signals).

| # | Invariant |
| --- | --- |
| 1 | **MARKETPLACE** — `.claude-plugin/marketplace.json` is valid JSON, lists the `helix` plugin, its `source` resolves to a real directory. |
| 2 | **PLUGIN** — `plugins/helix/.claude-plugin/plugin.json` is valid JSON with `name == "helix"`. |
| 3 | **COMMAND PAIR** — for *every* registry action, both `commands/<lc>.md` and `commands/default-<lc>.md` exist and are non-empty (this is what makes a new directive provably *reachable*). |
| 4 | **FRONTMATTER** — every generated command file carries YAML frontmatter with a **non-empty** `description` (an empty one is not loadable). |
| 5 | **CONFLICT NOTE** — every action whose registry `slash_conflicts` is non-empty carries the CONFLICT note, so a bare-name collision with a host built-in is never silently shadowed. |
| 6 | **SKILLS** — every skill dir with a `SKILL.md` has `name:` and a non-empty `description:`, plus an executable `register.sh`; at least `--min-skills` such skills exist. |
| 7 | **SCRIPTS** — generator and installer exist and are executable. |
| 8 | **DRIFT** — regenerating in a `mktemp -d` sandbox reproduces exactly the committed command set; a stale, hand-edited or leftover command set FAILs. |
| 9 | **AUTOLOAD SEAM** — `post_update_hook.sh`'s `install_action_plugins()` actually **calls** `install_cli_agent_plugins.sh`; the seam is wired, not merely present. |

## Prerequisites
- `bash`, `sh`, `python3`, `sha256sum`, `mktemp`, `cp`, `find`.
- A constitution root containing `.claude-plugin/marketplace.json`, `plugins/helix/**`, `actions/registry.yaml`,
  `skills/*/SKILL.md` and the four scripts named above.
- No writes into `<root>`: invariant 8 works entirely inside a `mktemp -d` sandbox removed by an EXIT trap.

## Usage examples
```bash
# the pre-build invocation, root = two levels above the gate
bash scripts/gates/cm_cli_agent_plugins_wired.sh

# explicit root (how the mutation test points at a MUTATED COPY, §11.4.84)
bash scripts/gates/cm_cli_agent_plugins_wired.sh --root /tmp/mutant

# require more registered skills before the gate will pass
bash scripts/gates/cm_cli_agent_plugins_wired.sh --min-skills 5

# only FAIL / verdict lines
bash scripts/gates/cm_cli_agent_plugins_wired.sh --quiet
```
Flags: `--root <dir>`, `--min-skills <n>` (default 3), `--quiet`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every one of the nine invariants holds. |
| `1` | One or more invariants FAILed. |
| `2` | Usage error — unknown argument. |

This gate has **no BLIND exit**, and that is a design decision worth understanding rather than a gap. Every
input it needs is a tracked artefact of the constitution itself, so "the marketplace JSON is missing" or "the
registry cannot be read" is a **FAIL (1)**, not an undecidable read: a missing wiring artefact *is* the wiring
defect the gate exists to catch. The only thing exit 2 covers is your command line. Do not report exit 1 here
as "the gate was blind".

## Edge cases
- **The registry is never re-parsed by this gate.** Actions are read through the library's `apx_list_actions`,
  so this gate and the command generator can never disagree about which directives exist.
- **Empty `description` is a FAIL, not a cosmetic nit.** §11.4.140's slash commands are loadable only with a
  non-empty description; an empty one is an invisible directive.
- **A shadowed collision FAILs via invariant 5.** If a directive's bare `/name` collides with a host built-in
  and the command file omits the CONFLICT note, users silently get the host command instead.
- **Invariant 8 is the expensive one** — it re-runs the generator. That cost is deliberate: a mtime or marker
  check is a proxy, and a proxy is exactly what §11.4.201 forbids for a load-bearing guard.
- **Parses clean under both `bash -n` and `sh -n`** (§11.4.67), so it can be dropped into a POSIX-only harness.

## Internal behaviour
Resolve `ROOT` from `SELF_DIR/../..` unless `--root` overrides; then run invariants 1–9 in order, each printing
one PASS/FAIL line, incrementing a shared failure counter. Invariant 8 stages a regeneration in `mktemp -d`,
diffs it against the committed `commands/` tree, and lets the EXIT trap clean up. Invariant 9 greps the
post-update hook for an actual *call* to the installer, not for a mention of its name.

## Related scripts
- `scripts/generate_agent_prefix_commands.sh` — the command generator under test.
- `scripts/install_cli_agent_plugins.sh` — the installer under test.
- `scripts/action_prefix_lib.sh` — the registry reader (`apx_list_actions`).
- `scripts/hooks/post_update_hook.sh` — the §11.4.164 seam under test.
- `scripts/gates/cm_cli_agent_plugins_wired_mutation_test.sh` — the paired §1.1 mutation test; it points the
  gate at a mutated copy via `--root` and proves each invariant can refuse.
- Docs: `docs/scripts/action_prefix_lib.md`.

## Last verified
2026-12-04 — the nine invariants, flags, sandbox discipline and exit contract read from
`scripts/gates/cm_cli_agent_plugins_wired.sh` (410 lines) in this worktree.
