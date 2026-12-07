# Extension inventory — what is installed, what the Constitution declares, and the gap between them

**Revision:** 1
**Last modified:** 2026-12-07T14:27:26Z
**Status summary:** Inventory complete, read-only. VERDICT: **"ALL extensions work out of the box through Constitution flows" is FALSE today** — 28 recorded gaps across 83 inventory rows. Nothing was installed, removed or reconfigured by this audit; the only writes are this file and its `.tsv` twin.

| Field | Value |
| --- | --- |
| Scope | Pi (`~/.pi`), plus every other coding agent the canon names (§11.4.228 matrix) |
| Host | This build host, measured live 2026-12-07 |
| Authority | §11.4.304 (declared Pi package set), §11.4.228 (per-platform compatibility), §11.4.280 (per-agent installation), §11.4.35 (consumer DATA), §11.4.6 (no guessing) |
| Machine-readable twin | `docs/multi_subscription/EXTENSION_INVENTORY.tsv` (83 rows: `name / kind / installed / declared / gap`) |

---

## 1. The answer first (§11.4.6 — no hedging)

The operator requirement is:

> All extensions we have and we will have in Pi agent (and other mainstream coding agents we support — ALL OF THEM) MUST work out of the box and be fully installed and configured through the Constitution flows and processes.

**That is FALSE on this host right now.** The numbers that make it false:

| Claim | Reality | Evidence |
| --- | --- | --- |
| "Every declared Pi package is installed" | **TRUE for the one group that is actually enforced** — `pi_required_packages.tsv` declares 1 required group (2 rows), gate `CM-PI-REQUIRED-EXTENSIONS-PRESENT` = `VERDICT:PASS`. **FALSE as a general statement** — 3 packages sit installed-but-inactive, 2 of them declared nowhere | gate run, §3 |
| "Every installed Pi extension is declared" | **FALSE** — 2 installed packages appear in no declaration (`lumen-pi-extension`, `@juicesharp/rpiv-todo`); 1 declaration says *registered* for a package that is *not* registered (`@tintinweb/pi-subagents`) | §4 |
| "Every declared extension is installed" | **FALSE** — `pi-context-pruner` is declared `pi:CONFIG-ONLY` in `extensions.tsv` and exists at neither Pi scope; 1 of 14 registry extensions missing | §4 |
| "Support for ALL mainstream agents" | **FALSE** — the canon names **11** platforms; only **8** have an install path, and of those 8 only **3** have the Constitution's 11 skills wired. `cursor`, `crush`, `aider` have **no install path at all** | §5 |
| "Extensions work out of the box" | **FALSE** — 6 PreToolUse guards declared, 1 registered; 8 of 15 capability cells `UNREACHABLE`; 5 platforms have an install path but nothing wired | §6 |

**Aggregate: 28 gaps / 83 inventory rows; 55 rows clean.**

---

## 2. Method (so the numbers are re-derivable)

All measurements are read-only and re-runnable:

| What | How |
| --- | --- |
| Installed Pi packages | `~/.pi/agent/settings.json` → `packages` (32 entries); `~/.pi/agent/npm/package.json` → `dependencies` (34); `~/.pi/agent/npm/node_modules` (268 top-level entries → 281 packages) |
| Pi package identity | each candidate's own `package.json`: a `pi` field, or keywords `pi-package` / `pi-extension` (35 packages), plus `free-pi-cli` (a provider CLI) and the path-installed `fcm-pi` |
| Pi extension directory | `~/.pi/agent/extensions` (4 entries) and project `.pi/extensions` (2 entries), classified against `host_pi_extensions.tsv` |
| Declared set | `scripts/agent_extensions/{pi_required_packages,host_pi_packages,extensions,capabilities,platforms,hooks,guard_hooks}.tsv`, read in full |
| Cross-platform wiring | per-platform skills dirs on disk (`~/.pi/agent/skills`, `~/.claude/skills`, `~/.opencode/skills`, `~/.codex/skills`, `~/.kimi-code/skills`, `~/.qwen/skills`, `~/.gemini/skills`, `~/.kilo/skills`, `~/.agents/skills`) |
| Gate verdicts | `scripts/gates/cm_pi_required_extensions_present.sh` → `VERDICT:PASS`, exit 0; `scripts/gates/cm_agent_extension_surface_complete.sh` → `VERDICT:PENDING`, exit 5 |

