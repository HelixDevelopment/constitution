# Skill Activation Guide — shrink a session's skill surface, and prove it shrank

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:06Z |
| Status | active. Task-shaped. Reference detail is in |

## Table of contents

- [Before you start](#before-you-start)
- [Task 1 — declare your project's core set](#task-1-declare-your-projects-core-set)
- [Task 2 — activate one skill on demand](#task-2-activate-one-skill-on-demand)
- [Task 3 — shrink the surface to core (the main event)](#task-3-shrink-the-surface-to-core-the-main-event)
- [Task 4 — measure what you actually saved](#task-4-measure-what-you-actually-saved)
- [Task 5 — bring a skill back](#task-5-bring-a-skill-back)
- [Task 6 — opt out of pruning for a session or a project](#task-6-opt-out-of-pruning-for-a-session-or-a-project)
- [Task 7 — run the engine on a host without the constitution submodule](#task-7-run-the-engine-on-a-host-without-the-constitution-submodule)
- [What "done" looks like](#what-done-looks-like)

[the manual](../manuals/skill_activation_manual.md); "why did it refuse me" is in
[the FAQ](../faq/skill_activation_faq.md).

Written for someone who has never run this engine. Each task ends with a verification step, because
a token saving you cannot measure is a claim, not a result.

---

## Before you start

You need to know two numbers: how many skills are active now, and how many bytes the platform
renders for them.

```bash
bash scripts/skill_activation/skill_activate.sh status
```

Expected shape (values differ per project):

```
manifest        : <project>/.helix/skill-manifest.yaml
active dir      : <project>/.claude/skills
session id      : claude3
pool skills     : 41
ACTIVE skills   : 19
render bytes    : name-only=422  name+description=3622
approx tokens   : name-only=105  name+description=905
```

If `manifest` points at `scripts/skill_activation/skill-manifest.default.yaml`, you have not created
a project manifest yet — that is fine for a first run, but the `core` set will be the shipped
default rather than your project's.

## Task 1 — declare your project's core set

`core` is what you pay for on **every turn of every session**. Keep it to the few skills every
session genuinely needs.

```bash
mkdir -p .helix
cat > .helix/skill-manifest.yaml <<'YAML'
schema_version: 1
prune: true

core:
  - skill-catalog
  - action-prefix-system

sources:
  - constitution/skills
  - .helix/skills
  - ~/.agents/skills
YAML

bash scripts/skill_activation/skill_activate.sh status | head -3
```

**How to verify:** the first line of `status` now names `.helix/skill-manifest.yaml`. Then check
that every name in `core` actually resolves — a typo produces a skill that is declared core and can
never be activated:

```bash
bash scripts/skill_activation/skill_activate.sh list | sed -n '/## core/,/^$/p'
```

A line marked `[!]` is declared core but not active; a name that appears nowhere at all is a typo in
your manifest.

## Task 2 — activate one skill on demand

```bash
bash scripts/skill_activation/skill_activate.sh activate my-special-skill
```

Success prints two lines and exits 0:

```
skill-activation: ACTIVATED: my-special-skill -> /path/to/skills/my-special-skill
skill-activation: It is live in the running session now (activation hot-loads).
```

**How to verify it worked** — three checks, cheapest first:

```bash
# 1. the link resolves and the skill definition is readable through it
readlink -f .claude/skills/my-special-skill && test -r .claude/skills/my-special-skill/SKILL.md

# 2. list marks it active
bash scripts/skill_activation/skill_activate.sh list | grep my-special-skill    # expect [*]
```

3. use the skill in this same session. Activation hot-loads (measured), so no restart is needed.

If `activate` exits 1 with `could not be activated (... SKILL.md unreadable ...)`, the script has
already removed the link it created — the skill is genuinely unavailable, and you must not assume it
is loaded.

## Task 3 — shrink the surface to core (the main event)

```bash
bash scripts/skill_activation/skill_activate.sh session-init
```

That runs `prune` → activate every `core` entry → `gc` → `status`. Expect a large block of
`PRUNED:` lines, then a summary:

```
skill-activation: prune complete: pruned=14 kept-for-other-session=0 refused=0
skill-activation: Every pruned skill is still listed by 'skill_activate.sh list' and returns with 'activate <name>'. Nothing was deleted.
```

**How to verify it worked, without trusting the message:**

```bash
# active count dropped to the size of your core set
bash scripts/skill_activation/skill_activate.sh status | grep -E 'ACTIVE skills|render bytes'

# nothing was destroyed: the attic holds the demoted directories
ls .claude/.skill-activation/pool/ | head

# everything is still discoverable
bash scripts/skill_activation/skill_activate.sh list | wc -l
```

The `list` line count must **not** have dropped — pruning removes activity, not discoverability. If
`list` shrank too, stop: something was resolved away rather than demoted, which is the one thing
prune is required never to do.

Then check the budget gate:

```bash
bash scripts/skill_activation/skill_budget_gate.sh
```

Exit 0 and a `PASS` line mean both render modes are inside their limits.

## Task 4 — measure what you actually saved

`status` gives you before/after in the same units, so the saving is arithmetic, not a feeling:

```bash
bash scripts/skill_activation/skill_activate.sh status | grep 'render bytes'
```

Byte figures are exact. The `approx tokens` line divides by 4 — it is an **estimate**, and there is
no tokenizer in the loop. Quote the bytes when you report a saving; quote the tokens as an estimate
and say so.

**Important honesty note.** For skills the platform has already cached, the saving lands at the
**next session start**, not in this one. Activation hot-loads; deactivation does not hot-unload. If
you report "we freed N tokens in this session", that is wrong — you freed them for the next one.

## Task 5 — bring a skill back

```bash
bash scripts/skill_activation/skill_activate.sh activate my-special-skill
```

Same command as Task 2 — that is the point of the attic design. A skill pruned from a real directory
is read back from `.claude/.skill-activation/pool/<name>` (the attic is appended as the last pool
source), and a pruned symlink resolves in its original source.

**How to verify:** `list` shows `[*]` for it again, and `status` shows the active count up by one.

## Task 6 — opt out of pruning for a session or a project

```bash
# one session only
HELIX_SKILL_PRUNE=0 bash scripts/skill_activation/skill_activate.sh session-init

# one project, persistently
#   edit .helix/skill-manifest.yaml and set:  prune: false
```

**How to verify:** `session-init` prints `prune DISABLED (HELIX_SKILL_PRUNE / manifest 'prune: false')
— active set left untouched.` and the active count does not fall.

Use the opt-out rather than deleting the engine or skipping `session-init`: with no escape hatch the
surface silently grows back with nothing watching it.

## Task 7 — run the engine on a host without the constitution submodule

```bash
bash scripts/skill_activation/resolve_engine.sh; echo "rc=$?"
```

It prints the engine directory and exits 0, or exits **3** when it cannot resolve one. In that case
the wrapper degrades honestly — it names what is unavailable, why, and where it looked, and leaves
the existing static skill set untouched — and you must not report the surface as "managed". Fix the
resolution instead: set `HELIX_SKILL_ENGINE` (explicit override, always wins) or `HELIX_CONSTITUTION_DIR`.

## What "done" looks like

| Question | Evidence you can point at |
| --- | --- |
| Is the surface minimal? | `status` active count equals the manifest's `core` length |
| Did pruning destroy anything? | `list` line count unchanged; attic holds the demoted entries |
| Is the budget respected in both render modes? | `skill_budget_gate.sh` exit 0 |
| Is a demoted skill still reachable? | `activate NAME` then `list` shows `[*]` |
| Is the claim bookkeeping clean? | `session-init` prints `pruned=<n> … refused=<n>` with `refused` explained in its own WARN lines |

Anything less is a claim about tokens, which is exactly what §11.4.141 forbids: a saving measured
without a captured number.
