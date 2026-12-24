# Skill Activation Manual — `scripts/skill_activation/` (commands, manifest, claims, budget gate, exit codes)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-24T21:29:34Z |
| Status | active. Reference manual for the dynamic skill-activation engine (§11.4.272). |

## Table of contents

- [1. Purpose, in one paragraph](#1-purpose-in-one-paragraph)
- [2. Pieces](#2-pieces)
- [3. Where state lives](#3-where-state-lives)
- [4. Commands](#4-commands)
  - [4.1 `list`](#41-list)
  - [4.2 `status`](#42-status)
  - [4.3 `activate NAME`](#43-activate-name)
  - [4.4 `deactivate NAME`](#44-deactivate-name)
  - [4.5 `prune`](#45-prune)
  - [4.6 `session-init`](#46-session-init)
  - [4.7 `gc`](#47-gc)
- [5. The manifest (consumer DATA)](#5-the-manifest-consumer-data)
- [6. Prune is the default, and it is not a §11.4.122 removal](#6-prune-is-the-default-and-it-is-not-a-114122-removal)
- [7. Session identity and claims](#7-session-identity-and-claims)
- [8. `resolve_engine.sh` — both modes](#8-resolve_enginesh-both-modes)
- [9. The budget gate](#9-the-budget-gate)
- [10. Exit codes (all pieces)](#10-exit-codes-all-pieces)
- [11. Known limitations (§11.4.6)](#11-known-limitations-1146)
- [12. Related documents](#12-related-documents)

Task-shaped instructions: [the skill activation guide](../guides/skill_activation_guide.md).
Recurring confusion: [the skill activation FAQ](../faq/skill_activation_faq.md).

Authority: §11.4.272 (on-demand activation), §11.4.141 (token discipline), §11.4.119 / §11.4.176
(single-owner refcounting), §11.4.201 (fail safe, never silent), §11.4.35 (consumer data).

---

## 1. Purpose, in one paragraph

The platform renders your **available-skill list** on every turn. That list costs tokens whether or
not you use a skill. This engine keeps the **active** surface at the declared minimum (`core`) and
leaves everything else **discoverable and one command away**. It never deletes anything: a demoted
skill is unlinked (if it is a symlink) or **moved** to a host-local attic that is itself a skill
source, so it stays listed and re-activatable.

## 2. Pieces

| Path | Role |
| --- | --- |
| `skill_activate.sh` | The CLI. Seven commands: `list`, `status`, `activate`, `deactivate`, `prune`, `session-init`, `gc`. |
| `skill_activation_lib.sh` | The library every other piece sources: paths, session identity, manifest parsing, claims, pool discovery, prune policy. |
| `resolve_engine.sh` | Locates the engine on hosts **with** or **without** the constitution submodule; exits 3 when it cannot. |
| `skill-activate-wrapper.sh` | Thin wrapper that resolves the engine first and then execs the CLI. |
| `skill_budget_gate.sh` | The `CM-SKILL-SURFACE-BUDGET` gate: budgets both render modes. Exit 0 PASS, 1 FAIL, 2 BLIND (cannot see `.claude/skills` or a skill in it, a limit is not an integer, or its counter failed its control needle). |
| `skill-manifest.default.yaml` | Shipped default manifest (consumer overrides it). |
| `test_skill_activation.sh` | The engine's own integration suite, including paired §1.1 mutations. |
| `README.md` | The subsystem's summary sheet, with the measurements behind the design. |

## 3. Where state lives

All of it is host-local and gitignored, because it describes *this* checkout on *this* host:

| Path (relative to the project root) | Content |
| --- | --- |
| `.claude/skills/` | **The active set.** Membership of this directory *is* the live surface. |
| `.claude/.skill-activation/claims/<skill>/<session-id>` | One claim file per (skill, session). Line 1 is the session's config dir (the liveness key), line 2 the UTC claim time. |
| `.claude/.skill-activation/pool/` | The **attic**: demoted real directories, plus symlinks planted for demoted links whose name resolves in no other source. Also a pool source (lowest precedence). |

A skill counts as active when `<active-dir>/<name>/SKILL.md` is readable. `SKILL.md` must be
exact-case uppercase.

## 4. Commands

```
skill_activate.sh list            [PROJECT_ROOT]
skill_activate.sh status          [PROJECT_ROOT]
skill_activate.sh activate  NAME  [PROJECT_ROOT]
skill_activate.sh deactivate NAME [PROJECT_ROOT]
skill_activate.sh prune           [PROJECT_ROOT]
skill_activate.sh session-init    [PROJECT_ROOT]
skill_activate.sh gc              [PROJECT_ROOT]
```

With no argument at all the command defaults to `list`. `PROJECT_ROOT` defaults to `$PWD`.

### 4.1 `list`

Prints the whole catalogue in two sections: `## core (always active)` (from the manifest) and
`## on-demand` (every `<name>/SKILL.md` found in the pool sources that is not already listed).
Legend: `[*]` active now, `[ ]` available, `[!]` declared core but **not** active (run
`session-init`). `list` exits 0 and never depends on what is active — that is the discoverability
guarantee.

### 4.2 `status`

Prints the manifest path, the active directory, the session id, the pool skill count, the number of
active skills, and both render-mode byte budgets (`name-only=<n>  name+description=<n>`) with their
`bytes/4` token estimates. The byte figures are exact; the token figures are estimates (there is no
tokenizer in the loop) and are labelled as such.

### 4.3 `activate NAME`

1. Resolves `NAME` through the pool sources; unknown name ⇒ stderr
   `SKILL-ACTIVATION-FAILED: '<name>' is not in any configured skill source. Run 'skill_activate.sh list' to see the catalogue.` and exit 1.
2. Creates `.claude/skills/NAME` as a symlink to the resolved directory (relative where
   `hc_ln_relative` is available, absolute otherwise).
3. **Proves readability**: if `NAME/SKILL.md` is not readable at the link, it removes the link and
   exits 1 with `... could not be activated (link created but SKILL.md unreadable at <path>). The
   skill is NOT available — do not assume it is loaded.` A half-created link is never left behind.
4. Records the claim and prints `ACTIVATED: NAME -> <source>` plus a note that it is live **now**.

Activation hot-loads into the running session (measured, §11.4.272). Re-activating an already-active
skill is not an error: it records a fresh claim for this session and exits 0.

### 4.4 `deactivate NAME`

Refuses if `NAME` is declared `core` in the manifest (`... is declared CORE in <manifest> —
refusing to deactivate. Edit the manifest if this is intended.`, exit 1). Otherwise it releases this
session's claim and then asks whether **another live session** still holds one:

- still claimed elsewhere ⇒ `KEPT ACTIVE: NAME — still claimed by another live session: <ids>` and
  exit 0, leaving the skill active;
- otherwise it unlinks and prints `DEACTIVATED: NAME (unlinked)`, or `not active: NAME (nothing to
  unlink)` if there was no link.

Either way it prints the honest note: **the current session keeps its cached copy; the change takes
effect at the next session start.** Deactivation does not hot-unload.

### 4.5 `prune`

The default policy (see §6). Every non-core entry in the active directory is considered:

| Situation | Action | Message |
| --- | --- | --- |
| declared core | skipped silently (stays active) | — |
| another live session holds a claim | claim restored, **kept active** | `KEPT: NAME — claimed by another live session: …` |
| symlink, name resolvable in a pool source | link removed | `PRUNED: NAME (link removed; target untouched, still activatable)` |
| symlink, name resolvable nowhere, target readable | attic symlink planted first, then link removed | `PRUNED: …` |
| symlink, name unresolvable and not made re-activatable | **kept active** | `KEPT ACTIVE: NAME — not resolvable in any pool source and could not be made re-activatable; refusing to prune (it would become unfindable).` |
| real directory | **moved** to the attic (relative symlinks inside it re-pointed at their current absolute target first) | `PRUNED: NAME (moved to attic; content preserved, still listed + activatable)` |
| real directory, attic already holds that name | **kept active** (never clobbers preserved content) | `KEPT ACTIVE: … attic already holds an entry of that name` |
| move failed or landed unreadable | move reverted, **kept active** | `KEPT ACTIVE: … demotion to attic failed; the skill is UNCHANGED and still active.` |
| neither link nor directory | left alone | `KEPT ACTIVE: … not a skill directory or symlink` |

It ends with `prune complete: pruned=<n> kept-for-other-session=<n> refused=<n>` and the reminder
that nothing was deleted. Exit 0 in every case — a refusal is reported as a WARN plus a count, not
as a non-zero status. Read the counts, not the exit code.

Prune is disabled when `HELIX_SKILL_PRUNE` is `0|false|no|off`, or when the manifest says
`prune: false`; the env wins over the manifest. Disabled prune prints
`prune DISABLED (HELIX_SKILL_PRUNE / manifest 'prune: false') — active set left untouched.` and exits 0.

### 4.6 `session-init`

The one command to run at session start: `prune` → activate **every** `core` entry → `gc` → `status`.
Order matters: prune only demotes non-core skills, so raising `core` afterwards guarantees the
session ends with exactly the declared core set active even if a core skill had been inactive.

A core skill that fails to activate prints `core skill 'X' FAILED to activate — it is NOT available`
and makes the command exit 1; `status` still runs and prints, so you can see the state that resulted.

### 4.7 `gc`

Removes **empty** claim directories (every claim file in them belongs to a dead session). Prints
`gc complete (empty claim dirs removed: <n>)`, or `no claims` when there is no claims directory.
Exit 0.

## 5. The manifest (consumer DATA)

Resolution order, first readable wins:

1. `$HELIX_SKILL_MANIFEST` (when set **and** readable);
2. `<project>/.helix/skill-manifest.yaml`;
3. the shipped `scripts/skill_activation/skill-manifest.default.yaml`.

Schema — a flat YAML subset, parsed by a dependency-free awk reader, so keep it simple:

```yaml
schema_version: 1
prune: true                # optional scalar; default true
core:                      # list; every entry is paid for on EVERY turn
  - skill-catalog
  - action-prefix-system
sources:                   # list of directories searched for <name>/SKILL.md
  - constitution/skills    # relative paths resolve against the project root
  - .helix/skills
  - ~/.agents/skills       # ~ and $VARS are expanded
```

Parser facts worth knowing: comments (`#`) are skipped; a line `key:` with **no** value starts a
list section; any other `key: value` line ends the current section (so a scalar never leaks into a
list); items are `- value` lines with trailing comments stripped. A source directory that does not
exist produces a `source not found, skipped: <dir>` WARN — never a silent drop. The attic is appended
as the **last** (lowest-precedence) source whenever it exists.

## 6. Prune is the default, and it is not a §11.4.122 removal

Operator decision 2026-09-07 made prune-on-`session-init` the default. It does not remove a
capability, because all three properties hold **by construction**:

1. **Listed** — `skill-catalog` is always core, so a pruned skill still appears in `list`.
2. **Activatable** — `activate NAME` brings it back into the running session.
3. **Not deleted** — a symlink loses only the link (its target is untouched); a real directory is
   **moved** into the attic. Zero bytes are destroyed.

The opt-outs exist so the engine stays in play: `HELIX_SKILL_PRUNE=0` for one session, `prune: false`
for one project. A mechanism with no way out gets worked around destructively — that is the
reasoning, and it is recorded in the source, not invented here.

## 7. Session identity and claims

`sa_session_id` is, in order: `$HELIX_SKILL_SESSION` if set; else the basename of
`$CLAUDE_CONFIG_DIR`; else `default`. It is then **dot-stripped** and `/`→`_` normalised.

Why dot-stripping is load-bearing: config-dir basenames start with a dot (`.claude-claude5`), and a
claim written under that name was invisible to the `for f in "$dir"/*` reader — claims were written
and never read, reference counting silently never blocked anything while reporting itself
concurrency-safe. That is exactly the §11.4.201 false-null this engine exists to avoid.

Liveness is **proven**, not assumed: a session is alive when some process's `/proc/<pid>/environ`
contains `CLAUDE_CONFIG_DIR=<that value>` (read with `grep -qzxF`, never through a pipe — a pipe
plus `pipefail` turned 134 of 200 live probes into "dead" on a 14 KB environment, measured
2026-11-06). Where `/proc` is absent the answer is "cannot determine" and the caller falls back to
TTL, reported as such. An unreadable `environ` (another user, hardened proc) is **not** evidence of
death.

## 8. `resolve_engine.sh` — both modes

Resolution order, first hit wins:

1. `$HELIX_SKILL_ENGINE`
2. `<cwd>/constitution/scripts/skill_activation`
3. any ancestor of `<cwd>` with that path
4. `$HELIX_CONSTITUTION_DIR/scripts/skill_activation`
5. `~/.claude-shared/constitution-path` (a file holding one path)
6. the documented host fallback `~/Projects/helix_code/constitution/scripts/skill_activation`
7. not found ⇒ **exit 3**

Exit **3** is reserved for "engine absent" and is deliberately distinct from `1` = operation
failed. A caller in mode C must degrade honestly: name what is unavailable, why, and where it
looked. A silent no-op is forbidden, because a command that silently does nothing is
indistinguishable from one that ran and found nothing.

## 9. The budget gate

```
bash scripts/skill_activation/skill_budget_gate.sh [PROJECT_ROOT]
```

Budgets **both** render modes, so an upstream switch to description-eager rendering fails loudly
instead of costing ~14× silently. Limits are consumer DATA:

| Variable | Default |
| --- | --- |
| `HELIX_SKILL_BUDGET_NAME_BYTES` | `4096` |
| `HELIX_SKILL_BUDGET_DESC_BYTES` | `24576` |

It prints `CM-SKILL-SURFACE-BUDGET`, the active count, both byte figures with their `bytes/4`
estimates and limits, the longest description and its owner, then `PASS` or a `FAIL:` line naming
which mode blew the budget and what to do about it. It also prints the root it used, the entries found, the
entries that are not active, and a `NOT COUNTED` line: plugin, user-scope and built-in skills are not counted.
A missing, unreadable or non-directory `.claude/skills` is BLIND (exit 2), never `0` and PASS. The wrapper
`scripts/gates/cm_skill_surface_budget.sh` maps an absent directory to SKIP (3). To start each session with only the
declared core active, merge `scripts/skill_activation/settings.session-init.fragment.json` (matcher `startup`, so resume, clear and compact do not re-run it and prune skills activated since) into the project's own
`.claude/settings.json` (never the user-scope file). Byte accounting per skill is
`len(name)+3` for name-only and `len(name)+len(description)+5` for name+description. Exit 0 PASS,
1 FAIL, 2 BLIND.

## 10. Exit codes (all pieces)

| Piece | 0 | 1 | 3 |
| --- | --- | --- | --- |
| `skill_activate.sh` | success (including "nothing to do" and every prune outcome) | failure with an explicit reason on stderr | — |
| `skill_budget_gate.sh` | PASS | budget exceeded | — (exit 2 = BLIND) |
| `resolve_engine.sh` | engine directory printed on stdout | — | engine absent |

Every diagnostic is prefixed: `SKILL-ACTIVATION-FAILED: ` for failures, `skill-activation: WARN: `
for refusals that keep the previous state, `skill-activation: ` for informational lines.

## 11. Known limitations (§11.4.6)

- Two sessions sharing **one** config dir share one claim identity and are counted as one claimant.
  Separate them with `HELIX_SKILL_SESSION`.
- Liveness needs `/proc`. On macOS it is reported as *cannot determine*, never guessed.
- Deactivation and pruning do not hot-unload: for entries the platform has cached, the saving lands
  at the next session start. Any claim that deactivation frees tokens in the live session would be a
  bluff.
- Demotion repairs **relative symlinks** inside a moved directory by re-pointing them at their
  current absolute target. A relative path baked into a file's own text is not repaired; the
  post-move readability check refuses and reverts instead of leaving a broken skill behind.

## 12. Related documents

| Document | Why |
| --- | --- |
| [Skill Activation Guide](../guides/skill_activation_guide.md) | shrink a session's surface, and prove it |
| [Skill Activation FAQ](../faq/skill_activation_faq.md) | refused deactivate, kept-active prune, mode C, why `list` is not empty |
| `scripts/skill_activation/README.md` | the measured byte/token figures behind the design |
| `Constitution.md` §11.4.272 | the mandate |