---

## 3. Q1 — What is ACTUALLY installed for Pi

### 3.1 Node modules, counted

`~/.pi/agent/npm/node_modules` contains **268 top-level entries** — 247 plain directories plus **21 `@scope/` directories holding 34 scoped packages** — i.e. **281 packages** on disk.

Of those 281:

| Class | Count | Note |
| --- | --- | --- |
| **Pi packages** (agent-loadable: `pi` field / `pi-*` keywords / provider CLI) | **36** | + the path-installed `fcm-pi` = **37 Pi packages physically present** |
| Ordinary npm libraries (transitive: `express`, `zod`, `undici`, …) | **245** | out of inventory scope — no Pi surface |

Plus `fcm-pi` 0.2.0, installed from a filesystem path (`/mnt/DATA7TB/repos/free-coding-models/packages/fcm-pi`), not from the registry.

### 3.2 The 37 Pi packages, classified

| Kind | Count | Packages |
| --- | --- | --- |
| **extension** (agent behaviour) | **27** | `@dumbmice/pi-todo-loop`, `@henryqw/pi-auto-compact`, `@henryqw/pi-codegraph`, `@henryqw/pi-task-models`, `@juicesharp/rpiv-ask-user-question`, `@juicesharp/rpiv-todo`, `@latent-variable/pi-auto-continue`, `@narumitw/pi-auto-thinking`, `@narumitw/pi-goal`, `@pi-plugins/no-spinner`, `@tintinweb/pi-subagents`, `@tmustier/pi-ralph-wiggum`, `@vigolium/piolium`, `lumen-pi-extension`, `pi-agent-extensions`, `pi-better-sandbox`, `pi-compaction-control`, `pi-error-retry`, `pi-lens`, `pi-long-task`, `pi-loop-mode`, `pi-mcp-adapter`, `pi-model-customize`, `pi-static-working-indicator`, `pi-subagents`, `pi-web-access`, `pi-work-all-day` |
| **provider** (model/provider connector) | **6** | `fcm-pi`, `free-pi-cli`, `pi-free`, `pi-lmstudio`, `pi-opencode-free`, `pi-zero` |
| **tooling** (support: config store, TUI kit, skills bootstrap, context saver) | **4** | `@henryqw/pi-config-store`, `@narumitw/pi-tui-kit`, `@tsubus/pi-superpowers`, `context-mode` |

### 3.3 Active vs merely present

| Surface | Count | Detail |
| --- | --- | --- |
| **Active** — registered in `settings.json` `packages`, i.e. loaded by the pi CLI | **32** | 31 npm entries + the `fcm-pi` path entry |
| **Installed but NOT registered** (npm dependency, removed from `packages`) | **3** | `@tintinweb/pi-subagents` 0.26.3, `lumen-pi-extension` 0.3.0, `@juicesharp/rpiv-todo` 2.16.0 |
| **Transitive support libraries** (pulled in by other extensions) | **2** | `@henryqw/pi-config-store` 4.2.0, `@narumitw/pi-tui-kit` 0.75.0 |

### 3.4 The other Pi surface — the extension directory

`~/.pi/agent/extensions` carries **4 entries**, all four declared in `host_pi_extensions.tsv`:

| Entry | Class | Resolves to |
| --- | --- | --- |
| `pi-constitution.ts` | managed-symlink | `plugins/pi-constitution/pi-constitution.ts` |
| `pi-jev-gate.ts` | managed-symlink | `plugins/pi-jev-gate/pi-jev-gate.ts` |
| `rtk.ts` | external-file | the `rtk` CLI's own module (never ours) |
| `pi-model-customize.json` | external-config-data | operator model overrides for `npm:pi-model-customize` |

