# Multitrack Ruler — FAQ

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:56:49Z |
| Status | active |
**Status summary:** The questions that actually come up about the multitrack engine, answered with the real behaviour, the exit codes, and the honest limits.
**Authority:** Constitution §11.4.167, §11.4.176, §11.4.177, §11.4.182, §11.4.187, §11.4.196. Measured statements were captured on 2026-12-04 on host `anton` with an isolated registry; anything unverified is marked `UNCONFIRMED:`.
**Scope:** Universal (§11.4.17).

Related: [user manual](../manuals/multitrack_manual.md) · [task guide](../guides/multitrack_guide.md)

## Table of contents

- [Orientation](#orientation)
- [Tracks and bindings](#tracks-and-bindings)
- [Aliases, priority and cooldowns](#aliases-priority-and-cooldowns)
- [Devices](#devices)
- [Installation and project resolution](#installation-and-project-resolution)
- [Known limits](#known-limits)

## Orientation

**1. What is "the ruler"?**
The orchestration layer that decides which agent alias drives which track, in which directory, and with which devices. It is the collection of scripts in `scripts/multitrack/`, not a single binary: `multitrack.sh` is the read-mostly entrypoint, `multitrack_alias_orchestrator.sh` is the alias↔track core, and the rest are cooperating helpers.

**2. Do I need a per-host config to use it?**
No. A host with no `config/multitrack/<hostname>.yaml` runs in **default single-track mode**: one track, `track-1` = the invocation project root, no worktrees, no drives, plus a loud stderr notice. Multi-track is opt-in. Malformed configs are still fatal — the engine refuses to default past ambiguity.

**3. Why does every command print that NOTICE?**
Because a defaulted setup must never be mistaken for a provisioned one. The notice names the mode, the host, the config path it looked for, the track count and the resolved Track 1. There is no flag to silence it; providing a config is the way it goes away.

**4. Is the notice evidence that multitrack is broken on this host?**
No. Measured 2026-12-04 on `anton`: no host config existed, and `status`, `aliases`, `tracks`, `bind`, `promote` and `fallback` all worked in default mode with exit 0.

## Tracks and bindings

**5. Why does `bind` refuse with EBUSY?**
One track has exactly one alias. If the track is already bound:

```text
EBUSY: track 'track-1' already driven by alias 'claude1' (one track = one alias)
```

exit `3`. `unbind` first. Binding is deliberately non-blocking — it wins or returns at once, so no deadlock cycle can form.

**6. Can two aliases work the same track?**
No, and that is the core invariant. The converse is allowed and intended: one alias may hold several tracks when unbound aliases are scarce.

**7. Where do bindings live, and do they survive a reboot?**
In `MT_ALIAS_DIR` on tmpfs (`bindings.snapshot`, `cooldowns.snapshot`, `events.jsonl`, `registry.lock`). They do **not** survive a reboot — a binding has no meaning once every alias process has exited, and the design records that honestly instead of pretending to persist.

**8. What expires a binding?**
The lease TTL (`MT_ALIAS_TTL`, default 900 s) refreshed by `heartbeat`, plus `reap` for stale entries. A silently dead alias cannot hold a track hostage.

**9. What is `conductor` in the config?**
The alias designated to stay on the shared `/home` checkout. It is never worktree-bound: `resolve` prints nothing for it and bind-on-start never binds it. Empty string (the default) means no alias is special-cased.

**10. What is `events.jsonl` for?**
It is the audit trail: `BIND`, `UNBIND`, `HANDOFF`, `FALLBACK`, `HEARTBEAT`, `REAP`, `COOLDOWN`, `DENY`. Append-only, never rewritten. When a track moved and you did not, this file says why.

## Aliases, priority and cooldowns

**11. Is native-first just an ordering convention in the file?**
No. The roster tags each alias with a kind and selection **partitions by kind**, so every operational native is considered before any provider regardless of file order. The default roster lists natives first for readability; the guarantee does not depend on that.

**12. Why does it park when a provider alias is still free?**
It parks only when nothing usable is left. `fallback` prefers a fresh unbound alias, then a healthy already-bound one, and returns `ENOFREE` exit `5` only when every alias is bound or cooled. A free provider alias is used before parking.

**13. What does `promote` do that `fallback` does not?**
`fallback` moves a track *off* a failing alias. `promote` moves tracks *upward* when a higher-priority alias recovers. Measured: binding `deepseek` to `track-1` then `promote` printed `PROMOTE: track=track-1 deepseek->claude1 (higher-priority alias recovered; leases untouched)` and refreshed the TTL.

**14. Why three cooldown classes instead of one timer?**
Because "session 429", "weekly limit reached" and "subscription expired" are three different *operational-again* windows. Session defaults to 300 s (self-heals at reset), weekly to 604800 s (until the weekly reset), and subscription to a far-future sentinel (2100-01-01Z) because the renewal date is genuinely unknown. Using one flat timer would either return too early or park a healthy alias.

**15. How do I clear a cooldown early?**
`mark-operational --alias A`. Do it when the limit is genuinely gone — for example after a real renewal. Do not use it to "see if it works now": that is the guess the class system exists to avoid.

**16. I know the exact reset time. Can I pass it?**
Yes: `--until <epoch>` wins over the class default, on both `mark-limited` and `fallback`.

**17. What if the class is wrong in my command?**
It is refused, not coerced: `EBADCLASS: --class must be session|weekly|subscription (got 'bogus')`, exit `2`.

**18. Does `fallback` lose device leases?**
No. Leases are keyed by the stable track id in the arbiter — the alias changes, not the track. That is why the hand-off is race-free.

## Devices

**19. Does this layer lease devices itself?**
No. It delegates to `multitrack_device_lock.sh` and forwards `--device`, `--devices`, `--caps`, `--count`, `--policy` and `--pid` verbatim. Reimplementing the arbiter here would be a §11.4.74 violation.

**20. `handoff` failed with EHANDOFF. What now?**
Exit `3`, and the device is free but unassigned: the target could not acquire even after the source released. Run `status`, then `acquire-devices --track <to>` directly.

**21. `acquire-devices` refuses with ENOBIND. Why?**
The track has no bound alias. Leasing a device to a track nobody drives is the exact state the arbiter prevents. Bind an alias first.

**22. A host declares no `device_pool`. Is that an error?**
No. It reports an honestly empty pool; only the commands that genuinely need a device (`acquire`, `release`, `heartbeat`, `reap`, `reconcile`) refuse.

**23. Can two tracks hold the same device?**
Not through these commands. The arbiter is single-owner by capability, all-or-nothing, non-blocking and TTL-reaped. If you bypass it and edit the leases file, you have left the guarantee behind.

## Installation and project resolution

**24. Why must I set `MT_REPO_ROOT`?**
Because the scripts live at `constitution/scripts/multitrack/`, so their own `../..` resolves to the constitution submodule, not your project. Without the pin, config lookup, `.ws_state` and the runtime namespace all point at the wrong tree. The engine resolves explicitly rather than guessing, which is why the failure is visible instead of subtle.

**25. Where should the cwd hook be installed from?**
Outside every consumer checkout. The engine's own README warns that a symlink from `~/.local/bin/` into one project's tree couples every project's tooling availability and version to that checkout. Measured on this host, the installed link is:

```text
installed   : /home/milosvasic/.local/bin/claude-cwd-hook -> /home/milosvasic/Projects/boba/constitution/scripts/multitrack/multitrack_cwd_hook.sh
```

That is a consumer checkout — the exact shape the README warns against. It works today; it will drift the moment that checkout moves or changes version. Reinstall from a location outside every consumer (or use the toolkit's per-project `CMA_CWD_HOOK` seam). This is a host-configuration finding, not a code defect, and the engine's own bootstrap corroborates it — measured, `multitrack_bootstrap.sh --check` printed:

```text
NOTE: /home/milosvasic/.local/bin/claude-cwd-hook -> /home/milosvasic/Projects/boba/constitution/scripts/multitrack/multitrack_cwd_hook.sh (points elsewhere — left as-is;
      --install refuses to clobber a foreign symlink)
```

So `--install` already protects you from silently repointing it; fixing it is a deliberate `--uninstall` then `--install`.

**26. Which project does the hook think I am in?**
Ask it: `multitrack_cwd_hook.sh --consumer-root <alias>`. It prints the resolved root and the rule that resolved it — `MT_REPO_ROOT` env pin, an ancestor of `$PWD` carrying `config/multitrack/`, the operator binding file, or self-location.

**27. What is the binding-file format for consumer roots?**

```text
default  = /mnt/track1/my_project
claude2  = /mnt/track1/other_project     # alias key beats `default`
```

It is parsed, never sourced, so a typo cannot execute. A named path that does not carry `config/multitrack/` is reported on stderr and **ignored** — never silently trusted.

**28. How do I turn the hook off temporarily?**
`MULTITRACK_DISABLE=1` prints nothing and exits 0, which leaves the session in the shared checkout. `--uninstall` removes the symlink only if it is ours.

**29. What do the agent-label type names mean?**
`T<N>-<sanitised-branch>-<model>-<effort>`, for example `T1-main-sonnet-high`. The label is baked into the type name because the agents list renders only the type name and live progress. `T<N>-<branch>-opus-xhigh` is the reviewer / merge-conflict substrate.

**30. Does the label enforce the model and effort?**
No. The definition sets them in frontmatter, but an Agent-tool call's own `model` / `effort` parameters override the frontmatter. The guard warns, and blocks under `AGENT_TYPE_LABEL_ENFORCE=1`. Treating the type name as enforcement would be a bluff.

## Known limits

**31. Does `multitrack.sh up` mount my drives?**
No. It preflights mounts (read-only), reconciles the registry, reports blocked tracks and exits `20` for operator-blocked. It never mounts or formats. Mounting stays an operator act.

**32. Can I run the orchestrator with no arguments?**
It prints usage and exits `2`. `--help` prints the same usage and exits `0`.

**33. Is `multitrack_balance.sh` a command?**
No — it is a sourced library of pure functions (`mt_balance_select`, `mt_balance_mark_spawn`, `mt_balance_mark_done`, `mt_balance_mark_fail`). It decides *which route*; it never decides whether to spawn. Running it as a script does nothing useful.

**34. Does `mt_balance_select` touch the network?**
No. It is a pure function of the inflight registry and the operable set. The one network-touching function (`mt_provider_operability_probe`) writes the operable cache and is not on the select path, which is what makes deterministic tests possible.

**35. Do commands with `--status` have zero side effects?**
They create `MT_ALIAS_DIR` on first use (an empty registry is a legitimate state to report) and they never mutate bindings or cooldowns. If you need a strictly zero-side-effect inspection, point `MT_ALIAS_DIR` at a scratch path.

**36. Is the deadlock-freedom property proven here, or asserted?**
Asserted by the paired stress/chaos test in this directory (`test_multitrack_alias_orchestrator.sh` and siblings — the `test_multitrack_*` suites). This FAQ does not claim to have re-run them; treat the property as tested-by-suite, and re-run the suite if you change the locking.

**37. Does the engine know which branch a track is on?**
Only through `branch` (literal) or `branch_pattern` (resolved from the HEAD of the track's mount checkout). An unresolvable track is reported and skipped, never guessed.

**38. Is anything in this engine project-specific?**
No, by design: it is inherited verbatim and carries zero project literals. Every host value — mount paths, serials, alias maps, priorities — is consumer DATA in your own config. If you find a project name inside `scripts/multitrack/`, that is a defect.
