# Extensions Catalog - governed extensions of the constitution repository

| Field | Value |
| --- | --- |
| Revision | 10 |
| Created | 2026-11-02 |
| Last modified | 2026-12-05 |
| Status | draft |
| Status summary | This revision (2026-12-05) adds the HOST extension inventory: every entry of `~/.pi/agent/extensions/` and every registered Pi package classified (managed-symlink / external with an owner and a reason), the capability x platform matrix made DATA with a re-verifiable mechanism per cell, and the gate that refuses an unexplained entry. Landing it surfaced the `rtk.ts` installed-but-unmanaged class, corrected audit SC-07 for Pi by measurement (Pi reaches all three of Lumen/CodeGraph/Jev), fixed SC-08's dead `relinked=` counter, and recorded the SC-11 duplicate decision as PENDING (never a pass) until the operator removal lands. It also closes the FIVE "no verified wiring mechanism" rows: the previous seam collapsed three INDEPENDENT mechanism axes into one column, so kimi/qwen/codex/kilo/gemini were reported unwireable while each had a working MCP config (and, for kimi/qwen/codex/kilo, a skills location). Each axis is now detected, wired and verified separately, and the CodeGraph/Lumen/SpecKit stack has its own measured matrix below. Two stale claims are CORRECTED, not re-worded: "no skills directory was found in ~/.qwen" (qwen resolves every skill from ~/.agents/skills — proven by running `qwen skills list`) and the Codex/Gemini "wires nothing" notes. Earlier: the WIRING seam (`scripts/agent_extensions/install_agent_extensions.sh`) that the first catalogue recorded as missing — skills and the Pi extension are now symlinked by reference into every DETECTED platform and file-verified by the installer, and its fixtures + paired mutants ran; and the Claude Code skill cells were RE-GRADED from SUPPORTED to CONFIG-ONLY because the earlier SUPPORTED was a local, weaker definition that §11.4.228(A)(1) does not permit — SUPPORTED needs a recorded per-platform liveness probe, and no platform load probe exists. The downgrade is recorded, not hidden. |
| Authority | §11.4.228 (B) provenance and (C) catalogue with per-platform matrix; §11.4.6 no guessing; §11.4.212 README reachability. |
| Scope | Every extension (skill, MCP, plugin, hook, adapter, LSP) shipped in this repository. Not the extensions of consuming projects. |
| Issues | none |

## Table of contents

