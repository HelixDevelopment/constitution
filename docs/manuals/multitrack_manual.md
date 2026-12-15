# Multitrack Ruler — User Manual

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-04 |
| Last modified | 2026-12-08T06:03:08Z |
| Status | active |
**Status summary:** Reference manual for `scripts/multitrack/`: the alias→track→worktree→device mental model, the per-host config schema, the native-alias-first priority rule with per-class cooldowns, the registry files, and the exit codes.
**Authority:** Constitution §11.4.167, §11.4.176, §11.4.177, §11.4.181, §11.4.182, §11.4.187, §11.4.192, §11.4.196, §11.4.198, §11.4.290. The scripts govern where this manual and they disagree.
**Scope:** Universal (§11.4.17). The engine carries no project literal; every host value comes from the consumer's `config/multitrack/<host>.yaml`.

Related: [task guide](../guides/multitrack_guide.md) · [FAQ](../faq/multitrack_faq.md) · `scripts/multitrack/README.md` (engine design notes)

## Table of contents

- [1. The mental model](#1-the-mental-model)
- [2. Hosts: provisioned versus default single-track](#2-hosts-provisioned-versus-default-single-track)
- [3. The per-host config schema](#3-the-per-host-config-schema)
- [4. The `MT_*` environment contract](#4-the-mt_-environment-contract)
- [5. Alias priority, cooldowns and recovery](#5-alias-priority-cooldowns-and-recovery)
- [6. Registry files](#6-registry-files)
- [7. Entry points and their flags](#7-entry-points-and-their-flags)
- [8. Exit codes](#8-exit-codes)
- [9. Agent-label types](#9-agent-label-types)
- [10. Worked read-only observations](#10-worked-read-only-observations)
- [11. What this engine does not do](#11-what-this-engine-does-not-do)

## 1. The mental model

Four nouns, one owner each:

| Noun | What it is | Owned by |
| --- | --- | --- | --- |
| **track** | A unit of parallel work with its own directory (its own checkout or worktree). `track-1` is conventionally the `main`-role track. | the consumer's per-host config |
| **alias** | One running agent account: a native `claudeN` alias, or a provider alias (`deepseek`, `xiaomi`, `opencode`, `kimi-for-coding`, …). Identified by **name only** — never a key. | the alias roster (config `aliases:` block, `MT_ALIAS_ROSTER`, or the built-in default) |
| **worktree** | The directory an alias is told to work in. What the toolkit's `cma_run` asks for on every session start. | the resolver (`multitrack_resolve_worktree.sh`) |
| **device** | A scarce test device from `device_pool`, leased to exactly one track at a time. | the arbiter (`multitrack_device_lock.sh`) |

Three invariants hold at all times:

1. **One track has exactly one alias.** Two aliases driving one track is the failure mode this layer exists to prevent (`EBUSY`).
2. **One alias may hold many tracks.** When unbound aliases are scarce, a healthy alias legitimately backs more than one track — the operator mandate behind the fallback design.
3. **Device leases are keyed by the stable track id, not by the alias.** A fallback changes the alias, not the track, so a hand-off never loses a lease.

Ephemeral state lives on tmpfs. A binding has no meaning across a reboot or after every alias process exits, and the design says so rather than pretending to persist.

## 2. Hosts: provisioned versus default single-track

Since §11.4.187 the engine works on **every** host. Three situations are kept strictly apart:

| Situation | Behaviour |
| --- | --- | --- |
| A host config exists | Loaded exactly as before. No behaviour change. |
| A host config exists but is malformed (unparsable, or zero tracks) | **Fatal, exit 1.** That is ambiguity and is never defaulted past. |
| No host config at all | **Default single-track mode**: one track, `track-1` = the invocation project root, no worktrees, no drives, plus a loud multi-line notice on stderr. |

Overrides:

| Variable | Effect |
| --- | --- | --- |
| `MT_REQUIRE_HOST_CONFIG=1` | Restore strict mode: a missing host config is fatal. |
| `MT_REPO_ROOT=/path` | Pin the project root instead of deriving it. |
| `MT_CONFIG=/path/to.yaml` | Use an explicit config file, bypassing the hostname-keyed lookup. |
| `MT_CONFIG_DIR=/dir` | Change the directory searched for `<host>.yaml`. |
| `MT_HOST=<name>` | Override the host key. |

Measured on this host (2026-12-04): no `config/multitrack/anton.yaml` exists, so every command below ran in default single-track mode and said so.

To silence the notice once you have chosen default mode deliberately, provide a config; there is no flag that suppresses the notice, which is intentional — a defaulted setup must never be mistaken for a provisioned one.

## 3. The per-host config schema

One file per host, conventionally `<project>/config/multitrack/<hostname>.yaml`. `schema_version: 1`.

| Top-level key | Shape | Read by |
| --- | --- | --- | --- |
| `host` | scalar | host identity check |
| `protected_drives` | list of identifiers | protect-guard |
| `tracks` | list of track blocks | `mt_load_config` |
| `device_pool` | list of device blocks | `mt_load_pool` |
| `lease_policy` | mapping | `mt_load_pool` (exported as `MT_LEASE_<key>`) |
| `aliases` | roster block | alias resolution |
| `excluded_aliases` | list, one alias per line | `excluded_aliases` accessor |
| `conductor` | scalar alias name, `""` default | `mt_config_conductor` → the resolver |
| `fallback.signatures` | block list of transcript signatures | `mt_config_fallback_signatures` → the rate-limit monitor |

**Track block keys:** `id`, `drive_serial`, `mount`, `role`, `fs`, and `branch` or `branch_pattern`.

- A track **with** a `drive_serial` is a drive track: it is READY when its device is mounted.
- A track **without** a `drive_serial` is a *directory* track: READY when its directory exists. The engine never probes `/proc/mounts` for it, so it is never reported as "unmounted" and never drags in the LUKS/mount operator hand-off that does not apply.
- `branch_pattern` is resolved from the HEAD of the track's `mount` checkout; an unresolvable track is reported and skipped, never guessed.

**Device block keys:** `id`, `adb_serial`, `model`, `capabilities`.

**`conductor`:** the named alias is never worktree-bound; its session stays on the shared `/home` checkout. Empty string means no alias is special-cased.

A minimal provisioned example (illustrative shape, not a file in this repo):

```yaml
schema_version: 1
host: my-host
tracks:
  - id: track-1
    role: main
    mount: /mnt/track-1/my_project
  - id: track-2
    role: feature
    drive_serial: "<device-serial>"
    mount: /mnt/track-2/my_project
    branch_pattern: "feature/*"
device_pool:
  - id: D1
    adb_serial: "<serial>"
    model: "<board>"
    capabilities: [hdmi, audio]
lease_policy:
  ttl_s: 900
aliases:
  - deepseek:provider
  - xiaomi:provider
excluded_aliases:
  - opencode
conductor: ""
fallback:
  signatures:
    - '"apiErrorStatus":429'
    - '"isApiErrorMessage":true'
```

## 4. The `MT_*` environment contract

Retained verbatim from the reference consumer; **no `MT_*` variable was renamed** when the engine was lifted into the constitution, because a rename would break every live host and every paired test.

| Variable | Meaning | Default |
| --- | --- | --- | --- |
| `MT_REPO_ROOT` | project/repo root | the script's `../..` — which, from `constitution/scripts/multitrack/`, is the **constitution**, not your project. Set it. |
| `MT_CONFIG` | explicit config path | — |
| `MT_CONFIG_DIR` | per-host config directory | `$(mt_repo_root)/config/multitrack` |
| `MT_HOST` | host key | system hostname → first 16 of the machine-id |
| `MT_ALIAS_DIR` | orchestrator runtime dir | `${XDG_RUNTIME_DIR:-/tmp}/<project>/multitrack/aliasorch` |
| `MT_LOCK_DIR` | device-lock runtime dir | `${XDG_RUNTIME_DIR:-/tmp}/<project>/multitrack/devicelock` |
| `MT_REGISTRY_LOCK` | streams-registry flock | `…/multitrack/registry.lock` |
| `MT_STREAMS_TSV` | streams registry TSV | `$MT_REPO_ROOT/.ws_state/streams.tsv` |
| `MT_ALIAS_ROSTER` | `name:kind,name:kind,…` roster override | config `aliases:` block, else built-in default |
| `MT_ALIAS_TTL` | binding lease TTL (seconds) | `900` |
| `MT_COOLDOWN` | session-class cooldown (seconds) | `300` |
| `MT_COOLDOWN_WEEKLY` | weekly-class cooldown | `604800` |
| `MT_COOLDOWN_SUBSCRIPTION_SENTINEL` | subscription-class "operational again" epoch | `4102444800` (2100-01-01Z) |
| `MT_LOCK_WAIT` | flock wait (seconds) | `10` |
| `MT_CONSUMER_ROOTS` | alias→consumer-root binding file | `${XDG_CONFIG_HOME:-$HOME/.config}/multitrack/consumer_roots.conf` |

The `MT_REPO_ROOT` default is the single most common tripwire: run a script directly out of the constitution submodule without setting it, and `.ws_state`, the runtime dirs and the config lookup all resolve against the constitution instead of your project.

## 5. Alias priority, cooldowns and recovery

### Native-first, by construction

The roster carries a `kind` tag per alias (`native` or `provider`). Selection **partitions by kind**: every operational native alias is considered before any provider alias, regardless of the order they appear in the file. The built-in default roster contains providers only (operator decision D20: native `claude1..5` are never used by default; set `MT_ALLOW_NATIVE_CLAUDE_ALIASES=1`, exactly `1`, to add `claude1..claude4` first). With natives in the roster, the guarantee does not depend on that ordering — it depends on the partition.

The example lists providers only: under operator decision D20 the native `claude1..5` aliases are not used by this project, and a config that lists them opts them back in.

The `aliases:` block has a strict grammar that fails closed. Once a top-level `aliases:` header is seen, every non-blank, non-comment line up to the next top-level key must be one of these spellings:

| Form | Example |
| --- | --- |
| scalar | `- deepseek:provider`, `- deepseek: provider`, `- "deepseek:provider"`, `- 'deepseek:provider'` |
| flow mapping | `- {name: deepseek, kind: provider}` |
| inline mapping | `- name: deepseek, kind: provider` |
| block mapping | `- name: deepseek` followed by a deeper-indented `kind: provider` (either key first) |
| flow list on the header line | `aliases: [deepseek:provider, xiaomi:provider]` |

The kind is `native` or `provider` (case-insensitive, quotes allowed); a name is `[A-Za-z0-9._-]+`. Anything else stops the orchestrator with `orchestrator: config aliases block rejected (line N): <reason>` on stderr and a non-zero exit, and nothing falls back to the default roster. Rejected spellings include: an unknown or missing kind, a duplicate name, an unknown key in a mapping, a mapping entry without `-`, a flow list spread over two lines, `aliases: []`, an empty block, a tab in the indentation, an `aliases:` key nested under another key, and a second top-level `aliases:`. Windows line ends are accepted. The test `scripts/multitrack/test_multitrack_default_roster_no_native.sh` runs every listed spelling. The `MT_ALIAS_ROSTER` environment override is a different input and is not parsed by this grammar.

Every consumer (orchestrator, worktree resolver, balancer) parses the roster through the one module `scripts/multitrack/lib/roster.sh` (`mt_roster_from_config`, `mt_roster_from_env`, `mt_roster_d20_filter`), so one config means one roster everywhere; a bare name with no kind is rejected (rc 3), never defaulted. The native `claude1..claude5` entries are dropped (named on stderr) unless `MT_ALLOW_NATIVE_CLAUDE_ALIASES` is exactly `1` (operator decision D20; whether an explicit native may bypass this is the open decision OD-3).

Built-in default roster (used only when neither `MT_ALIAS_ROSTER` nor a config `aliases:` block exists):

```text
# only when MT_ALLOW_NATIVE_CLAUDE_ALIASES=1 (otherwise omitted):
claude1:native claude2:native claude3:native claude4:native
# always:
deepseek:provider xiaomi:provider opencode:provider kimi-for-coding:provider
```

### Cooldowns are per reason class, not one flat timer

A limited alias is recorded with a **class** and an *operational-again* epoch. The class is deliberate, because "session 429", "weekly limit reached" and "subscription expired" are three different windows:

| Class | Default window | Rationale |
| --- | --- | --- | --- |
| `session` | `MT_COOLDOWN` = 300 s | self-heals at the next session reset |
| `weekly` | `MT_COOLDOWN_WEEKLY` = 604800 s (~7 d) | until the weekly reset |
| `subscription` | `MT_COOLDOWN_SUBSCRIPTION_SENTINEL` = 4102444800 | operational-again is **unknown** until a real renewal signal; the far-future sentinel guarantees the alias is never auto-picked |

`--until <epoch>` always wins over the class default, so a real reset marker parsed from a transcript overrides the estimate. A subscription-expired alias stays parked until `mark-operational` (or a renewed `--until`) clears it — the engine never guesses a renewal date.

### Fallback and recovery

| Operation | What it does |
| --- | --- | --- |
| `fallback --track T [--class C] [--until E]` | Move track `T` from its current alias to the next available one. Preference: a fresh unbound alias first, else a healthy already-bound alias (least-loaded). Leases are untouched. When **every** alias is cooled it parks and exits `5`. |
| `mark-limited --alias A [--class C]` | Record that an alias is not operational until the class window (or `--until`) elapses. |
| `mark-operational --alias A` | Clear a cooldown now (used after a real renewal). |
| `promote` | Rebind tracks **upward** to a higher-priority alias that has become available again — native before provider — preserving worktrees and device leases. |
| `heartbeat --alias A [--ttl S]` | Extend a binding's lease. A silent binding expires and is reaped. |
| `reap` | Expire stale bindings and elapsed cooldowns. |

Measured behaviour (2026-12-04, isolated registry): binding `deepseek` to `track-1`, then `promote`, printed

```text
PROMOTE: track=track-1 deepseek->claude1 (higher-priority alias recovered; leases untouched)
PROMOTE: 1 track(s) rebound upward to a higher-priority alias
```

and the binding's TTL was refreshed to the full default. That is the native-first rule doing its job: a provider alias is used only while no native is operational.

### Deadlock freedom, stated as a design claim

The binding relaxes mutual exclusion on the alias side (an alias may hold several tracks), eliminates hold-and-wait (the pair is claimed atomically), relaxes no-preemption via lease TTL + heartbeat + reap, and eliminates circular wait (binding is non-blocking: it wins or returns `EBUSY` at once). The only lock ever held is a short bounded `flock -w` on the registry, released before any device work. That claim is asserted by the paired stress test in this directory, not by this paragraph.

## 6. Registry files

All under `MT_ALIAS_DIR` (tmpfs unless you pin it):

| File | Shape | Rewrite discipline |
| --- | --- | --- | --- |
| `bindings.snapshot` | `alias\|track\|worktree\|pid\|acq\|exp\|state` | atomic rewrite |
| `cooldowns.snapshot` | `alias\|until\|reason` | atomic rewrite |
| `events.jsonl` | `BIND` / `UNBIND` / `HANDOFF` / `FALLBACK` / `HEARTBEAT` / `REAP` / `COOLDOWN` / `DENY` | append-only, never rewritten |
| `registry.lock` | — | flock target |

`events.jsonl` is the audit trail. When a track moved and you did not, that file says why.

## 7. Entry points and their flags

### `multitrack.sh` — the entrypoint

```text
multitrack.sh status   read-only: per-track registry + live mount probe + device-lock state
multitrack.sh up       preflight mounts (read-only), reconcile registry, report blocked;
                       NEVER mounts/formats a drive
multitrack.sh help     this help
Env : MT_HOST  MT_CONFIG  MT_STREAMS_TSV  MT_REGISTRY_LOCK
Exit: 0 ok · 2 usage · 20 operator-blocked (up) · 1 internal
```

`up` reports blocked tracks and exits `20`; it never mounts or formats anything. Mounting stays an operator act.

### `multitrack_alias_orchestrator.sh` — the ruler core

```text
aliases | tracks | status
bind --alias A --track T [--worktree P] [--ttl S]
unbind (--alias A | --track T)
heartbeat --alias A [--ttl S]
fallback --track T [--reason R] [--class session|weekly|subscription] [--until E] [--ttl S]
mark-limited --alias A [--class session|weekly|subscription] [--until E] [--reason R]
mark-operational --alias A
promote [--ttl S]
auto-assign [--ttl S]
acquire-devices --track T [ARBITER acquire ARGS...]
release-devices --track T [--device D]
handoff --from-track T1 --to-track T2 (--devices d,d | --caps c [--count N])
reap
reconcile
```

Device subcommands forward `--device`, `--devices`, `--caps`, `--count`, `--policy`, `--pid` verbatim to the arbiter — this layer never reimplements device leasing.

### `multitrack_cwd_hook.sh` — the toolkit adapter

```text
multitrack_cwd_hook.sh <alias>          hook mode: print the worktree, or print nothing
multitrack_cwd_hook.sh --install        symlink ~/.local/bin/claude-cwd-hook -> here
multitrack_cwd_hook.sh --uninstall      remove that symlink (only if ours)
multitrack_cwd_hook.sh --status         show the symlink + per-alias resolution
multitrack_cwd_hook.sh --consumer-root [alias]   diagnostic: resolved project root + why
```

The contract with the toolkit is deliberately thin: on success print one absolute directory on stdout and exit 0; otherwise print nothing (any exit) and the toolkit stays on `/home`. `MULTITRACK_DISABLE=1` prints nothing and exits 0.

The hook also resolves **which consumer project** this invocation is for, since it fires when there is by construction no project context. First hit wins: `MT_REPO_ROOT` env → nearest ancestor of `$PWD` carrying `config/multitrack/` → the operator binding file `MT_CONSUMER_ROOTS` → nothing (backend-compatible self-location).

### `multitrack_balance.sh` — a sourced library, not a command

This one has no CLI. It is a pure-function library sourced by the worker-pool spawner:

```bash
. scripts/multitrack/multitrack_balance.sh
route=$(mt_balance_select) && echo "spawn onto: $route"
mt_balance_mark_spawn "$route" "$pid"
mt_balance_mark_done  "$route" "$pid"
mt_balance_mark_fail  "$route" rate-limit
```

Route encoding: a native route is an alias name (`claude2`); a provider route is `<provider>,<model>` (`opencode,big-pickle`). `mt_balance_select` touches no network and no `claude` binary — it is a pure function of the inflight registry and the operable set, which is what makes it testable deterministically. The one network-touching function (`mt_provider_operability_probe`) only writes the operable-set cache and is not on the select path.

### `gen_agent_label_defs.sh` / `install_agent_label_defs.sh`

See section 9.

## 8. Exit codes

### `multitrack.sh`

| Code | Meaning |
| --- | --- | --- |
| `0` | ok |
| `1` | internal error |
| `2` | usage (including no arguments) |
| `20` | operator-blocked (from `up`) |

### `multitrack_alias_orchestrator.sh`

| Code | Symbol in the message | Meaning |
| --- | --- | --- | --- |
| `0` | — | success |
| `1` | `FATAL` | internal error, or `registry busy` (flock timeout) |
| `2` | `usage` / `EBADCLASS` | bad invocation; `--class` not `session\|weekly\|subscription` |
| `3` | `EBUSY` / `EHANDOFF` | the track is already driven by another alias, or a hand-off could not complete even after releasing the source |
| `4` | `ENOTRACK` / `ENOBIND` / `ENOALIAS` | unknown track, no binding to act on, or an alias not in the roster |
| `5` | `ENOFREE` | every alias is bound or cooled — parked (a bounded block, not a crash) |

### `install_agent_label_defs.sh`

| Code | Meaning |
| --- | --- | --- |
| `0` | ok |
| `1` | drift detected under `--check` |
| `2` | usage |
| `3` | a target is a HAND-MADE file (left untouched) |
| `4` | a target is a HAND-EDITED generated file (left untouched) |
| `5` | internal error |
| `6` | refused: the project root or out-dir is the home directory, an ancestor of it, a user-level agent config directory, or inside one — nothing written |

A per-track refusal (`3`/`4`) never stops the other tracks.

## 9. Agent-label types

The agents list renders only `<subagent_type>  <live progress>`, so the work-stream label is baked into the agent **type name**:

```text
T<N>-<sanitised-branch>-<model>-<effort>          e.g. T1-main-sonnet-high
```

`gen_agent_label_defs.sh --track <N> --branch <name> --out-dir <dir> [--models sonnet,opus] [--efforts low,medium,high,xhigh,max] [--check] [--dry-run]` writes one definition per (model × effort), deterministically and idempotently. `--check` writes nothing and exits `1` on missing, stale, hand-edited or extra generated files.

`install_agent_label_defs.sh` does the same for every track the consumer declares, into `<project>/.claude/agents` by default, wired from `post_update_hook.sh` on every constitution pull.

**Honest boundary:** a definition *sets* `model:` and `effort:` in its frontmatter, but an Agent-tool call's own `model` / `effort` parameters override it. The guard warns (and blocks under `AGENT_TYPE_LABEL_ENFORCE=1`) when a call's parameters disagree with the type name. `T<N>-<branch>-opus-xhigh` is the reviewer / merge-conflict substrate.

`AGENT_LABEL_MODEL_NAMES` selects the naming shape: `false` (default) keeps the model segment mandatory in every type name; `true` lets non-opus types drop it (`T<N>-<branch>-<effort>`) while opus types keep it. Flipping the default is an operator decision that requires amending the canon sentence first.

## 10. Worked read-only observations

Measured 2026-12-04 on this host, with an isolated registry (`MT_ALIAS_DIR=/tmp/mtprobe/ao`) so no real state was touched.

```bash
bash scripts/multitrack/multitrack.sh --help
```

```text
multitrack.sh — multi-track development entrypoint (§11.4.167)

  status   read-only: per-track registry + live mount probe + device-lock state
  up       preflight mounts (read-only), reconcile registry, report blocked;
           NEVER mounts/formats a drive
  help     this help

Env : MT_HOST  MT_CONFIG  MT_STREAMS_TSV  MT_REGISTRY_LOCK
Exit: 0 ok · 2 usage · 20 operator-blocked (up) · 1 internal
See docs/scripts/multitrack.md + docs/guides/MULTITRACK_WORKTREE_RUNBOOK.md
```

**Correction (2026-12-06).** That last line points at `docs/guides/MULTITRACK_WORKTREE_RUNBOOK.md`,
which does not exist anywhere in this repository — `find docs -iname '*MULTITRACK_WORKTREE*'` returns
nothing, so the path is stale in the script's own help text. The transcript above is left verbatim
because it is quoted output of `multitrack.sh --help`, and correcting it means editing the script,
not this manual. Read that line as [`docs/scripts/multitrack.md`](../scripts/multitrack.md) plus the
[multitrack task guide](../guides/multitrack_guide.md), which both exist.

```bash
MT_REPO_ROOT=$PWD bash scripts/multitrack/multitrack_alias_orchestrator.sh aliases
```

```text
NOTICE: multitrack is running in DEFAULT SINGLE-TRACK MODE.
        This host has NO per-host config — this is the DEFAULT,
        NOT a provisioned multi-track host.
  host          : anton
  looked for    : …/config/multitrack/anton.yaml   (absent)
  tracks        : 1 (default)
  track-1 root  : …  (the invocation project root)
==============================================================
ALIAS             KIND      STATE       TRACK(S)
claude1           native    free        -
claude2           native    free        -
claude3           native    free        -
claude4           native    free        -
deepseek          provider  free        -
xiaomi            provider  free        -
opencode          provider  free        -
kimi-for-coding   provider  free        -
```

And the cooldown display after `mark-limited --alias claude2 --class session`:

```text
== cooldown (limited aliases: class + operational-again) ==
claude2           class=session      remaining=300s operational-again-epoch=1796407244 reason=429 rate limit
```

## 11. What this engine does not do

- **It does not mount, format or unlock drives.** `up` preflights and reports; the operator mounts.
- **It does not store keys.** The roster is names only; account keys live outside the repository (§11.4.10). Any command that prints an alias prints a name.
- **It does not own device leasing.** Device arbitration is delegated to `multitrack_device_lock.sh`; this layer calls it, never reimplements it.
- **It does not decide whether to spawn a worker.** `multitrack_balance.sh` decides *which route*; the RB-05 spawner decides *whether*, and the host-safety budget guard runs there first.
- **It does not persist bindings across a reboot.** By design: a binding is ephemeral state on tmpfs.
- **It does not guarantee a label definition's model/effort.** The frontmatter sets them; an Agent call's own parameters win (section 9).
- **It does not resolve your project root for you.** `MT_REPO_ROOT` must be set when the scripts are run from inside the constitution submodule. This is documented, warned about, and not guessed.