Project scope `.pi/extensions` carries **2** entries — the two managed symlinks. `pi-context-pruner.ts` is **absent from both**.

---

## 4. Q2 — What the Constitution DECLARES must be installed

Read in full; nothing skipped.

| Declaration file | Rows | What it mandates |
| --- | --- | --- |
| `scripts/agent_extensions/pi_required_packages.tsv` | **2** (1 requirement group) | `npm:@pi-plugins/no-spinner` = **required** (`working-indicator`, defect `pi-spinner-cpu`); `npm:pi-static-working-indicator` = **alternate**, never independently required. §11.4.304 |
| `scripts/agent_extensions/host_pi_packages.tsv` | **34** | the whole declared Pi `packages` surface + management class + duplicate rule (authoritative vs `superseded-by`) |
| `scripts/agent_extensions/extensions.tsv` | **14** | per-extension compatibility: **11 skills** (`action-prefix-system`, `constitution`, `jev-decision-layer`, `label-sync`, `media-validator`, `multitrack`, `reporting-workable-items`, `scheduled-work-queue`, `session-sync`, `skill-catalog`, `workable-item-lifecycle`) + **3 pi-extensions** (`pi-constitution`, `pi-jev-gate`, `pi-context-pruner`), each declared per platform from `{SUPPORTED, UNTESTED, UNSUPPORTED, CONFIG-ONLY}` |
| `scripts/agent_extensions/guard_hooks.tsv` | **6** guards | 2 `default=on` (`destructive-paths`, `forbidden-commands`), 4 opt-in with **no probe** (`work-track-binding`, `branch-consistency`, `evidence-store-write`, `track-branch-label`) |
| `scripts/agent_extensions/hooks.tsv` | **11 platforms** | per-platform PreToolUse mechanism: `SUPPORTED` claude only; `UNVERIFIED` gemini, qwen; `UNSUPPORTED`/`none` pi, opencode, kilo, kimi, codex, crush, aider, cursor |
| `scripts/agent_extensions/platforms.tsv` | **8 platforms** | detection + skills/MCP/instructions wiring dirs: pi, claude, opencode, kilo, kimi, codex, qwen, gemini |
| `scripts/agent_extensions/capabilities.tsv` | **15 cells** | lumen / codegraph / jev × platforms with a machine-checkable mechanism per REACHABLE cell |

---

## 5. Q3 — The difference, in BOTH directions

This is the gap the operator is describing.

### 5.1 DECLARED but NOT installed / NOT in operation — 13 items

| # | Item | Declared as | Actual state | Severity |
| --- | --- | --- | --- | --- |
| D1 | `pi-context-pruner` (pi-extension) | `extensions.tsv`: `pi:CONFIG-ONLY`, source `plugins/pi-context-pruner/pi-context-pruner.ts` exists | **absent from `~/.pi/agent/extensions` AND `.pi/extensions`** | declared-but-not-installed — the one registry extension that is simply missing |
| D2 | `forbidden-commands` guard | `guard_hooks.tsv`: `default=on` | **not registered in any platform settings** (claude carries `destructive-paths` only) | a default-on guard protects nothing |
| D3–D6 | Constitution skills on **kilo, kimi, codex, qwen** | `platforms.tsv` declares a `skills-dir` mechanism for each; `extensions.tsv` declares `pi/claude/opencode/kilo/kimi/qwen/codex:CONFIG-ONLY` | **0 of 11 skills wired**; these platforms have no skills dir at all, and the shared `~/.agents/skills` (954 entries) holds **0 of 11** | 44 skill wirings absent (4 platforms × 11) |
| D7 | Constitution skills on **gemini** | `platforms.tsv`: `skills_mechanism=none`; `extensions.tsv`: `gemini:UNSUPPORTED` | binary absent on host, nothing wired | honest structural gap, still a gap |
| D8–D15 | Capability cells `lumen/{claude,opencode,gemini,qwen}`, `codegraph/{opencode,qwen}`, `jev/{gemini,qwen}` | `capabilities.tsv` rows, `UNREACHABLE` | measured unreachable | 8 of 15 cells |