- [How to read this catalogue](#how-to-read-this-catalogue)
- [Extension flow](#extension-flow)
- [Catalogue](#catalogue)
- [Per-platform compatibility matrix](#per-platform-compatibility-matrix)
- [Liveness evidence](#liveness-evidence)
- [Unconfirmed](#unconfirmed)

## How to read this catalogue

Commit column re-measured 2026-11-02 with `git log -1 --format=%h -- <exact path>`; for MCP rows with an `a -> b` path the commit is that of the MCP config file `a` (the extension's own file), not the script it points to. Source for every row: repository `git@github.com:HelixDevelopment/constitution.git`. The commit shown is the last commit touching that path (`git log -1 -- <path>`), measured 2026-11-02 at HEAD `ca88eda`. Closed vocabulary for compatibility: `SUPPORTED` (installer code that wires it for that platform plus a test file that exercises it), `CONFIG-ONLY` (a config or shim is written for that platform, no liveness test of the platform itself found), `UNSUPPORTED` (the repo states it is not supported), `UNTESTED` (no evidence either way; never read as supported). The platforms are Claude Code, OpenCode, Gemini CLI, Qwen Code, Kimi and pi. Codex CLI also receives generated command shims (`scripts/install_cli_agent_plugins.sh`) and is listed in the notes only.

## Extension flow

```mermaid
flowchart LR
  REG[actions/registry.yaml] --> GEN[generate_agent_prefix_commands.sh]
  GEN --> PLG[plugins/helix commands]
  GEN --> SHIM[actions/generated gemini, qwen, codex]
  SK[skills/*] --> INST[install_cli_agent_plugins.sh]
  PLG --> INST
  INST --> CL[.claude/skills symlinks + helix plugin]
  INST --> OT[.gemini, .qwen, prompts shims]
  PUH[post_update_hook.sh] --> INST
  JEV[skills/jev-decision-layer/register.sh] --> AG[claude, kimi, opencode, pi configs]
  MCP[mcp/*.json and templates] --> AG
```

## Catalogue

| Extension | Type | Path | Source repo | Commit | Liveness evidence |
| --- | --- | --- | --- | --- | --- |
| action-prefix-system | skill | `skills/action-prefix-system` | git@github.com:HelixDevelopment/constitution.git | a24b762 | `tests/action_prefix/test_hook_e2e.sh`, `tests/test_cli_agent_plugins.sh`, `tests/constitution_cmd/test_register.sh` |
| constitution | skill | `skills/constitution` | git@github.com:HelixDevelopment/constitution.git | e7b897c | `tests/constitution_cmd/test_constitution_cmd.sh`, `tests/constitution_cmd/test_register.sh` |
| jev-decision-layer | skill + per-agent installer | `skills/jev-decision-layer` | git@github.com:HelixDevelopment/constitution.git | 9ebbf98 | `tests/jev/test_skill_and_action_registration.sh`, `tests/jev/test_mcp_register_hardening.sh` |
| label-sync | skill | `skills/label-sync` | git@github.com:HelixDevelopment/constitution.git | c2f6b3c | `tests/test_cli_agent_plugins.sh`, `tests/constitution_cmd/test_register.sh` |
| media-validator | skill | `skills/media-validator` | git@github.com:HelixDevelopment/constitution.git | a24b762 | `tests/test_cli_agent_plugins.sh`, `tests/constitution_cmd/test_register.sh` |
| multitrack | skill | `skills/multitrack` | git@github.com:HelixDevelopment/constitution.git | a24b762 | `tests/test_cli_agent_plugins.sh`, `tests/constitution_cmd/test_register.sh` |
| reporting-workable-items | skill | `skills/reporting-workable-items` | git@github.com:HelixDevelopment/constitution.git | a24b762 | `tests/test_cli_agent_plugins.sh`, `tests/constitution_cmd/test_register.sh` |
| scheduled-work-queue | skill | `skills/scheduled-work-queue` | git@github.com:HelixDevelopment/constitution.git | bb0d4cd | `tests/test_cli_agent_plugins.sh`, `tests/constitution_cmd/test_register.sh` |
| session-sync | skill | `skills/session-sync` | git@github.com:HelixDevelopment/constitution.git | a24b762 | `tests/test_cli_agent_plugins.sh`, `tests/constitution_cmd/test_register.sh` |
| skill-catalog | skill | `skills/skill-catalog` | git@github.com:HelixDevelopment/constitution.git | a24b762 | `tests/test_cli_agent_plugins.sh`, `tests/constitution_cmd/test_register.sh` |
| workable-item-lifecycle | skill | `skills/workable-item-lifecycle` | git@github.com:HelixDevelopment/constitution.git | 09dacd6 | `tests/test_cli_agent_plugins.sh`, `tests/constitution_cmd/test_register.sh` |
| helix (plugin) | plugin (generated slash commands) | `plugins/helix + actions/registry.yaml + actions/generated/` | git@github.com:HelixDevelopment/constitution.git | e7b897c | `tests/test_cli_agent_plugins.sh`, `tests/action_prefix/test_hook_e2e.sh`; Gemini/Qwen shims: none |
| pi-constitution | plugin (Pi extension, schema pi.extension.v1) | `plugins/pi-constitution/ + plugin.json + pi-constitution.ts` | git@github.com:HelixDevelopment/constitution.git | ecfb6339 | `plugins/pi-constitution/pi-constitution.ts` (session_start audit + tool_call guard + pi-constitution-doctor tool); verified via `pi-constitution-doctor` on HEAD ecfb6339 |
| pi-context-pruner | plugin (Pi extension, schema pi.extension.v1) | `plugins/pi-context-pruner/ + plugin.json + pi-context-pruner.ts` | git@github.com:HelixDevelopment/constitution.git | the landing commit of this revision; re-measure with `git log -1 --format=%h -- plugins/pi-context-pruner` | `plugins/pi-context-pruner/prune.test.mjs` (14/14 executed, 3/3 determinism runs identical), `tests/extensions/test_pi_context_pruner_mutation.sh` (4/4 mutants killed); registered in `tests/extensions/run_all.sh` |
| label-sync (MCP) | MCP server | `mcp/label-sync-mcp.json -> scripts/label-sync/mcp/label-mcp.sh` | git@github.com:HelixDevelopment/constitution.git | 47353b6 | `scripts/label-sync/mcp/prove_mcp_mutations.sh` |
| codegraph (MCP) | MCP server | `mcp/codegraph-mcp.json -> scripts/codegraph/codegraph_mcp.sh` (project `.mcp.json` registers the same wrapper) | git@github.com:HelixDevelopment/constitution.git | the landing commit of this revision; re-measure with `git log -1 --format=%h -- mcp/codegraph-mcp.json` | `scripts/codegraph/tests/test_mcp_serve_readonly_argv.sh` (7/7 incl. 2 killed mutants), `scripts/gates/cm_codegraph_single_writer.sh` + `cm_codegraph_single_writer_mutation_test.sh` (12/12) |
| media-validator (MCP) | MCP server | `mcp/media-validator-mcp.json -> skills/media-validator/media-validator.sh` | git@github.com:HelixDevelopment/constitution.git | 0a6aea9 | none |
| scheduled-work (MCP) | MCP server | `mcp/scheduled-work-mcp.json -> scripts/scheduled-work-engine/bin/scheduled-work` | git@github.com:HelixDevelopment/constitution.git | 2c338a4 | `scripts/scheduled-work-engine/test/integration_test.go`, `scripts/scheduled-work-engine/test/live_smoke.sh` |
| jev-decisions (MCP template) | MCP template | `mcp/templates/jev-decisions.json.tmpl` | git@github.com:HelixDevelopment/constitution.git | 62047d9 | `tests/jev/test_mcp_register_hardening.sh` |
| action-prefix hook | hook (UserPromptSubmit) | `scripts/hooks/action_prefix_expand.sh` | git@github.com:HelixDevelopment/constitution.git | 67c5063 | `tests/action_prefix/test_hook_e2e.sh` |
| guard hooks (branch, destructive-paths, forbidden-commands, track-label, work-track-binding, evidence-store-write) | hooks (PreToolUse) | `scripts/hooks/guard-*.sh, guard-destructive-paths.py` | git@github.com:HelixDevelopment/constitution.git | ee581e3 | `scripts/hooks/test_guard_*.sh`, `scripts/hooks/test_guard_bypasses.py` |
| label-sync hooks | hooks (session/prompt/stop) | `scripts/label-sync/hooks/` | git@github.com:HelixDevelopment/constitution.git | 53bdf52 | `scripts/label-sync/adapters/tests/test_adapters.sh` |
| label-sync adapters | per-agent adapters | `scripts/label-sync/adapters/{kimi,opencode,gemini,qwen,codex,crush,aider,generic}` | git@github.com:HelixDevelopment/constitution.git | 09dacd6 | `scripts/label-sync/adapters/tests/test_adapters.sh`, `scripts/label-sync/adapters/tests/test_real_agents.sh` |
| jev decision layer scripts | tooling (bootstrap, probe, calibrate, status) | `scripts/jev/` | git@github.com:HelixDevelopment/constitution.git | a0609ec | `tests/jev/run_all.sh` (e.g. `test_bootstrap_idempotent.sh`) |
| constitution_ext engine | extension manager (experimental, dormant) | `scripts/constitution_ext/` | git@github.com:HelixDevelopment/constitution.git | c252eed | `tests/extensions/run_all.sh` |
| agent-extensions installer | wiring seam (symlink installer + platform/extension DATA) | `scripts/agent_extensions/{install_agent_extensions.sh,platforms.tsv,extensions.tsv}` | git@github.com:HelixDevelopment/constitution.git | the landing commit of this catalogue revision; re-measure with `git log -1 --format=%h -- scripts/agent_extensions` | `tests/extensions/test_install_agent_extensions.sh` (12/12 executed), `tests/extensions/test_install_agent_extensions_mutation.sh` (3/3 mutants killed), registered in `tests/extensions/run_all.sh` |
| LSP servers | LSP | `none present in this repository` | n/a | n/a | none |

Reading of SUPPORTED: it means only that installer code wiring the extension for that platform and a test file naming it exist; the tests were not executed for this catalogue, so it is weaker than the §11.4.228(C) liveness evidence (a captured per-platform load test) and must not be read as that.

Provenance files: `skills/constitution/EXTENSION_SOURCE.yaml` and `skills/jev-decision-layer/EXTENSION_SOURCE.yaml` exist; the other skills carry no `EXTENSION_SOURCE.yaml` (a tracked gap under §11.4.228(B), the commit column above stands in for it).

## The wiring seam (measured 2026-12-04)

`scripts/agent_extensions/install_agent_extensions.sh` is the ONE installer that
makes the extensions reachable to every agent — the seam §11.4.228's own anchor
records as missing (skills present in the tree, wired into no platform).

**It is also the ONE link AUTHORITY (CON-655, audit findings SC-01/SC-10).** No
other script authors an agent-extension symlink. `scripts/install_cli_agent_plugins.sh`
delegates its `.claude/skills` wiring here and verifies the result read-only;
`scripts/skill_activation/skill_activate.sh` toggles membership of the same
directories but creates its links through the same shared mechanism
(`hc_ln_relative`). Gate `CM-TRACKED-SYMLINK-NOT-ABSOLUTE` enforces this: a second
writer, a bare `ln -s` outside the authority, or a re-run that moves any stored
link target FAILs the gate.

The link rules, in one place:

- a link whose target is **inside the repository stores a RELATIVE target**, computed by
  `scripts/portable_symlink_lib.sh` — it keeps resolving at any checkout path on any host;
- a link whose target is **outside the repository is never tracked**: host-scope links live in
  `~/.pi`, `~/.claude`, `~/.config/opencode` (no repository contains them) and the project-scope
  destination `.claude/` is gitignored, so such a link can never become shared state;
- the stored text is always exactly `hc_want_relative`, so a second run is a byte-identical no-op
  and a hand-planted absolute link is repaired in one run;
- the library's honest ABSOLUTE fallback (two paths sharing no root) is the only case that may store
  an absolute target, and such a link always lives outside any repository.

What it does, per §11.4.228(D): detects platforms from their own config dirs/CLIs
(DATA: `scripts/agent_extensions/platforms.tsv`), wires each of FOUR INDEPENDENT
mechanism axes from a single canonical source, verifies every write by re-reading
it (§11.4.200), and reports `installed | already-present | relinked |
would-install | would-relink | unsupported | detection-unsupported | delegated |
skipped | failed`.

The three axes exist because a platform supports any subset of them, and one
column could not express that:

| Axis | What it is | How it is wired |
| --- | --- | --- |
| **skills** | a directory of `SKILL.md` subdirectories | symlink per skill, by reference (§11.4.228(B)(2)) |
| **mcp** | the platform's own MCP server config file | `agent_ext_mcp_config.py` merges ONE entry, preserving every other server and comment; `json` / `jsonc` / `toml` per platform |
| **instructions** | the Markdown file the agent reads as standing instructions | one marked block (`<!-- helix-agent-extensions:begin/end -->`), replaced on a re-run, identical for every platform because several agents share `AGENTS.md` |

Plus one DELEGATED axis: where a platform ships its own plugin command
(`claude plugin`, `kimi`-style plugin trees, `codex plugin add`, `kilo plugin`,
`opencode plugin`, `gemini extensions`), the installer reports `delegated` and
never reimplements it (§11.4.177).

Measured on the build host, `--scope user --non-interactive` (first run, then a
second run proving the no-op):

```text
run 1: detected=8 installed=77 already=16 relinked=0 unsupported=13 failed=0 delegated=5
run 2: detected=8 installed=0  already=93 relinked=0 unsupported=13 failed=0 delegated=5
```

The 13 `unsupported` rows in user scope are exactly the honest gap: gemini's
skills axis is UNPROBED (binary absent), so its 13 skill links are reported
`unsupported` while its MCP and instruction axes are wired.

Fixture evidence (§11.4.289 live-class, temp home + temp project; the real
`~/.pi`, `~/.claude`, `~/.config` were never touched):
`tests/extensions/test_install_agent_extensions.sh` — **18/18** assertions
(detection, dry-run writes nothing, install, byte-stable idempotent second run,
`--off`, three unsupported classes, failed-write reported as failed, user scope,
conflict refusal, no-TTY exit 2, `--json`, BLIND exit 4, MCP axis in all three
syntaxes, the read-only wrapper contract, one block per instruction file, MCP
idempotency, axis selection, sibling preservation, the honest gemini gap),
run 3x with identical results (§11.4.50 determinism);
`tests/extensions/test_install_agent_extensions_mutation.sh` — **5/5** paired
§1.1 mutants killed BY THE CASE THAT TARGETS THEM (idempotency → T4, unverified
success → T7, dead `--off` → T5, MCP-merge-never-idempotent → T15,
wrapper-writes → T13).

Honest gaps of the seam itself: no `--remove` mode (un-wiring is a manual `rm`
of a symlink), and no platform runtime-LOAD probe — so no cell below claims
SUPPORTED for a skill, which is why every wired skills cell is CONFIG-ONLY.
`--status` reports presence only (binary on PATH, index/scope/tree present,
wired axes read back from the filesystem); it NAMES the real verifiers
(`scripts/lumen/lumen_verify.sh`, `scripts/extensions/probe_bridge_layers.sh`)
rather than impersonating them.

## Host extension inventory and management class (CON-657, measured 2026-12-05)

The catalogue above covers what this REPOSITORY ships. This section covers what is
INSTALLED ON THE HOST, because a shipped extension nobody wired and an installed
extension nobody declared are the same blindness from opposite directions. The
declarations live in `scripts/agent_extensions/host_pi_extensions.tsv` (extension
directory), `host_pi_packages.tsv` (registered packages) and `capabilities.tsv`
(capability x platform reachability); the gate is
`scripts/gates/cm_agent_extension_surface_complete.sh`.

### Every entry of `~/.pi/agent/extensions/` (4 measured)

| Entry | Shape on disk | Management class | Owner | Why this class |
| --- | --- | --- | --- | --- |
| `pi-constitution.ts` | symlink -> `plugins/pi-constitution/pi-constitution.ts` | `managed-symlink` | this repository | registry row `pi-constitution`; the installer owns it and must keep it a link |
| `pi-jev-gate.ts` | symlink -> `plugins/pi-jev-gate/pi-jev-gate.ts` | `managed-symlink` | this repository | registry row `pi-jev-gate` |
| `rtk.ts` | regular file, 0600 | `external-file` | the `rtk` CLI | written and regenerated by `rtk init --agent pi` (the binary embeds `rtk.ts` and `PI_CODING_AGENT_DIR`); a REAL Pi extension, not ours to link or overwrite |
| `pi-model-customize.json` | regular file, 0664 | `external-config-data` | `npm:pi-model-customize` | 141 bytes of operator model overrides read by that registered package; not an extension module |

An entry in that directory with NO declaration is a FAIL. That is the operator's
invariant and it is the gate's first rule.

### Registered Pi packages (31 measured)

All 31 `packages` entries of `~/.pi/agent/settings.json` are declared, each with an
owner and a reason. Two of them implement ONE capability, which is where the
duplicate rule bites:

| Package | Capability | Role | Removal ticket |
| --- | --- | --- | --- |
| `npm:pi-subagents` 0.90.0 | `delegation` | `authoritative` | — |
| `npm:@tintinweb/pi-subagents` 0.26.3 | `delegation` | `superseded-by:npm:pi-subagents` | CON-657 |

Decision record: `pi-subagents` is authoritative because it is the family this
repository's own harness is written against (`tests/pi-constitution/lib.sh` filters
its `[pi-subagents]` tag; the dispatch guidance names its tools) and its surface is
the broader one. The gate reports **PENDING (exit 5, never PASS)** while both are
loaded, with the removal command. Capability is `-` for the other 29 packages:
NOT ASSESSED, never "provides nothing" — guessing them would fabricate findings.

### Capability x platform reachability (SC-07 corrected by measurement)

| Capability | Pi | Claude Code | opencode | Gemini | Qwen |
| --- | --- | --- | --- | --- | --- |
| Lumen | REACHABLE (`mcp.json` + `npm:pi-mcp-adapter`; live `mcp__ory_lumen`) | UNREACHABLE | UNREACHABLE | UNREACHABLE | UNREACHABLE |
| CodeGraph | REACHABLE (`npm:@henryqw/pi-codegraph`) | REACHABLE | UNREACHABLE | REACHABLE | UNREACHABLE |
| Jev | REACHABLE (managed extension) | REACHABLE | REACHABLE | UNREACHABLE | UNREACHABLE |

Two corrections to audit SC-07, both from reading the config each platform actually
loads: (1) **Pi reaches all three**, so "no single platform can reach all three" is
refuted for Pi; (2) `-builtin:mcp` disables the BUILTIN mcp extension, not MCP
reachability — `npm:pi-mcp-adapter` is registered and is the active loader. The
residual gap is distribution, and every UNREACHABLE cell is printed as a `GAP` line
on every gate run rather than left implicit (§11.4.280).

### Dispositions of the three audit findings in scope

| Id | Disposition |
| --- | --- |
| SC-07 | Matrix is now DATA with a machine-checkable mechanism per REACHABLE cell; Pi corrected to reach all three; the four residual gaps are enumerated `GAP` lines and the apply commands are in the manual. Adding the missing mechanisms is an operator action (live config), not a repository change. |
| SC-08 | FIXED: `record()` now increments `N_RELINKED` and no longer folds a relink into `N_INSTALLED`; the five counters are disjoint. `tests/extensions/test_relinked_counter.sh` (15 assertions) proves the counter moves on a forced relink and returns to 0 on a no-op; its paired mutation restores the pre-fix mapping and is killed by the counter's own case. |
| SC-11 | DECIDED + RECORDED (see above). Removal is an operator action; the gate refuses to report a clean surface until it happens. |
| SC-13 | REPORTED, not touched: `~/.config/opencode/service.json` holds a plaintext password, mode 0600, outside any repository; no git exposure found. Recommendation: move the value to a variable read by name (§11.4.10) and rotate it if it ever left the host. The value is deliberately not reproduced. |

## The HOOKS axis — PreToolUse guard registration (§11.4.287, added 2026-12-05)

The fourth axis, and the one that closes a MEASURED defect: six PreToolUse guards
were shipped in `scripts/hooks/` and **registered nowhere**, so a real consumer
(`/mnt/DATA1TB/projects/llm_catalog`) had no `.claude/settings.json` at all and
`rm -rf "$HOME"` — the command §11.4.287's forensic anchor records as destroying
a home directory — was unguarded there. §11.4.287 states the failure itself:
*"The hook is shipped, not registered: it protects nothing until the operator
registers it."*

Two DATA files, like the other axes:

| File | Declares |
| --- | --- |
| `scripts/agent_extensions/hooks.tsv` | per platform: the hook MECHANISM and a verification verdict — `SUPPORTED` (verified here, invocation path exercised by tests), `UNVERIFIED` (vendor-documented, never exercised here → **not wired**), `UNSUPPORTED` (no settings-hook mechanism; the row says what the platform has instead) |
| `scripts/agent_extensions/guard_hooks.tsv` | per guard: script, interpreter, matcher, default on/off, and the **probe the registered command must refuse** |

Measured per-platform verdicts (2026-12-05):

| Platform | Mechanism | Verdict |
| --- | --- | --- |
| Claude Code | `hooks.PreToolUse` in `.claude/settings.json` | SUPPORTED |
| Pi | TypeScript extension (`pi.on("tool_call")`) | UNSUPPORTED — no settings key exists |
| OpenCode / Kilo | JS plugin (`tool.execute.before`) | UNSUPPORTED — a module, not a hook entry |
| Gemini / Qwen | `BeforeTool` in settings | UNVERIFIED — documented, never exercised here; not wired |
| Codex / Crush / Aider / Cursor | none | UNSUPPORTED |

Registered by default: `guard-destructive-paths.py` (matcher
`Bash|Write|Edit|MultiEdit`, probe `rm -rf "$HOME"`) and
`guard-forbidden-commands.sh` (matcher `Bash`, probe `git push --force origin
main`). The four registry-dependent guards are declared but carry no probe, so
`--guards all` still refuses them: a guard whose refusal cannot be observed is
config that looks like protection and provides none.

**Registration is verified, not asserted.** After the merge the installer runs the
registered command as the platform would (payload on stdin, `CLAUDE_PROJECT_DIR`
set), requires exit 2 **with the guard's own reason**, then requires a benign
command to exit 0 (§11.4.201(1)). A bare exit 2 is rejected because
`python3: can't open file` also exits 2. Merge tool:
`scripts/agent_extensions/agent_ext_hooks_config.py` (keyed by marker, idempotent,
preserves and re-verifies every foreign hook).

Evidence: `tests/extensions/test_guard_hooks_registration.sh` (40 assertions:
created → blocked probe with reason → benign allowed → byte-identical re-run →
operator merge preserved → invalid JSON refused → rollback) and
`tests/extensions/test_guard_hooks_registration_mutation.sh` (7 mutants, 7
killed). Guide: [guard-hook registration](../guides/guard_hook_registration.md).

## Per-platform compatibility matrix

| Extension | Claude Code | OpenCode | Gemini CLI | Qwen Code | Kimi | pi |
| --- | --- | --- | --- | --- | --- | --- |
| action-prefix-system | CONFIG-ONLY | CONFIG-ONLY | UNTESTED | UNTESTED | UNTESTED | CONFIG-ONLY |
| constitution | CONFIG-ONLY | CONFIG-ONLY | UNTESTED | UNTESTED | UNTESTED | CONFIG-ONLY |
| jev-decision-layer | SUPPORTED | CONFIG-ONLY | UNTESTED | UNTESTED | CONFIG-ONLY | CONFIG-ONLY |
| label-sync | CONFIG-ONLY | CONFIG-ONLY | UNTESTED | UNTESTED | UNTESTED | CONFIG-ONLY |
| media-validator | CONFIG-ONLY | CONFIG-ONLY | UNTESTED | UNTESTED | UNTESTED | CONFIG-ONLY |
| multitrack | CONFIG-ONLY | CONFIG-ONLY | UNTESTED | UNTESTED | UNTESTED | CONFIG-ONLY |
| reporting-workable-items | CONFIG-ONLY | CONFIG-ONLY | UNTESTED | UNTESTED | UNTESTED | CONFIG-ONLY |
| scheduled-work-queue | CONFIG-ONLY | CONFIG-ONLY | UNTESTED | UNTESTED | UNTESTED | CONFIG-ONLY |
| session-sync | CONFIG-ONLY | CONFIG-ONLY | UNTESTED | UNTESTED | UNTESTED | CONFIG-ONLY |
| skill-catalog | CONFIG-ONLY | CONFIG-ONLY | UNTESTED | UNTESTED | UNTESTED | CONFIG-ONLY |
| workable-item-lifecycle | CONFIG-ONLY | CONFIG-ONLY | UNTESTED | UNTESTED | UNTESTED | CONFIG-ONLY |
| helix (plugin) | CONFIG-ONLY | UNTESTED | CONFIG-ONLY | CONFIG-ONLY | UNTESTED | UNTESTED |
| pi-constitution | UNSUPPORTED | UNSUPPORTED | UNSUPPORTED | UNSUPPORTED | UNSUPPORTED | CONFIG-ONLY |
| pi-context-pruner | UNSUPPORTED | UNSUPPORTED | UNSUPPORTED | UNSUPPORTED | UNSUPPORTED | CONFIG-ONLY |
| label-sync (MCP) | UNTESTED | UNTESTED | UNTESTED | UNTESTED | UNTESTED | UNTESTED |
| media-validator (MCP) | UNTESTED | UNTESTED | UNTESTED | UNTESTED | UNTESTED | UNTESTED |
| scheduled-work (MCP) | UNTESTED | UNTESTED | UNTESTED | UNTESTED | UNTESTED | UNTESTED |
| jev-decisions (MCP template) | SUPPORTED | CONFIG-ONLY | UNTESTED | UNTESTED | CONFIG-ONLY | CONFIG-ONLY |
| action-prefix hook | SUPPORTED | UNTESTED | UNTESTED | UNTESTED | UNTESTED | UNTESTED |
| guard hooks (branch, destructive-paths, forbidden-commands, track-label, work-track-binding, evidence-store-write) | SUPPORTED | UNTESTED | UNTESTED | UNTESTED | UNTESTED | UNTESTED |
| label-sync hooks | SUPPORTED | UNTESTED | UNTESTED | UNTESTED | UNTESTED | UNTESTED |
| label-sync adapters | UNTESTED | CONFIG-ONLY | CONFIG-ONLY | CONFIG-ONLY | CONFIG-ONLY | UNTESTED |
| jev decision layer scripts | SUPPORTED | CONFIG-ONLY | UNTESTED | UNTESTED | CONFIG-ONLY | CONFIG-ONLY |
| constitution_ext engine | UNTESTED | UNTESTED | UNTESTED | UNTESTED | UNTESTED | UNTESTED |
| LSP servers | UNTESTED | UNTESTED | UNTESTED | UNTESTED | UNTESTED | UNTESTED |

Evidence behind the non-UNTESTED cells:

- **Skills, re-graded CONFIG-ONLY on Claude Code, OpenCode and pi (revision 3, 2026-12-04).** Revision 2 called the Claude Code cells SUPPORTED on the strength of installer code plus a test file. §11.4.228(A)(1) defines SUPPORTED as "verified working with a recorded per-platform liveness probe", which does not exist for any platform, so the cells are downgraded, not re-worded. What IS now measured: `scripts/agent_extensions/install_agent_extensions.sh` links each skill from `skills/<name>` into `<project>/.claude/skills/`, `<project>/.opencode/skills/` and `<project>/.pi/skills/` (or the user-scope equivalents under `~/.claude/skills`, `~/.opencode/skills`, `~/.pi/agent/skills`) as SYMLINKS, and re-reads each link after the write: it must still be a symlink, must point at the canonical source, must resolve, and must still carry `SKILL.md`. Evidence: the dry-run SUMMARY above, and 12/12 assertions in `tests/extensions/test_install_agent_extensions.sh` (which includes the idempotent second run and the failed-write case) plus 3/3 killed mutants. **Still absent: a platform load probe** — the agent has never been observed loading a linked skill here, which is exactly why these cells are CONFIG-ONLY.
- **Gemini CLI / Qwen Code / Kimi skill cells — CORRECTED 2026-12-05.** The previous revision stated that "no skills directory was found in `~/.gemini`, `~/.qwen` or `~/.kimi-code`". That was measured by looking only for that one directory name and is WRONG for two of the three: the Kimi binary carries `.kimi-code/skills` AND `.agents/skills`, and **`qwen skills list` was RUN on this host and resolved all 954 skills from `~/.agents/skills`** — the cross-agent Agent Skills location that pi's own `docs/skills.md` ("Add it to Pi") also names. So Qwen Code and Kimi are CONFIG-ONLY on wired `.agents/skills` links, not UNTESTED, and the installer stopped reporting them unwireable. Gemini stays `UNSUPPORTED` on the skills axis alone, honestly: its binary is ABSENT on this host, so no probe of its skills loader was possible, while its MCP (`settings.json` `mcpServers`) and instruction (`GEMINI.md`) axes ARE wired.
- helix plugin: Claude Code via the `claude plugin` CLI path in `scripts/install_cli_agent_plugins.sh` (marketplace add + install; `claude` 2.1.334 exposes the subcommands); Gemini and Qwen get generated TOML shims (`actions/generated/gemini`, `actions/generated/qwen`), which `skills/constitution/EXTENSION_SOURCE.yaml` itself records as "liveness UNTESTED". Load unprobed on every platform, hence CONFIG-ONLY. This seam is deliberately NOT duplicated by the new installer (§11.4.177).
- pi-constitution: pi CONFIG-ONLY — the installer now creates `.pi/extensions/pi-constitution.ts` (project) or `~/.pi/agent/extensions/pi-constitution.ts` (user) as a symlink and verifies it keeps the `.ts` suffix Pi discovers (pi 1.7.0 `docs/extensions.md`: `*.ts`/`*.js` or a directory with `index.ts`). The extension itself previously loaded under Pi when hand-placed and `pi-constitution-doctor` returns a healthy audit; the INSTALLER-created link has not been observed loading. The other five columns are UNSUPPORTED, not UNTESTED, because `pi-constitution.ts` imports `@earendil-works/pi-coding-agent` (`ExtensionAPI`, `isToolCallEventType`) — a structural impossibility outside Pi (§11.4.112).
- Jev: `skills/jev-decision-layer/register.sh` header lists claude, kimi, opencode and pi as installed targets (opencode and pi with a coverage-gap note / documented fallback), so those are CONFIG-ONLY; the test file `tests/jev/test_mcp_register_hardening.sh` references kimi and opencode. Its `SUPPORTED` cell for Claude Code predates this revision and rests on the weaker basis described above — recorded here as an unresolved inconsistency with §11.4.228(A)(1), not silently corrected (I did not measure it).
- label-sync adapters: adapter files exist for kimi, opencode, gemini, qwen; `install_label_sync.sh` states opencode/gemini/qwen hooks are UNSUPPORTED by that installer (hooks), the adapters are a separate path, so CONFIG-ONLY.
- MCP servers: no platform registration code was traced for the three first-party MCP JSON files, so every cell is UNTESTED.

Notes: Codex CLI receives generated prompts (`codex:prompts:md` in the installer) - CONFIG-ONLY, not a requested column. **CORRECTED 2026-12-05:** the previous sentence claimed "the new installer deliberately wires nothing into Codex because no skills directory exists there" — the Codex binary carries `$CODEX_HOME/skills` and `.agents/skills`, and the host already has a live `[mcp_servers.codegraph]` in `~/.codex/config.toml`, so Codex is now wired on all three axes (skills → `.agents/skills` / `~/.codex/skills`, MCP → `config.toml` TOML table, instructions → `AGENTS.md`). `/constitution` is wired only for claude, gemini, qwen and codex; opencode, kimi and pi are not wired (README, extensions line). Writing a new platform's wiring is DATA: one row in `scripts/agent_extensions/platforms.tsv` (§11.4.35).

## The CodeGraph / Lumen / SpecKit stack, per platform (measured 2026-12-05)

This is the matrix for the stack the operator named: **CodeGraph** (structural
index), **Lumen** (semantic index), **SpecKit + the Superpowers bridge**, and the
standing instruction that points agents at the two indexes. Every cell is what the
wiring seam actually wrote and re-read, or the reason it could not.

| Platform | CodeGraph MCP entry | MCP config (its own syntax) | Instruction block | Plugin seam | Lumen reach | SpecKit/bridge |
| --- | --- | --- | --- | --- | --- | --- |
| pi | WIRED (user `~/.pi/agent/mcp.json`, project `.pi/mcp.json`) | `json` `mcpServers` | `AGENTS.md` | `pi install` (delegated) | `lumen` CLI + own MCP | via `specify` CLI; bridge installer |
| claude | WIRED (project `.mcp.json`) | `json` `mcpServers` | `CLAUDE.md` | `claude plugin` (delegated) | CLI + own MCP | via `specify` CLI; bridge installer |
| opencode | WIRED (project `opencode.json`, user `~/.config/opencode/opencode.json`) | `jsonc` `mcp` | `AGENTS.md` | `opencode plugin` (delegated) | CLI | via `specify` CLI |
| kilo | WIRED (user `~/.config/kilo/kilo.jsonc`) | `jsonc` `mcp` | `AGENTS.md` | `kilo plugin` (delegated) | CLI | via `specify` CLI |
| kimi | WIRED (user `~/.kimi-code/config.toml`) | `toml` `[mcp_servers.*]` | `AGENTS.md` | plugin tree + `installed.json` (delegated) | CLI | via `specify` CLI |
| codex | WIRED (user `~/.codex/config.toml`) | `toml` `[mcp_servers.*]` | `AGENTS.md` | `codex plugin add` (delegated) | CLI | via `specify` CLI |
| qwen | WIRED (user `~/.qwen/settings.json`) | `json` `mcpServers` | `AGENTS.md` | n/a (skills via `qwen skills link`) | CLI | via `specify` CLI |
| gemini | WIRED (user `~/.gemini/settings.json`) | `json` `mcpServers` | `GEMINI.md` | `gemini extensions` (delegated) | CLI | via `specify` CLI |

How each mechanism was VERIFIED (the tool's own output, never a sibling's layout):

| Platform | Evidence for the MCP + instruction axes |
| --- | --- |
| pi | `docs/mcp.md`: "Pi reads user-level servers from `~/.pi/agent/mcp.json` and project servers from `.pi/mcp.json`" |
| claude | `claude mcp` + `claude plugin` subcommands; project `.mcp.json` is the documented project file. **User scope is DELIBERATELY DELEGATED**: `~/.claude.json` is Claude's whole state file, so re-serialising it through a JSON merge would reformat 100 KB+ of operator state → use `claude mcp add --scope user` |
| opencode | `opencode mcp` + `opencode plugin`; a live `opencode.json` carrying an `mcp` object and a `plugin` array |
| kilo | `kilo mcp add|list` + `kilo plugin`; the CLI reports `process_role=opencode` (OpenCode-derived); live `kilo.jsonc` with the `app.kilo.ai` schema |
| kimi | a LIVE `[mcp_servers.jev]` table already in `~/.kimi-code/config.toml`; `kimi mcp` is NOT a subcommand ("unknown command 'mcp'") — the TOML table is the only MCP seam |
| codex | `codex mcp` ("Manage external MCP servers") + `codex plugin` add/list/marketplace/remove; a LIVE `[mcp_servers.codegraph]` in `~/.codex/config.toml` |
| qwen | `qwen mcp` + `qwen skills list`; a live `~/.qwen/settings.json` with the `mcp` object |
| gemini | a live `~/.gemini/settings.json` already carrying a `codegraph` `mcpServers` entry, and `~/.gemini/GEMINI.md`. Binary ABSENT → the skills axis stays UNPROBED and is reported `unsupported` |

The MCP entry NEVER launches `codegraph serve --mcp` raw. It launches
`scripts/codegraph/codegraph_mcp_serve.sh`, which always passes `--no-watch`
(otherwise the server's file watcher auto-syncs = WRITES the index, colliding
with `codegraph_safe.sh`; the 2026-09-25 incident cost ~85 minutes of index work
to "database is locked") and `--no-telemetry`. The write path stays exactly one
seam: `scripts/codegraph/codegraph_safe.sh` (§11.4.80(5)). The read-only flag set
is asserted by test T13 and by the paired mutant M5.

Lumen's index is NOT per project: it is per `XDG_DATA_HOME`
(`~/.local/share/lumen`, 11 GB on this host). `--status` reports its presence and
`.lumenignore` scope, and names `scripts/lumen/lumen_verify.sh` as the real
verifier (a live golden-query recall run, not a file-existence claim).

SpecKit: `specify` is on PATH; the installer does NOT run `specify init` (that
would clobber an existing `.specify/` tree — `install_speckit_superpowers_bridge.sh`
explicitly refuses to). `.specify/` + the bridge extension are per project, so
`--status` reports them per project root and names
`scripts/extensions/probe_bridge_layers.sh` / `validate_bridge.sh` as the verifiers.

## Evaluated third-party Pi extensions (CON-649, measured 2026-12-04)

Four Pi extensions proposed for this stack were evaluated against the npm registry
and their published tarballs. **None was adopted.** Each verdict below cites what
was measured, so a later reader can re-run it rather than trust this prose.

| Candidate | Version | Licence | Declared Pi peer | Verdict | Evidence |
| --- | --- | --- | --- | --- | --- |
| `pi-cache-keeper` | 0.12.4 | MIT | `@earendil-works/pi-coding-agent >=1.8.0` | **REJECT — incompatible** | Its own peer range excludes the host: pi 1.7.0 is installed (`pi --version`; `@earendil-works/pi-coding-agent/package.json` reports 1.7.0). It also requires `node >=22.19.0`. Actively maintained (npm `time.modified` 2026-12-04) — the rejection is version compatibility, not abandonment. |
| `@complexthings/pi-dynamic-context-pruning` | 1.0.7 | **none declared** | `@mariozechner/pi-coding-agent: *` | **REJECT — targets a pre-1.0 Pi** | Peer-deps name the OLD package scope: `@mariozechner/pi-coding-agent` resolves to 0.73.1, a pre-1.0 line, while the host ships `@earendil-works/*` 1.7.0. No `license` field published. Last publish 2026-04-14 (~8 months stale against 2026-12 peers). |
| `@adeildo/pi-compact` | 7.3.0 | MIT (LICENSE in tarball) | `@earendil-works/pi-coding-agent: *` | **COMPATIBLE — capability reimplemented in-house** | Peer range is a wildcard, so 1.7.0 satisfies it; maintained (2026-12-04); 36 KB, 6 source files. Not installed: see the two reasons below. |
| `herdr-link` | 0.9.0 | MIT | `@earendil-works/pi-coding-agent: *` | **DEFERRED — out of scope / overlaps an existing seam** | Compatible and maintained (2026-11-29), but it is a 382 KB cross-agent session gateway ("OpenCode native adapter + shared stdio MCP server") that requires a running Herdr and duplicates the multitrack ruler this repository already owns (§11.4.187 / §11.4.177 extend-don't-reimplement). Adopting it is a separate decision, not part of a context-usability change. |

**Why the compatible one is still not installed as a package.** Two independent reasons,
both structural:

1. **The installer wires by SYMLINK from this repository, never from the network.**
   `install_agent_extensions.sh` resolves each extension's canonical source inside the
   checkout and creates a symlink; its documented side-effect contract is "never copies,
   never edits a config file, never touches the network". An npm package cannot be wired
   through that seam without adding a package-manager and network path to an installer
   that deliberately has neither.
2. **A pinned, reviewed, tested copy is worth more here than an opaque dependency**
   (§11.4.289 evidence class, §11.4.228). The valuable part of `@adeildo/pi-compact`
   is small and deterministic — hide old tool output past a threshold, keep recent turns
   and errors, leave a re-runnable stub — and the risky part (small-model
   summarisation) is exactly the part this repository does not want in a governance
   runtime.

So the capability was implemented as `plugins/pi-context-pruner/`: version-controlled,
wired by the same symlink seam, covered by 14 executed assertions plus 4 killed §1.1
mutants, and deliberately **without** any LLM call, network access or transcript
mutation. It uses Pi's documented `context` hook, whose contract is "modify messages
non-destructively", so the on-disk transcript is never rewritten.

Honest boundary (§11.4.6): the reimplementation covers the deterministic subset only. It
does **not** summarise, does **not** compact, and therefore makes no claim to the
"about a third" cost reduction `@adeildo/pi-compact` reports from its own session corpus.
Its measured property is narrower and testable: old tool output beyond a measured token
threshold is replaced by one line, and no error, no recent turn and no user or assistant
message is ever touched.

## Liveness evidence

The liveness column of the catalogue names the test file or command per extension. For
this revision the two agent-extensions installer suites WERE executed (12/12 assertions,
3/3 mutants killed, on the build host, against a `mktemp -d` fixture home and project);
every other suite named above was NOT executed while writing this document. A cell of
`none` means no test referencing the extension was found.

What "executed" does and does not cover here (§11.4.6): the installer suites prove the
WIRING (the link is created, resolves to the canonical source, survives a second run
unchanged, and a failed write is reported as failed). They do not prove that any agent
LOADED a linked extension: no agent was launched against the fixture, so no cell in the
matrix is SUPPORTED.

## Unconfirmed

- UNCONFIRMED: that any listed test OTHER than the two agent-extensions installer suites currently passes (they were not run here).
- UNCONFIRMED: whether Gemini/Qwen/Codex/OpenCode/Kimi/pi LOAD the generated shims, configs or linked skills/extension at runtime. No platform load probe exists yet — this is the §11.4.228(C)(3) obligation still owed, and the reason every wired cell is CONFIG-ONLY rather than SUPPORTED.
- UNCONFIRMED: registration of the first-party MCP servers on any platform (no installer traced).
- UNCONFIRMED: LSP - none found; absence from this tree is not proof none is planned.
- UNCONFIRMED: the `SUPPORTED` cells this revision did NOT re-measure (jev-decision-layer on Claude Code, jev-decisions MCP template, action-prefix hook, guard hooks, label-sync hooks, jev decision layer scripts). They rest on revision 2's weaker basis and are recorded above as an open inconsistency with §11.4.228(A)(1), not as verified.
- The `scripts/constitution_ext` engine is experimental and dormant per `docs/guides/extensions_guide.md`; the bundled `extensions/` directory does not exist in this tree. The NEW wiring seam is `scripts/agent_extensions/`, which is a different, independent mechanism (symlink reachability) and does not depend on that engine.
- Not implemented in the wiring seam: a `--remove` mode (un-wiring is a manual `rm` of a symlink); see `scripts/agent_extensions/README.md` honest gaps.
