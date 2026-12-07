# agent_stack policy module (fail-open defaults · duplicate authority · unbounded hooks)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The pieces](#the-pieces)
- [The safe defaults, and why each one](#the-safe-defaults-and-why-each-one)
- [Usage](#usage)
- [What the applier deliberately will not do](#what-the-applier-deliberately-will-not-do)
- [The verifier's control needle (§11.4.201(7)(b))](#the-verifiers-control-needle-1142017b)
- [Honest boundary](#honest-boundary)

**Authority:** constitution §11.4.252 (fail-closed on dangerous combinations) · §11.4.201(1)(6)(7) (both-direction guards, control needles) · §11.4.232 (bounded hooks) · §11.4.106 (one authority per fact) · §11.4.287 (blast radius) · §11.4.224 (test-first, class gates) · §11.4.18
**Scope:** `scripts/agent_stack/` (the analyzer, the verifier, the applier, the policy DATA file), `scripts/lib/agent_wiring_verdict.sh`, `scripts/gates/cm_agent_stack_no_fail_open.sh`
**Roadmap item:** CON-656 — the fix for audit rows SC-04, SC-05, SC-06, SC-12, SC-14 in `docs/qa/stack_conflict_audit_2026_12_05/AUDIT.md`

## Overview

This module answers one question with evidence: **is every declared CLI-agent
platform configured the way this repository requires, and if not, exactly which key
in which file must change?**

It exists because the 2026-12-05 stack-conflict audit found six defects that are
really three CLASSES, and a per-instance fix would have gone green the moment the
next permissive switch appeared:

| class | what it is | audit rows |
| --- | --- | --- |
| **fail-open default** | a switch whose permissive value silently turns an approval prompt into an approval | SC-04 (Claude Code + Qwen `enableAllProjectMcpServers: true`), SC-05 (Qwen `dont_ask` + `trustDirectories: ["$HOME"]`) |
| **duplicate authority** | two places declare the same fact, at most one can win, and the loser drops a capability silently | SC-06 (opencode `opencode.json` **and** `opencode.jsonc` with incompatible `mcp` schemas, plus two Jev plugin dirs), SC-12 (Claude Code MCP state in four places) |
| **unbounded hook** | a hook with no timeout: a hook that can stall every tool call with no bound | SC-14 (all four Claude Code hooks) |

The instances live in **DATA** (`scripts/agent_stack/policy.tsv`), so a NEW
instance of a known class fails the same gate the moment it is declared, and a
consuming project can declare its own platform roster without editing code
(§11.4.35, §11.4.28 decoupling).

## The pieces

| file | role |
| --- | --- |
| `policy.tsv` | the declared posture: one row per (platform, file, key). Five row kinds: `fail_open`, `hook_required`, `authority`, `plugin_dir`, `hook_emitter`, plus `grant` for MCP permission grants. |
| `agent_stack_lib.py` | the ONE implementation: policy parsing, JSON/JSONC loading, home-root detection, rule evaluation with a control needle per rule, the analyzer. |
| `verify_agent_stack_policy.py` | read-only verifier (CLI) + `--selftest` golden fixtures. Never writes. |
| `apply_agent_stack_policy.py` | the applier: dry-run by default, `--apply` to write. Backup-first, atomic, idempotent, never deletes (a twin is MOVED, a grant is pruned only on an explicit flag). |
| `../../scripts/lib/agent_wiring_verdict.sh` | the SC-09 classifier the post-update hook uses: PASS / EXTERNAL / DEFECT. |
| `../../scripts/gates/cm_agent_stack_no_fail_open.sh` | the class gate (§11.4.224), with a paired §1.1 mutation test beside it. |

## The safe defaults, and why each one

| key | safe value | why (evidence) |
| --- | --- | --- |
| `enableAllProjectMcpServers` (Claude Code, everywhere) | `false` | `true` launches **any** cloned repository's `.mcp.json` server commands with no approval prompt. Post-update STEP 3 *writes* `.mcp.json`, so the stack routinely mutates the auto-trusted file. |
| `mcp.enableAllProjectMcpServers` (Qwen) | `false` | same mechanism, measured set to `true` in the audit. |
| `general.defaultPermissionMode` (Qwen) | `ask` | `dont_ask` grants tool use with no prompt. Measured under `general`, **not** `permissions` — the audit row printed them separately. |
| `permissions.trustDirectories` (Qwen) | an explicit list of the roots actually worked in | the audit found the entire `$HOME`, so every checkout under it inherited trust. |
| `permissions.defaultMode` (Claude Code) | `default` | `bypassPermissions` is the Claude Code spelling of "never ask". Forward guard: no host instance was measured. |
| `permission` (opencode) | `ask` | `allow` is the same shape in opencode's schema. Marked `UNCONFIRMED` for the host in the policy note. |
| every hook entry | an integer `timeout` in 5..300 s | a hook with no timeout stalls every tool call when what it calls hangs; two of the four measured hooks do network I/O. |

**A permissive value is never a silent default.** If an operator genuinely needs
one, they must say so on the record: put the key in a place this policy does not
govern (a project-local settings file the operator owns), or declare an explicit
waiver (§11.4.271) and a tracked item — never by flipping the default back.

## Usage

```bash
# read-only: what does this host look like against the declared posture?
python3 scripts/agent_stack/verify_agent_stack_policy.py --home "$HOME" --root .

# machine-readable, for a gate or a dashboard
python3 scripts/agent_stack/verify_agent_stack_policy.py --json --home "$HOME" --root .

# what WOULD be changed (the default: nothing is written)
python3 scripts/agent_stack/apply_agent_stack_policy.py --home "$HOME" --root . \
        --trust-root "$PWD"

# write it (this is the operator's explicit act)
python3 scripts/agent_stack/apply_agent_stack_policy.py --home "$HOME" --root . \
        --trust-root "$PWD" --apply

# prove the analyzer's own classes fire (and do not over-fire)
python3 scripts/agent_stack/verify_agent_stack_policy.py --selftest

# the class gate
bash scripts/gates/cm_agent_stack_no_fail_open.sh
bash scripts/gates/cm_agent_stack_no_fail_open_mutation_test.sh
```

Exit codes (verifier and gate): `0` PASS · `1` FAIL · `2` BLIND (undecided — never
a pass) · `3` SKIP-only · `4` usage/internal error. The applier exits `1` when it
refused at least one file, `0` otherwise, and reports `UNCHANGED` when there is
nothing to do.

## What the applier deliberately will not do

* It never writes into a file it cannot parse (`§11.4.252` fail closed) — it prints
  `REFUSED` and leaves the file byte-identical.
* It never deletes: a duplicate config is MOVED to `<file>.superseded.<UTC>` and a
  duplicate plugin directory to `<dir>.superseded.<UTC>`, so `mv` puts it back.
* It never prunes a permission grant unless `--prune-dangling-grants` is passed.
* It never prints, copies into a log, or re-emits a credential value; a backup is
  created `0600` **from birth** (`O_EXCL` with the mode on `open`) so a config that
  holds a key cannot become world-readable through the umbrella (§11.4.10).
* It never guesses a trust list: `--trust-root` (default: the `--project` roots) is
  the only source, and an empty result trusts nothing rather than everything.

## The verifier's control needle (§11.4.201(7)(b))

The dangerous direction here is a **false null**: "no dangerous key found" is what a
clean config and an unreadable config both look like. So:

1. every rule must FIRE on a synthetic artifact carrying its own declared dangerous
   value before it is allowed to report PASS on a real file (`rule_fires_on_needle`);
2. a file that exists but cannot be parsed is **BLIND**, never clean;
3. `--selftest` runs a golden-bad fixture (all 12 targeted rules must FAIL), a
   golden-good fixture (nothing may FAIL — the §11.4.201(1) false-refusal guard), a
   negative control (a grant naming a DECLARED server must not fire) and a blind
   fixture (an unparseable file must be BLIND).

## Honest boundary

* It judges the keys **declared in `policy.tsv`**. A permissive switch nobody has
  declared is not covered — adding one row is the fix, and that is the point of the
  DATA design.
* A `PASS` means "the declared posture holds on these files"; it does not prove an
  agent platform behaves well (§11.4.108 four-layer evidence is separate).
* Host posture is REPORTED by the gate and enforced only when
  `HELIX_AGENT_STACK_ENFORCE=1`: this repository cannot change an operator's home
  from a build, and a hard failure on an un-applied host would be a false refusal.
* Qwen has no `PreToolUse` guard equivalent to `scripts/hooks/guard-destructive-paths.py`;
  that asymmetry is a recorded §11.4.280 coverage gap, not something this module hides.

Related: [`../guides/agent_stack_safe_defaults_guide.md`](../guides/agent_stack_safe_defaults_guide.md) ·
[`../faq/agent_stack_faq.md`](../faq/agent_stack_faq.md) ·
[`../manuals/hooks_manual.md`](hooks_manual.md) ·
[`../guides/security_hardening_scripts.md`](../guides/security_hardening_scripts.md)
