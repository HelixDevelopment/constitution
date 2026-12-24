# Skill Activation FAQ — why a deactivate was refused, why a prune said KEPT ACTIVE, and what exit 3 means

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-24T21:29:34Z |
| Status | active. Answers derived from the actual failure and refusal paths in |

## Table of contents

- [Commands and refusals](#commands-and-refusals)
  - [`deactivate` said "declared CORE … refusing". How do I actually stop it being active?](#deactivate-said-declared-core-refusing-how-do-i-actually-stop-it-being-active)
  - [`deactivate` printed "KEPT ACTIVE … still claimed by another live session". But I am the only one here.](#deactivate-printed-kept-active-still-claimed-by-another-live-session-but-i-am-the-only-one-here)
  - [`activate` exits 1 with "could not be activated (link created but SKILL.md unreadable)".](#activate-exits-1-with-could-not-be-activated-link-created-but-skillmd-unreadable)
  - [`activate NAME` says "is not in any configured skill source".](#activate-name-says-is-not-in-any-configured-skill-source)
- [Prune](#prune)
  - [`prune` printed KEPT ACTIVE for some skills. Is that a failure?](#prune-printed-kept-active-for-some-skills-is-that-a-failure)
  - [Is prune deleting my skills?](#is-prune-deleting-my-skills)
  - [I pruned, but the token count in this session did not drop.](#i-pruned-but-the-token-count-in-this-session-did-not-drop)
  - [`list` got shorter after pruning — did something get destroyed?](#list-got-shorter-after-pruning-did-something-get-destroyed)
  - [`prune DISABLED … active set left untouched` — why?](#prune-disabled-active-set-left-untouched-why)
- [Session identity and liveness](#session-identity-and-liveness)
  - [What session id am I, and why does it look like that?](#what-session-id-am-i-and-why-does-it-look-like-that)
  - [Does "cannot determine liveness" exist, or is a session always alive or dead?](#does-cannot-determine-liveness-exist-or-is-a-session-always-alive-or-dead)
  - [`gc` removed claim directories. Could it remove a live session's claim?](#gc-removed-claim-directories-could-it-remove-a-live-sessions-claim)
- [The budget gate](#the-budget-gate)
  - [`skill_budget_gate.sh` FAILs on the description render when nothing is wrong with my session.](#skill_budget_gatesh-fails-on-the-description-render-when-nothing-is-wrong-with-my-session)
  - [`skill_budget_gate.sh` exits 2 and says BLIND. Is my project broken?](#skill_budget_gatesh-exits-2-and-says-blind-is-my-project-broken)
  - [Can I raise the limits?](#can-i-raise-the-limits)
- [Modes and hosts](#modes-and-hosts)
  - [`resolve_engine.sh` exits 3. What exactly does 3 mean?](#resolve_enginesh-exits-3-what-exactly-does-3-mean)
  - [Does this work on a project that does not vendor the constitution?](#does-this-work-on-a-project-that-does-not-vendor-the-constitution)
  - [Why does `status` say "approx tokens" instead of a number?](#why-does-status-say-approx-tokens-instead-of-a-number)
- [Governance](#governance)
  - [Someone wants to "fix" pruning out because §11.4.122 forbids removing capabilities. Should they?](#someone-wants-to-fix-pruning-out-because-114122-forbids-removing-capabilities-should-they)
  - [Is a pruned skill a "gap" I must report?](#is-a-pruned-skill-a-gap-i-must-report)

`scripts/skill_activation/` (mainly `skill_activate.sh` and `skill_activation_lib.sh`). Full
contract: [the manual](../manuals/skill_activation_manual.md). Task walkthrough:
[the guide](../guides/skill_activation_guide.md).

---

## Commands and refusals

### `deactivate` said "declared CORE … refusing". How do I actually stop it being active?

You cannot deactivate a core skill, by design — `deactivate` checks `sa_is_core` before anything
else and exits 1. Core is what every session opens with. If it should not be core, edit `core:` in
your manifest (`.helix/skill-manifest.yaml`, else the shipped default) and re-run `session-init`.
Editing the manifest is the intended path; `rm`-ing the link is not, because the next
`session-init` puts it straight back.

### `deactivate` printed "KEPT ACTIVE … still claimed by another live session". But I am the only one here.

Then a claim file exists whose session is **provably** alive: `sa_live_claimants` treats a claim as
live only when some process's `/proc/<pid>/environ` contains that exact `CLAUDE_CONFIG_DIR=`
value. So one of these is true:

- you have another agent session running under a different config dir (`.claude-claude5` is a
  different session from `.claude-claude3`, by design — concurrent aliases are separate claimants);
- you share **one** config dir across two concurrent sessions, in which case they share one claim
  identity by construction and are counted as ONE claimant. Separate them with
  `HELIX_SKILL_SESSION=<distinct-name>`.

### `activate` exits 1 with "could not be activated (link created but SKILL.md unreadable)".

The link was created and then proven unreadable, so the script **removed it again** — you are left
exactly as you started. Three usual causes: the target directory vanished between resolution and
linking; a relative link that dangles from `.claude/skills/`'s depth (the script prefers
`hc_ln_relative` and falls back to an absolute target precisely to avoid this); or the skill
directory has no `SKILL.md`, or has it in the wrong case (`skill.md`).

Look at the path in the message. Do not "fix" this by creating the link by hand — that recreates
exactly the unproven state the check exists to prevent.

### `activate NAME` says "is not in any configured skill source".

`NAME` did not resolve to `<source>/<name>/SKILL.md` in any pool source. Check, in this order:

1. the spelling — `list` prints every name it can see, copy it from there;
2. that the containing source directory exists. A missing source is reported as
   `source not found, skipped: <dir>`; if you saw that WARN, your manifest lists a directory that
   is not there (a relative source resolves against the **project root**, not against your cwd);
3. that the directory contains an exact-case `SKILL.md`.

## Prune

### `prune` printed KEPT ACTIVE for some skills. Is that a failure?

No — it is a refusal that keeps the previous state, which is the safe direction. Prune refuses (and
leaves the skill **active**) in four situations, each with its own message:

| Message contains | Reason |
| --- | --- |
| `claimed by another live session` | reference counting (§11.4.119/§11.4.176): one session never strips a skill another is using |
| `attic already holds an entry of that name` | never clobber preserved content (§9.2) |
| `demotion to attic failed` | the move failed or landed unreadable — it was reverted |
| `not resolvable in any pool source and could not be made re-activatable` | pruning it would make it unfindable, which is the one forbidden outcome |

`prune` always exits 0 and reports counts on its last line: `pruned=<n>
kept-for-other-session=<n> refused=<n>`. Read the counts — the exit code tells you nothing.

### Is prune deleting my skills?

No. A symlink loses only the **link**; its target is untouched. A real directory is **moved** to
`.claude/.skill-activation/pool/` (the attic), which is itself a pool source, so the skill stays
listed by `list` and comes back with `activate NAME`. Zero bytes are destroyed. That is why this is
not a §11.4.122 silent removal: every pruned skill is still listed, still activatable, still present.

### I pruned, but the token count in this session did not drop.

Correct, and expected. Deactivation and prune do **not** hot-unload skills the platform has already
cached (measured: deleting the directory did not remove it from the running session). The saving
lands at the **next session start**. Activation is the opposite: it hot-loads immediately.

So the honest statement is "the next session's baseline is N bytes smaller", never "we freed N tokens
just now".

### `list` got shorter after pruning — did something get destroyed?

`list` should keep the same names, because the attic is appended as a pool source. If it really
shrank, then a name resolved in no remaining source, which prune is supposed to refuse. Take that
seriously: compare `ls .claude/.skill-activation/pool/` with the names that disappeared and treat a
genuine shortfall as a defect to report, not as acceptable cleanup. (Also check you are not reading
a `list` that ran with a different manifest — `list`'s first line names the manifest it used.)

### `prune DISABLED … active set left untouched` — why?

Either `HELIX_SKILL_PRUNE` is set to `0|false|no|off`, or your manifest has `prune: false`, or you
inherited the variable from a parent shell. Env wins over manifest. Print it:
`echo "${HELIX_SKILL_PRUNE:-<unset>}"`.

Deliberately, the opt-out is per session and per project. Removing the escape hatch makes people stop
running `session-init` entirely, and the surface grows back with nothing watching it.

## Session identity and liveness

### What session id am I, and why does it look like that?

`$HELIX_SKILL_SESSION`, else the basename of `$CLAUDE_CONFIG_DIR`, else `default`; then leading dots
are stripped and `/` becomes `_`. So `.claude-claude5` reports as `claude-claude5`.

The dot-strip is load-bearing, not cosmetic: a claim file named `.claude-claude5` was invisible to
the `for f in "$dir"/*` reader, so claims were written and never read — reference counting silently
never blocked anything while reporting itself as concurrency-safe. That is precisely the
false-negative class §11.4.201 forbids, and it was found by this engine's own paired test.

### Does "cannot determine liveness" exist, or is a session always alive or dead?

It exists. On a host without `/proc` (macOS) `sa_session_alive` returns "cannot determine", and the
caller falls back to TTL-based staleness, reported as such. An unreadable `/proc/<pid>/environ`
(another user, hardened proc) is treated as "we cannot see it", **not** as death — killing a live
session's claim because of a permission boundary would be the wrong failure direction.

### `gc` removed claim directories. Could it remove a live session's claim?

No. A claim directory is removed only when it is **empty**, and claim files are deleted by `gc`'s
liveness pass only for sessions proven dead. If a live session's claim file survived, `rmdir` fails
on the non-empty directory and the count stays at zero.

## The budget gate

### `skill_budget_gate.sh` FAILs on the description render when nothing is wrong with my session.

That is the gate doing its job. It budgets **both** render modes because the per-turn cost depends on
a platform choice you do not control — name-only versus name+description is roughly a 14× difference.
A surface that is safe today can be one upstream release away from catastrophe, so the gate refuses
to certify it. Either reduce the active set (`session-init`, then deactivate what you do not need) or
raise `HELIX_SKILL_BUDGET_DESC_BYTES` deliberately and record why.

### `skill_budget_gate.sh` exits 2 and says BLIND. Is my project broken?

The gate could not measure the skill surface: `<root>/.claude/skills` is missing, is not a directory, cannot be read,
holds a `SKILL.md` or a skill subdirectory it cannot read, a limit variable (`HELIX_SKILL_BUDGET_*_BYTES`) is not a plain integer, or its own counter failed its control needle. It used to print `0` and PASS for a
root with no skills directory, which looked the same as a project with a minimal core. Run `skill_activate.sh session-init`
in the project (or fix the permissions) and run the gate again. `scripts/gates/cm_skill_surface_budget.sh` reports SKIP (3)
for an absent directory unless `HELIX_SKILL_SURFACE_REQUIRED=1`.

### Can I raise the limits?

Yes — `HELIX_SKILL_BUDGET_NAME_BYTES` (default 4096) and `HELIX_SKILL_BUDGET_DESC_BYTES` (default
24576) are consumer data (§11.4.35). Raise them because your project genuinely needs a larger
surface, not to turn a red light green. The gate is the only thing watching a cost you pay every
turn.

## Modes and hosts

### `resolve_engine.sh` exits 3. What exactly does 3 mean?

"Engine absent" — deliberately distinct from `1` (operation failed). The resolution order is
`$HELIX_SKILL_ENGINE` → in-project `constitution/` → any ancestor's → `$HELIX_CONSTITUTION_DIR` →
`~/.claude-shared/constitution-path` → the documented host fallback → not found. Exit 3 means every
one of those missed. The caller must then degrade honestly: say what is unavailable, why, and where
it looked. It must never report the surface as managed, and must never be a silent no-op — a command
that silently does nothing is indistinguishable from one that ran and found nothing.

### Does this work on a project that does not vendor the constitution?

Yes — that is what `resolve_engine.sh` is for (operator mandate REQ-NOTE-0001). In mode B the engine
is found through `$HELIX_CONSTITUTION_DIR`, `~/.claude-shared/constitution-path` or the host
fallback. Only mode C (nothing resolves) is a hard stop, and it is loud.

### Why does `status` say "approx tokens" instead of a number?

Because there is no tokenizer on the measuring host, and the script divides bytes by 4. Byte counts
are exact; token counts are estimates and are labelled as such (§11.4.6). When a saving is reported,
report the bytes as fact and the tokens as an estimate.

## Governance

### Someone wants to "fix" pruning out because §11.4.122 forbids removing capabilities. Should they?

No — re-read before acting. §11.4.122 forbids removing an end-user **capability** without asking.
Pruning removes no capability: the skill stays listed (`skill-catalog` is always core), stays
activatable in the running session, and is never deleted (a link loses only its link; a directory is
moved). The argument is written into the source at the `prune` case body precisely so it is not
re-derived — or reversed — by accident.

### Is a pruned skill a "gap" I must report?

Not by itself; it is dormant by design. What *is* reportable: a skill that could not be pruned
safely (the `KEPT ACTIVE` refusals — those are real limits), a `list` that lost a name after
pruning, and a budget you raised without a reason.