### 5.2 INSTALLED but NOT declared / NOT registered — 5 items

| # | Item | State | Gap |
| --- | --- | --- | --- |
| U1 | `lumen-pi-extension` 0.3.0 | in `node_modules` **and** in `~/.pi/agent/npm/package.json` dependencies; **not** in `settings.json` `packages`; **not** in `host_pi_packages.tsv` | installed-but-neither-registered-nor-declared — an orphan that no gate can see, because `CM-AGENT-EXTENSION-SURFACE-COMPLETE` asserts *registered ⊆ declared*, never *declared ⊇ installed* |
| U2 | `@juicesharp/rpiv-todo` 2.16.0 | same shape (npm dependency, not registered, not declared) | same |
| U3 | `@henryqw/pi-config-store` 4.2.0 | transitive dependency of the henryqw extensions | support library, undeclared |
| U4 | `@narumitw/pi-tui-kit` 0.75.0 | transitive dependency of the narumitw extensions | support library, undeclared |
| U5 | `@tintinweb/pi-subagents` 0.26.3 | npm dependency, **not** registered — but `host_pi_packages.tsv` still declares it as a registered-and-superseded package with removal ticket **CON-657** | declaration DRIFT: the declaration says "registered, removal owed"; the real state is "no longer registered, files still on disk" — the operator action already happened, the declaration was not updated |

### 5.3 The one thing that IS green

`pi_required_packages.tsv` → `CM-PI-REQUIRED-EXTENSIONS-PRESENT` = **`VERDICT:PASS`**, `required-groups=1 satisfied=1 missing=0`. The single required Pi package group (`working-indicator`) is satisfied by `npm:@pi-plugins/no-spinner`.

But `CM-AGENT-EXTENSION-SURFACE-COMPLETE` = **`VERDICT:PENDING`, exit 5**, with one recorded PENDING: `working-indicator` has **two** live implementations (`@pi-plugins/no-spinner` + `pi-static-working-indicator`), the second superseded with removal **OWED** by the operator (ticket CON-704). PENDING is explicitly *never* a pass.

---

## 6. Q4 — Which agents does the Constitution claim to support, and is there an install path?

The canon's own platform universe is **11** names, spread across three data files. An install path exists only for the **8** that appear in `platforms.tsv` (the only file `install_agent_extensions.sh` reads for detection/wiring).

| # | Platform | CLI on host | `platforms.tsv` row | `hooks.tsv` row | Install path in `scripts/`? | Constitution skills wired | Gap |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | **pi** | ✅ | ✅ | ✅ (UNSUPPORTED — TS extension, no settings hook) | ✅ | **11/11** (user + project) | none for skills; hooks structurally impossible |
| 2 | **claude** | ✅ | ✅ | ✅ **SUPPORTED** (only platform) | ✅ | **11/11** (user + project) | 1 of 2 default guards registered |
| 3 | **opencode** | ✅ | ✅ | ✅ (plugin-js) | ✅ | **11/11** (user + project) | lumen + codegraph unreachable |
| 4 | **kilo** | ✅ | ✅ | ✅ (plugin-js) | ✅ | **0/11** | install path exists, nothing wired |
| 5 | **kimi** | ✅ | ✅ | ✅ (extension-ts) | ✅ | **0/11** | install path exists, nothing wired |
| 6 | **codex** | ✅ | ✅ | ✅ (none) | ✅ | **0/11** | install path exists, nothing wired |
| 7 | **qwen** | ✅ | ✅ | ✅ (UNVERIFIED) | ✅ | **0/11** | install path exists, nothing wired; 3 capabilities unreachable |
| 8 | **gemini** | ❌ binary absent | ✅ | ✅ (UNVERIFIED) | ✅ (config-only) | **0/11** | declared from config files only, no runtime probe |
| 9 | **cursor** | ❌ | **❌ none** | ✅ (none) | **❌ NO** | n/a | named in `extensions.tsv` as `UNSUPPORTED`, has no `platforms.tsv` row → the installer cannot even detect it |
| 10 | **crush** | ✅ | **❌ none** | ✅ (none) | **❌ NO** | n/a | named in `hooks.tsv` only; no extensions install path |
| 11 | **aider** | ✅ | **❌ none** | ✅ (none) | **❌ NO** | n/a | named in `hooks.tsv` only; no extensions install path |

