# Multitrack Ruler — Task Guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:56:49Z |
| Status | active |
**Status summary:** Task-oriented walkthroughs for `scripts/multitrack/`: add a track, diagnose an idle track, rebuild the agent-label types, handle a rate-limited alias, hand off a device, and install the cwd hook safely.
**Authority:** Constitution §11.4.167, §11.4.176, §11.4.177, §11.4.182, §11.4.187, §11.4.196, §11.4.290. The scripts govern where this guide and they disagree.
**Scope:** Universal (§11.4.17).

Related: [user manual](../manuals/multitrack_manual.md) · [FAQ](../faq/multitrack_faq.md)

## Table of contents

- [Conventions used here](#conventions-used-here)
- [Job 1 — Add a track](#job-1--add-a-track)
- [Job 2 — Why is my track idle](#job-2--why-is-my-track-idle)
- [Job 3 — An alias is rate-limited](#job-3--an-alias-is-rate-limited)
- [Job 4 — Hand off a device between tracks](#job-4--hand-off-a-device-between-tracks)
- [Job 5 — Rebuild the agent-label types](#job-5--rebuild-the-agent-label-types)
- [Job 6 — Move a track onto a different alias](#job-6--move-a-track-onto-a-different-alias)
- [Job 7 — Inspect without touching anything](#job-7--inspect-without-touching-anything)

## Conventions used here

```bash
MT=scripts/multitrack
export MT_REPO_ROOT="$PWD"          # REQUIRED when running out of the constitution submodule
```

`MT_REPO_ROOT` is not optional in practice: the scripts live at `constitution/scripts/multitrack/`, so their `../..` resolves to the **constitution**, not your project. Without the pin, config lookup, `.ws_state` and the runtime dirs all land in the wrong tree.

For practice, point the runtime at a scratch directory so you never disturb a live host:

```bash
export MT_ALIAS_DIR=/tmp/mt-practice/aliasorch
```

Nothing in this guide writes outside that scratch dir except Job 1 (your own config) and Job 5 (`--out-dir` of your choosing).

## Job 1 — Add a track

**Goal:** a second parallel work area with its own directory and its own branch pattern.

**Step 1 — check what mode the host is in.**

```bash
bash $MT/multitrack.sh status
```

If you see `NOTICE: multitrack is running in DEFAULT SINGLE-TRACK MODE`, there is no config yet. That is a working state, not a broken one.

**Step 2 — create the per-host config.** Path: `<project>/config/multitrack/$(hostname).yaml`.

```yaml
schema_version: 1
host: <your-hostname>
tracks:
  - id: track-1
    role: main
    mount: /mnt/track-1/my_project
  - id: track-2
    role: feature
    mount: /mnt/track-2/my_project
    branch_pattern: "feature/*"
aliases:
  - claude1:native
  - claude2:native
  - deepseek:provider
```

Rules that bite:

- Omitting `drive_serial` makes it a **directory** track: READY when the directory exists, never probed through mounts. That is usually what you want for a worktree on an already-mounted volume.
- Adding `drive_serial` makes it a **drive** track: READY only when that device is mounted, and a `blocked` report is expected until you mount it.
- A malformed config (unparsable, or zero tracks) is **fatal**. The engine will not silently fall back to single-track once a config exists — that distinction is deliberate.

**Step 3 — verify the loader sees exactly what you intended.**

```bash
bash $MT/multitrack_alias_orchestrator.sh tracks
bash $MT/multitrack.sh status
```

Expect one row per track, with `ROLE`, `BRANCH`, `MOUNTED`, and an `OVERALL` of `ACTIVE` (or `BLOCKED` / not-mounted, with a reason). If `tracks` prints only `track-1`, the file was not found: check `MT_HOST`, `MT_CONFIG_DIR`, and that the filename matches the hostname exactly.

**Step 4 — confirm the notice is gone.** A provisioned host must not print the default-mode notice. If it still does, you are loading a different file than you wrote — `multitrack.sh status` prints `config=` in its header line, which names the file it actually used.

## Job 2 — Why is my track idle

An idle track is almost always one of five causes. Diagnose in this order.

**1. Everyone is cooled → the engine parks by design.**

```bash
bash $MT/multitrack_alias_orchestrator.sh status
```

If the cooldown block lists every alias, a `fallback` returns:

```text
ENOFREE: no available alias to fall back TO for track 'track-1' (all bound/cooldown) — parked (§11.4.101 bounded block)
```

with exit `5`. That is a bounded block, not a crash. Either wait the class window out, or if the limit is genuinely gone (`mark-operational`, or a real renewal), clear it:

```bash
bash $MT/multitrack_alias_orchestrator.sh mark-operational --alias claude2
```

**2. The track is already bound to a dead alias.** `heartbeat` stops when the alias process dies; the binding expires after `MT_ALIAS_TTL` (900 s default) and `reap` clears it. If you do not want to wait:

```bash
bash $MT/multitrack_alias_orchestrator.sh reap
bash $MT/multitrack_alias_orchestrator.sh status
```

**3. No candidate group, not no alias.** Work assignment is the tracker's job, not the ruler's. `workable-items assign next-group` exits `3` when there is nothing actionable — that is the tracker telling you the queue is empty, and the ruler correctly has nothing to drive. Do not read that as a ruler fault.

**4. The track has no worktree to work in.** `tracks` shows `(unbound)` and a worktree path. If the path does not exist, the track is not usable regardless of aliases. Directory tracks need the directory; drive tracks need the mount.

**5. The consumer root resolved somewhere else.** If the cwd hook is involved, ask it directly:

```bash
bash $MT/multitrack_cwd_hook.sh --consumer-root claude2
```

It prints the resolved root and the rule that resolved it (`MT_REPO_ROOT env pin`, an ancestor with `config/multitrack/`, the operator binding file, or self-location). A hook resolving a sibling project explains an alias that "works but in the wrong repo" — the worst-feeling of the five, and the cheapest to confirm.

## Job 3 — An alias is rate-limited

**Step 1 — record the limit with the right class.** The class decides how long the alias is parked; picking `session` for a weekly limit means it comes back in 5 minutes and fails again.

```bash
# a 429 that self-heals at the next session reset
bash $MT/multitrack_alias_orchestrator.sh mark-limited \
  --alias claude2 --class session --reason "429 session rate limit"

# the weekly limit is reached
bash $MT/multitrack_alias_orchestrator.sh mark-limited \
  --alias claude2 --class weekly --reason "weekly limit reached"

# the subscription itself needs renewal — operational-again is UNKNOWN
bash $MT/multitrack_alias_orchestrator.sh mark-limited \
  --alias claude2 --class subscription --reason "subscription expired"

# an exact reset epoch you parsed from the transcript wins over the class default
bash $MT/multitrack_alias_orchestrator.sh mark-limited \
  --alias claude3 --class session --until 1796407244 --reason "reset marker parsed"
```

**Step 2 — move the affected tracks off it.**

```bash
bash $MT/multitrack_alias_orchestrator.sh fallback --track track-2 --reason "claude2 weekly limit"
```

Device leases are untouched: they are keyed by track id, so the alias change does not release or re-acquire anything.

**Step 3 — verify the cooldown state and the new binding.**

```bash
bash $MT/multitrack_alias_orchestrator.sh status
```

Expect the cooled alias in the cooldown block with `class=`, `remaining=` and `operational-again-epoch=`; and the track bound to a different alias.

**Step 4 — come back automatically, not manually.** `promote` (run on your cadence, or by whatever drives it) rebinds tracks upward once a higher-priority alias recovers:

```bash
bash $MT/multitrack_alias_orchestrator.sh promote
bash $MT/multitrack_alias_orchestrator.sh status
```

Measured output: `PROMOTE: track=track-1 deepseek->claude1 (higher-priority alias recovered; leases untouched)`. A provider alias is a fallback, never a resting place while a native is healthy.

## Job 4 — Hand off a device between tracks

The device pool is scarce; two tracks must never hold one device.

```bash
# what is held, and by whom
bash $MT/multitrack_alias_orchestrator.sh status

# direct hand-off: the target acquires before the source releases, with a
# release-then-retry fallback, and an explicit failure if neither works
bash $MT/multitrack_alias_orchestrator.sh handoff \
  --from-track track-1 --to-track track-2 --devices D1

# or hand off by capability rather than by id
bash $MT/multitrack_alias_orchestrator.sh handoff \
  --from-track track-1 --to-track track-2 --caps hdmi --count 1
```

Exit `3` with `EHANDOFF` means the target could not acquire even after the source released. At that point the device is free but unassigned — read `status`, then acquire directly:

```bash
bash $MT/multitrack_alias_orchestrator.sh acquire-devices --track track-2 --caps hdmi
```

`acquire-devices --track T` refuses (`ENOBIND`, exit 4) when the track has no bound alias: leasing a device to a track nobody drives is the state the arbiter exists to prevent.

## Job 5 — Rebuild the agent-label types

**Goal:** regenerate the `T<N>-<branch>-<model>-<effort>` agent definitions after a branch rename, a track change, or a model/effort policy change.

**Step 1 — see the plan without writing.**

```bash
bash $MT/gen_agent_label_defs.sh \
  --track 1 --branch main --out-dir .claude/agents \
  --models sonnet,opus --efforts high --dry-run
```

Measured:

```text
PLAN     T1-main-sonnet-high.md (absent)
PLAN     T1-main-opus-high.md (absent)
gen_agent_label_defs: T1/main: 2 definitions, written=2 unchanged=0 (dry-run)
```

**Step 2 — write, then verify with `--check`.**

```bash
bash $MT/gen_agent_label_defs.sh --track 1 --branch main --out-dir .claude/agents \
  --models sonnet,opus --efforts high
bash $MT/gen_agent_label_defs.sh --track 1 --branch main --out-dir .claude/agents \
  --models sonnet,opus --efforts high --check    # exit 0 = clean, 1 = drift
```

**Step 3 — or let the installer do every declared track at once.**

```bash
bash $MT/install_agent_label_defs.sh --project-root "$PWD" --dry-run
bash $MT/install_agent_label_defs.sh --project-root "$PWD"
```

Read its exit codes before scripting it: `3` means a target is hand-made (left untouched), `4` means a hand-edited generated file (left untouched), `6` means it refused because the project root or out-dir is a home directory, an ancestor of one, or a user-level agent config directory. `3` and `4` are per-track and never stop the other tracks; `6` writes nothing at all.

**Step 4 — confirm the definitions are honest about their limits.** A definition sets `model:` and `effort:` in frontmatter, but an Agent call's own `model` / `effort` parameters override them. The guard warns, and blocks under `AGENT_TYPE_LABEL_ENFORCE=1`. Do not treat the type name as enforcement.

## Job 6 — Move a track onto a different alias

```bash
# release the current binding first — bind is one-track-one-alias
bash $MT/multitrack_alias_orchestrator.sh unbind --track track-1
bash $MT/multitrack_alias_orchestrator.sh bind --alias claude3 --track track-1 --ttl 900
bash $MT/multitrack_alias_orchestrator.sh heartbeat --alias claude3 --ttl 900   # keep it alive
```

If you skip the `unbind`, `bind` refuses immediately:

```text
EBUSY: track 'track-1' already driven by alias 'claude1' (one track = one alias)
```

exit `3`. Binding is non-blocking by design: it wins or returns `EBUSY`, so no wait-for cycle can form and a caller can retry at a level where it holds nothing.

## Job 7 — Inspect without touching anything

All read-only:

```bash
bash $MT/multitrack.sh status
bash $MT/multitrack_alias_orchestrator.sh aliases
bash $MT/multitrack_alias_orchestrator.sh tracks
bash $MT/multitrack_alias_orchestrator.sh status
bash $MT/multitrack_alias_orchestrator.sh --help
bash $MT/multitrack_cwd_hook.sh --status
bash $MT/multitrack_cwd_hook.sh --consumer-root <alias>
bash $MT/gen_agent_label_defs.sh --track 1 --branch main --out-dir /tmp/x --dry-run
bash $MT/install_agent_label_defs.sh --project-root "$PWD" --dry-run
bash $MT/multitrack_bootstrap.sh --check      # alias --dry-run
```

`multitrack_bootstrap.sh --check` installs no symlink, starts no daemon and reconciles nothing; two consecutive `--check` runs are byte-identical.

**One caution about `--status`.** Orchestrator commands create their runtime directory on first use (`MT_ALIAS_DIR`), because an empty registry is a legitimate state to report. Point `MT_ALIAS_DIR` at a scratch path if you want a strictly zero-side-effect inspection, and never run destructive-looking verbs against a live host's registry while tracks are running.