**Answer to Q4:** the Constitution claims/names **11** agents. **8** have an install path (`platforms.tsv` + `install_agent_extensions.sh`); **3** (`cursor`, `crush`, `aider`) have **no install path in `scripts/` at all**, and 2 of those 3 are installed CLIs on this host. Of the 8 with a path, only **3** actually have the Constitution's skills wired.

Also relevant: §11.4.228's stated minimum is "Claude Code, OpenCode, Gemini CLI, Qwen Code". Of that minimum, **Qwen Code has 0/11 skills and 3 unreachable capabilities**, and **Gemini CLI is config-only with no runtime probe** — so the minimum itself is not met in operation, only declared.

---

## 7. Q5 — Is "ALL extensions work out of the box through Constitution flows" TRUE or FALSE?

**FALSE.** Counts that prove it:

| Dimension | Declared | Actually working out of the box | Missing |
| --- | --- | --- | --- |
| Constitution registry extensions (`extensions.tsv`) | 14 | **13** (11 skills + 2 pi-extensions) | **1** (`pi-context-pruner`) |
| — of which on Pi, project scope | 14 | 13 | 1 |
| — of which on the **other 7 platforms** (skills) | 7 platforms × 11 skills = 77 wirings | **22** (claude 11 + opencode 11) | **55** |
| Required Pi package groups (`pi_required_packages.tsv`) | 1 | **1** | 0 ✅ |
| Declared Pi packages (`host_pi_packages.tsv`) | 34 | 32 registered + 1 verified-not-registered → **33 accounted** | **1** (drift on `@tintinweb`) + 2 undeclared installs |
| Installed Pi packages (`node_modules` + path) | 37 present | 32 registered | **5** not registered (3 orphans + 2 support libs) |
| PreToolUse guards (`guard_hooks.tsv`) | 6 (2 default-on) | **1** (claude: `destructive-paths`) | **5** (incl. 1 default-on: `forbidden-commands`) |
| Platforms with install path | 11 named | **8** | **3** (cursor, crush, aider) |
| Platforms with skills wired | 8 capable | **3** | **5** (kilo, kimi, codex, qwen, gemini) |
| Capability cells (`capabilities.tsv`) | 15 | **7 REACHABLE** | **8 UNREACHABLE** |
| Extension-directory surface | 4 entries | 4 matching their class ✅ | 0 |

**Totals: 28 gaps across 83 inventory rows; 55 rows clean.**

The single genuinely green pillar is the §11.4.304 required-package group — which is exactly the one surface that has an enforcing gate wired into `scripts/setup.sh` / `scripts/update.sh`. Every other pillar is *declared* but not *enforced at an install seam*, which is the structural reason the operator requirement does not hold: **a declaration without a seam is prose (§11.4.205 / §11.4.226).**

---

## 8. What would make the requirement TRUE (owed work — not done here)

Listed in descending leverage; each is a tracked work item in its own right (§11.4.197), not a change this inventory made:

1. **Generalise the seam that already works.** `install_pi_required_packages.sh` + `CM-PI-REQUIRED-EXTENSIONS-PRESENT` prove the pattern. The same install-at-every-pass + read-back-verify + gate shape must cover *registered packages*, *extension-directory entries*, *registry skills per platform*, and *guards* — today only the 2-row required-package set is enforced.
2. **Make the surface gate bidirectional.** `CM-AGENT-EXTENSION-SURFACE-COMPLETE` asserts *registered ⊆ declared* (A4). It must also assert *installed ⊇ declared* and *declared ⊇ installed*, which is what would have caught `lumen-pi-extension` and `@juicesharp/rpiv-todo` — currently invisible.
3. **Install `pi-context-pruner`** at both Pi scopes (the source and its `prune.test.mjs` already exist).
4. **Wire the Constitution's 11 skills on kilo, kimi, codex, qwen, gemini** — including the shared `~/.agents/skills` location that `qwen skills list` actually resolves from, which today holds 0 of 11.
5. **Register the `forbidden-commands` guard** on claude (the only platform whose hook mechanism is `SUPPORTED`), and reconcile the fact that the live `destructive-paths` registration points at a copy under `~/.claude-shared/hooks/`, not at this repository's `scripts/hooks/`.
6. **Give `cursor`, `crush`, `aider` either a `platforms.tsv` row and a real install path, or an explicit recorded "not supported" decision** — right now they are named in one data file and silently unpresent in the one that drives installation.
7. **Reconcile the declarations with reality**: clear the `@tintinweb/pi-subagents` drift (its removal already happened; CON-657 needs closing as done or re-stated), record CON-704's `pi-static-working-indicator` removal, and declare or remove the two orphan packages.
8. **Close capability distribution gaps** (`lumen` on claude/opencode/gemini/qwen, `codegraph` on opencode/qwen, `jev` on gemini/qwen) per §11.4.275(A) — every agent must reach the index, not just Pi.

---

## 9. Honest boundary (§11.4.6)

- This audit **measured**; it did not **change** the host. No package was installed, removed, or registered; no operator file under `~/.pi`, `~/.claude`, `~/.codex`, `~/.qwen`, `~/.kimi-code`, `~/.config/opencode`, `~/.config/kilo`, `~/.gemini` was written (§11.4.287 — no agent edits the operator's agent homes without an operator action).
- **`CONFIG-ONLY` is not "working"** — `extensions.tsv` says so itself: the installer proves a link resolves, it does not prove the platform's runtime loads it. No cell claims `SUPPORTED` except `pi-jev-gate` on pi. Anything reported here as "wired" means *the file/link/config entry exists and resolves*, which is the §11.4.228(C)(3) bar this repository holds today, not a runtime-load proof.
- **Counts are point-in-time.** `node_modules` (268 top-level entries / 281 packages) and `settings.json` (32 packages) were read at 2026-12-07; the pi CLI can move both.
- **`kind` classification** is evidence-based from each package's own `package.json` (`pi` field, keywords, description) — it is a reading of what a package says it is, not a runtime observation of what it does. `lumen-pi-extension` being unregistered means its capability claim is *not* in force, whatever its description says.
- **The 245 ordinary npm libraries** in `node_modules` are out of inventory scope by design; they are transitive tooling with no Pi surface, and counting them as "extensions" would inflate the clean-row count dishonestly.
- The two gate verdicts quoted (`PASS`, `PENDING`/exit 5) are the gates' own output on this host at this time, reproduced in §2 — not restated from memory.

---

## 10. Cross-references

`scripts/agent_extensions/README.md` · `docs/extensions/EXTENSIONS_CATALOG.md` · `scripts/agent_extensions/platforms.tsv` · `scripts/agent_extensions/extensions.tsv` · `scripts/agent_extensions/capabilities.tsv` · `scripts/agent_extensions/host_pi_packages.tsv` · `scripts/agent_extensions/host_pi_extensions.tsv` · `scripts/agent_extensions/pi_required_packages.tsv` · `scripts/agent_extensions/guard_hooks.tsv` · `scripts/agent_extensions/hooks.tsv` · `scripts/gates/cm_agent_extension_surface_complete.sh` · `scripts/gates/cm_pi_required_extensions_present.sh`
§11.4.228 · §11.4.275 · §11.4.280 · §11.4.304 · §11.4.205 · §11.4.226 · §11.4.201 · §11.4.6 · §11.4.35
