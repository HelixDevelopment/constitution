# Agent / extension / tooling stack conflict audit — 2026-12-05 (CON-653)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T00:21:32Z |
| Status | active |

## Table of contents

- [Method (what makes these rows evidence rather than theory)](#method-what-makes-these-rows-evidence-rather-than-theory)
- [Findings table](#findings-table)
- [BLOCKER](#blocker)
  - [SC-01 — Two installers ping-pong the same skill links; the host-baked form is committed](#sc-01-two-installers-ping-pong-the-same-skill-links-the-host-baked-form-is-committed)
  - [SC-02 — The live CodeGraph MCP server runs the watcher; the safety wrapper does not exist](#sc-02-the-live-codegraph-mcp-server-runs-the-watcher-the-safety-wrapper-does-not-exist)
  - [SC-03 — `codegraph_sync.sh` is a second writer of the index](#sc-03-codegraph_syncsh-is-a-second-writer-of-the-index)
- [IMPORTANT](#important)
  - [SC-04 — `enableAllProjectMcpServers: true` fails open on MCP server launch](#sc-04-enableallprojectmcpservers-true-fails-open-on-mcp-server-launch)
  - [SC-05 — Qwen: auto-trust of the whole home directory, all permissions auto-granted](#sc-05-qwen-auto-trust-of-the-whole-home-directory-all-permissions-auto-granted)
  - [SC-06 — opencode: two config files with incompatible MCP schemas, two Jev plugins](#sc-06-opencode-two-config-files-with-incompatible-mcp-schemas-two-jev-plugins)
  - [SC-07 — No platform can reach all three indexes; Lumen's only route has its loader disabled](#sc-07-no-platform-can-reach-all-three-indexes-lumens-only-route-has-its-loader-disabled)
  - [SC-08 — `N_RELINKED` is a dead counter: the summary always reports `relinked=0`](#sc-08-n_relinked-is-a-dead-counter-the-summary-always-reports-relinked0)
  - [SC-09 — The post-update hook cannot fail on an agent-wiring failure](#sc-09-the-post-update-hook-cannot-fail-on-an-agent-wiring-failure)
  - [SC-10 — 13 tracked `.pi/**` symlinks store absolute host paths](#sc-10-13-tracked-pi-symlinks-store-absolute-host-paths)
  - [SC-11 — Two Pi subagent packages installed simultaneously](#sc-11-two-pi-subagent-packages-installed-simultaneously)
  - [SC-12 — Claude Code MCP state in four places; a permission grant and a hook point at a server the repo never declares](#sc-12-claude-code-mcp-state-in-four-places-a-permission-grant-and-a-hook-point-at-a-server-the-repo-never-declares)
- [MINOR](#minor)
  - [SC-13 — Plaintext password in `~/.config/opencode/service.json`](#sc-13-plaintext-password-in-configopencodeservicejson)
  - [SC-14 — No `timeout` on any Claude Code hook](#sc-14-no-timeout-on-any-claude-code-hook)
  - [SC-15 — Pi compaction: disabled, but fully configured](#sc-15-pi-compaction-disabled-but-fully-configured)
  - [SC-16 — `docs/qa/README.md` document count is stale and unreconcilable](#sc-16-docsqareadmemd-document-count-is-stale-and-unreconcilable)
- [Cleared suspicions (with the reason each is fine)](#cleared-suspicions-with-the-reason-each-is-fine)
- [Proposed gate additions (each with a paired §1.1 mutation)](#proposed-gate-additions-each-with-a-paired-11-mutation)
- [Artefacts](#artefacts)

Read-only adversarial audit of the host's agent configuration stack and of this repository's own
wiring machinery. Nothing was changed by this audit: every row below is a finding plus a proposed
resolution, not an applied fix.

Scope audited: `~/.claude`, `~/.claude.json`, `~/.pi`, `~/.config/opencode`, `~/.codex`, `~/.gemini`,
`~/.qwen`, `~/.kilo`, and this repository's installers, post-update hook, gates and CodeGraph writers.

## Method (what makes these rows evidence rather than theory)

1. **Every host row was read from the file that the platform actually loads**, not from a sibling
   backup: `~/.claude/settings.json` + `~/.claude/settings.local.json` + `~/.claude/.mcp.json` +
   `~/.claude.json`; `~/.pi/agent/settings.json` + `~/.pi/agent/mcp.json`; `~/.config/opencode/opencode.json`
   + `opencode.jsonc`; `~/.gemini/settings.json`; `~/.qwen/settings.json`.
2. **The installer conflict (SC-01) was REPRODUCED**, not inferred: a vendored sandbox
   (`<tmp>/real/submodules/constitution/`) was built so the two installers see the real
   `submodules/constitution` layout, then A → B → A → B were run and the resulting link text read back.
3. **Every negative or zero measurement was control-needled** (§11.4.273). One instance is recorded
   below as a self-correction: an `awk`-based tab-split of `extensions.tsv` mis-parsed 13 rows and
   produced 13 phantom "missing source" hits; re-measuring with an explicit `\t` split and a positive
   control needle (`'constitution'` present) plus a negative needle (`'no-such-ext-xyz'` absent) showed
   **0** genuine misses. The corrected measurement is in row C-2; the broken instrument is *not*
   reported as a finding.
4. **A suspected conflict that inspection cleared is listed as CLEARED** with the reason. A cleared
   suspicion is a result.

## Findings table

| ID | Class | Severity | Finding |
| --- | --- | --- | --- |
| SC-01 | copy-vs-symlink-drift / competing-implementations | **BLOCKER** | Two installers write the same skill links and ping-pong them every pull — relative (portable) vs absolute (host-baked) — and the absolute form is already committed to git |
| SC-02 | competing-writers / claim-vs-reality | **BLOCKER** | The live CodeGraph MCP server runs stock `codegraph serve --mcp` **with the file watcher**; the claimed read-only wrapper `codegraph_mcp_serve.sh` does not exist anywhere in the tree or history |
| SC-03 | competing-writers | **BLOCKER** | `scripts/codegraph_sync.sh` is a second writer of the codegraph index, beside the sanctioned single-writer `codegraph_safe.sh` |
| SC-04 | fail-open (security) | IMPORTANT | `enableAllProjectMcpServers: true` in Claude Code *and* Qwen auto-approves any cloned repo's `.mcp.json` server commands |
| SC-05 | fail-open / host-safety | IMPORTANT | Qwen: `defaultPermissionMode: "dont_ask"` + `trustDirectories: ["/home/milosvasic"]` — every project under home auto-trusted, every tool auto-granted |
| SC-06 | config-conflict | IMPORTANT | opencode has two config files with **incompatible** MCP schemas, plus two Jev plugin implementations in `plugin/` and `plugins/` |
| SC-07 | installed-but-unused / per-platform divergence | IMPORTANT | No single platform can reach all three of Lumen / CodeGraph / Jev; Lumen's only route (Pi) has its loader disabled |
| SC-08 | invalid-metric (proxy signal) | IMPORTANT | `N_RELINKED` is a dead counter: initialised, printed twice, never incremented — `relinked=` is always 0 |
| SC-09 | fail-open (pipeline) | IMPORTANT | The post-update hook cannot fail on an agent-wiring failure: installer failures (and BLIND) become WARNINGS, and the summary returns 1 only on ERRORS |
| SC-10 | copy-vs-symlink-drift | IMPORTANT | 13 **tracked** `.pi/**` symlinks store absolute `/home/milosvasic/...` targets — machine-specific artefacts in a shared repository |
| SC-11 | competing-implementations | IMPORTANT | Two Pi subagent packages installed at once: `pi-subagents` 0.90.0 and `@tintinweb/pi-subagents` 0.26.3 |
| SC-12 | config-conflict / dangling grant | IMPORTANT | Claude Code MCP state lives in four places; one grants `mcp__codegraph__*` and runs a `codegraph prompt-hook` while the repo declares no project MCP server at all |
| SC-13 | secret-hygiene | MINOR | `~/.config/opencode/service.json` carries a plaintext password (0600, outside any repo — no git exposure found) |
| SC-14 | host-safety (unbounded) | MINOR | All four Claude Code hooks have no `timeout`: a hanging network hook stalls every tool call |
| SC-15 | config-conflict (dead) | MINOR | Pi `compaction.enabled: false` with `contextCap`/`reserveTokens`/`keepRecentTokens` all set — configuration that looks active and is not |
| SC-16 | invalid-metric / doc-drift | MINOR | `docs/qa/README.md` states "300 documents"; 313 `.md` files are committed under `docs/qa/` |

Totals: 3 BLOCKER, 9 IMPORTANT, 4 MINOR, 6 CLEARED.

---

## BLOCKER

### SC-01 — Two installers ping-pong the same skill links; the host-baked form is committed

**Class:** copy-vs-symlink-drift, competing-implementations (one mechanism, two writers).

**What the conflict is.** `scripts/install_cli_agent_plugins.sh` links each constitution skill with
`hc_ln_relative` (from `scripts/portable_symlink_lib.sh`), which deliberately stores a **relative**
target. `scripts/agent_extensions/install_agent_extensions.sh` links the same skills into the same
directory with `ln -s -- "$src"` using an **absolute** `$src` (`scripts/agent_extensions/install_agent_extensions.sh:291`),
and its "already present" test is a strict string comparison against that absolute path
(`scripts/agent_extensions/install_agent_extensions.sh:258-262`). Both run on the same pull:
`post_update_hook.sh:1506` (`install_action_plugins` → installer A) then `post_update_hook.sh:1509`
(`install_agent_extensions` → installer B). B always runs last, so **the state left behind after every
`git pull` is the absolute one**.

**Evidence (reproduced, not inferred).** Sandbox `<tmp>/real` with the constitution vendored at
`<tmp>/real/submodules/constitution` so both installers see the real layout:

```text
A) install_cli_agent_plugins.sh --skills-only --no-plugin
   readlink .claude/skills/constitution
   -> ../../submodules/constitution/skills/constitution          (relative, portable)

B) install_agent_extensions.sh --scope project --non-interactive
   RESULT claude constitution relinked
     .../real/.claude/skills/constitution
       -> .../real/submodules/constitution/skills/constitution
       (was ../../submodules/constitution/skills/constitution)    (absolute, host-baked)

C) A again  -> ../../submodules/constitution/skills/constitution   (restored relative)
D) B again  -> relinked again                                      (re-baked absolute)
```

**Second, independent proof, in this repository at HEAD.** The absolute form is not merely transient;
it is **committed**:

```bash
$ git ls-files -s .pi | head -3
120000 .pi/extensions/pi-constitution.ts
120000 .pi/skills/action-prefix-system
120000 .pi/skills/constitution
$ git cat-file -p HEAD:.pi/skills/constitution
/home/milosvasic/Projects/constitution/skills/constitution
```

Mode `120000` is a symlink; the blob content is the authoring host's absolute path. `.pi` is **not**
gitignored (`git check-ignore -v .pi/skills/constitution` → not ignored); 16 `.pi` entries are tracked.
On any other clone or CI runner those 13 links dangle.

This is precisely the defect documented in `scripts/portable_symlink_lib.sh:10-16` — "a registration
script computed an ABSOLUTE directory and did `ln -sf "$abs_dir"`, baking the AUTHORING HOST's path
into a tracked link" (forensic: consuming-project commit `cc622528`) — reintroduced by the newer
installer into the repository that documents the rule.

**Severity:** BLOCKER — it defeats §11.4.228(A) reachability on every host but the author's, produces a
`.claude/skills` mutation on every pull, and falsifies installer B's own idempotence claim.

**Resolution.**
1. In `scripts/agent_extensions/install_agent_extensions.sh`, make the comparison canonical on **both**
   sides (`readlink -f "$target"` vs `readlink -f "$src"`) so a correct relative link reads
   `already-present`; and create the link through `hc_ln_relative` (source
   `scripts/portable_symlink_lib.sh`) rather than `ln -s -- "$src"`, so B stores relative too.
2. Re-link the 13 tracked `.pi/**` entries relatively and commit them (`git symbolic-ref` is not
   involved; rewrite the blob content to a repo-relative target).
3. Add `HELIX_AGENT_EXTENSIONS_ABSOLUTE_FALLBACK`-free behaviour: the library already WARNs when the two
   directories share no common root and falls back to absolute — that WARN must be the only path that
   ever yields an absolute link.

**How to prove it after.** Re-run the A → B → A → B sequence above and assert: (i) `readlink` of every
`.claude/skills/*` and `.pi/skills/*` link is relative and begins with `../`; (ii) B's second run reports
`already-present` for all 11 skills and a `SUMMARY` with `relinked=0 installed=0`; (iii) grep every
tracked symlink blob in the tree for `^/home/` and assert zero hits (add it as a gate —
`CM-TRACKED-SYMLINK-NOT-ABSOLUTE` — with a paired §1.1 mutation that commits an absolute link and
requires the gate to FAIL).

---

### SC-02 — The live CodeGraph MCP server runs the watcher; the safety wrapper does not exist

**Class:** competing-writers, claim-vs-reality.

**What the weakness is.** CodeGraph's `serve --mcp` **writes** the index from a file watcher and
daemonizes past its parent. A prior session recorded that this collided with an in-flight bulk `sync`
("database is locked") and cost ~85 minutes of indexing progress, and recorded the durable fix as a new
wrapper `constitution/scripts/codegraph/codegraph_mcp_serve.sh` that **always** passes `--no-watch`,
proven by a scratch-DB-mtime test. That artefact is absent, and the registration that is live uses the
stock, watching form.

**Evidence.**

```json
$ python3 -c "import json;print(json.load(open('/home/milosvasic/.claude.json'))['mcpServers']['codegraph'])"
{'type': 'stdio', 'command': 'codegraph', 'args': ['serve', '--mcp'], 'alwaysLoad': True}
                                  ^ stock CLI on PATH, NO --no-watch

$ find . -name 'codegraph_mcp_serve*' -not -path './submodules/*'
(no output)
$ git log --oneline --all -- '*codegraph_mcp_serve*'
(no output — never committed)

$ codegraph serve --help | grep -A1 no-watch
  --no-watch         Disable the file watcher (no auto-sync; useful on slow
                     filesystems like WSL2 /mnt drives)
```

So the capability to fix it exists (`--no-watch` is real), the wrapper that would use it does not, and
the registered server is the writing form. The repository also has **no** `.mcp.json` at all
(`git log --all -- .mcp.json` is empty), so no project-scope registration exists either; the only
CodeGraph MCP entry on the host is the stock one in `~/.claude.json`.

**Severity:** BLOCKER — a standing second writer of a 584K-file / 49M-edge index, in the exact
configuration already proven to corrupt an in-flight bulk run.

**Resolution.** Land `scripts/codegraph/codegraph_mcp_serve.sh` as the §11.4.177-referenced wrapper: it
resolves `codegraph_safe.sh`'s validated patched runner, **always** passes `--no-watch`, and never
writes. Register it in place of the stock command in `~/.claude.json` (user scope) **and** in a
repo-root `.mcp.json` so every project agent inherits it. Add
`CM-CODEGRAPH-MCP-SERVER-IS-READONLY` asserting that no codegraph MCP entry anywhere (`~/.claude.json`,
`~/.claude/.mcp.json`, `~/.pi/agent/mcp.json`, `~/.config/opencode/opencode.json[c]`, project
`.mcp.json`) omits `--no-watch` and none names `command: codegraph` directly.

**How to prove it after.** The test the earlier session described, now with the artefact in the tree:
start the wrapper as the MCP server, record the `.codegraph/*.db` mtime, edit a tracked file, wait past
the watcher's poll interval, assert the mtime is **unchanged**; and assert the running process's own
`/proc/<pid>/cmdline` contains `--no-watch`.

---

### SC-03 — `codegraph_sync.sh` is a second writer of the index

**Class:** competing-writers (§11.4.80(5), §11.4.78(7)).

**What the conflict is.** `scripts/setup.sh:1135` states the discipline explicitly: *"this constitution
has no scripts/codegraph/codegraph_safe.sh (the sanctioned single writer entry): codegraph indexing
skipped; stock init/sync is deliberately not run."* `scripts/codegraph_update_and_resync.sh:7-15` routes
through `codegraph_safe.sh` for the same reason. `scripts/codegraph_sync.sh` does not:

```text
$ sed -n '110,121p' scripts/codegraph_sync.sh
cd "${PROJECT_ROOT}"
...
echo "Step 2/4: codegraph sync ."
if ! ${CG} sync . > "${LOG_TMP}" 2>&1; then
```

It invokes **stock** `codegraph sync .` against the live database — no writer lock, no patched runner, no
watchdog, no scope guard. That is the second writer that SC-02's forensic collision requires to be
possible.

**Severity:** BLOCKER — the single-writer invariant is the only thing standing between two concurrent
runs and the previously-observed corruption; one script outside the invariant voids it.

**Resolution.** Either delete `scripts/codegraph_sync.sh` (its job is covered by
`codegraph_update_and_resync.sh`) or make its Step 2 shell out to `codegraph_safe.sh sync`. Then add
`CM-CODEGRAPH-SINGLE-WRITER` to the gate fleet: grep every `scripts/**/*.sh` for
`codegraph[[:space:]]+(init|index|sync|reindex)` and require the only permitted occurrence sites to be
inside `scripts/codegraph/codegraph_safe.sh` (allow-list, not a denylist).

**How to prove it after.** Run the gate on a clean tree → PASS; inject `codegraph sync .` into
`scripts/codegraph_sync.sh` → FAIL (the paired †1.1 mutation). Then run
`codegraph_update_and_resync.sh` with an indexer already running and assert it refuses instead of
spawning a second writer.

---

## IMPORTANT

### SC-04 — `enableAllProjectMcpServers: true` fails open on MCP server launch

**Class:** fail-open (security). §11.4.252 (dangerous combination: EXEC + untrusted input).

**Evidence.**

```text
$ cat ~/.claude/settings.local.json
{ "enabledMcpjsonServers": ["jev"], "enableAllProjectMcpServers": true }

$ python3 -c "import json;q=json.load(open('/home/milosvasic/.qwen/settings.json'));print(q['mcp'])"
{'enableAllProjectMcpServers': True}
```

With `enableAllProjectMcpServers: true`, a project `.mcp.json` — including one in a freshly cloned
third-party repository — launches its declared commands with no approval prompt. This repository's own
`post_update_hook.sh` STEP 3 **writes** `<project>/.mcp.json` (merging `CHANGED_MCP` entries), so the
stack routinely mutates exactly the file that is auto-trusted. The `enabledMcpjsonServers: ["jev"]`
allow-list is redundant beside the blanket flag and gives a false impression that an allow-list governs.

**Resolution.** Set `enableAllProjectMcpServers: false` in both files; keep `enabledMcpjsonServers`
explicit (add `codegraph` when the SC-02 wrapper lands). Where a project genuinely needs a server,
enrol it in the explicit list.

**How to prove it after.** Create a scratch project containing an `.mcp.json` whose server runs
`touch <marker>`; open a session there; assert Claude Code prompts (or refuses) and the marker is
**never** created. Repeat for Qwen.

---

### SC-05 — Qwen: auto-trust of the whole home directory, all permissions auto-granted

**Class:** fail-open, host-safety (the §11.4.287 blast-radius class).

**Evidence.**

```text
$ python3 -c "import json;q=json.load(open('/home/milosvasic/.qwen/settings.json'));print(q['general']);print(q['permissions'])"
{'defaultPermissionMode': 'dont_ask'}
{'trustDirectories': ['/home/milosvasic']}
```

`trustDirectories` lists the **entire home directory**, so every checkout under it — this repository, any
consortium clone, any scratch experiment — is pre-trusted. `defaultPermissionMode: "dont_ask"` then
grants tool use without a prompt. Combined, a Qwen session in any directory under `/home/milosvasic`
executes the destructive-command class with no confirmation and no path the operator sees.

**Resolution.** `defaultPermissionMode: "ask"`; replace `["/home/milosvasic"]` with the specific project
roots that are actually worked in. Note the design asymmetry that should also be closed: Claude Code has
`guard-destructive-paths.py` on `PreToolUse` (§11.4.287) and Qwen has no equivalent hook at all — either
port the guard or record the gap honestly as an §11.4.280 coverage gap.

**How to prove it after.** In `~/.qwen`, with a scratch home, run a session that attempts
`rm -rf ~/scratch-dir` and assert it prompts; assert a session outside the declared trust list does not
inherit trust.

---

### SC-06 — opencode: two config files with incompatible MCP schemas, two Jev plugins

**Class:** config-conflict, competing-implementations.

**Evidence.**

```text
$ stat -c '%n %s' ~/.config/opencode/opencode.json ~/.config/opencode/opencode.jsonc
opencode.json   4925 2026-12-01   mcp keys: cloudflare-docs commands context7 deepwiki docker
                                 everything fetch filesystem git github markdown memory notion
                                 postgres puppeteer sequential-thinking shell sqlite tavily
                                 time jev            (21 servers, shape: mcp.<name>)
opencode.jsonc   289  2026-10-29   mcp keys: servers   (shape: mcp.servers.<name>, codegraph only)
```

The two files declare the same key path (`mcp`) with **structurally different** schemas: `opencode.json`
uses `mcp.<serverName>`, `opencode.jsonc` uses `mcp.servers.<serverName>`. At most one can be honoured;
whichever loses silently drops a capability (losing `.json` drops 21 servers incl. `jev`; losing `.jsonc`
drops `codegraph`). Neither file's state is reconciled with the other.

Separately, two Jev implementations coexist:

```text
$ ls -l ~/.config/opencode/plugin ~/.config/opencode/plugins
plugin/jev.js             416 B  2026-10-26   (not referenced by opencode.json)
plugins/jev-gate.js    15 400 B  2026-11-20   (referenced: "plugin": ["file:///.../plugins/jev-gate.js", ...])
```

If opencode auto-loads `plugin/` by convention, both gates run and every tool call is evaluated twice.

**Resolution.** Collapse to one file (keep `opencode.json`, whose schema matches the live 21-server set),
fold the codegraph entry into it using the `mcp.<name>` shape, and delete `opencode.jsonc` and
`plugin/jev.js`. Record the survivor in a migration note so the next reader does not re-create the twin.

**How to prove it after.** `opencode` started with `-v`/debug logs shows exactly one config loaded and
one Jev hook registered; `grep -c jev-gate` in the effective config is 1; a tool call produces one
decision record in `decisions.jsonl`, not two.

---

### SC-07 — No platform can reach all three indexes; Lumen's only route has its loader disabled

**Class:** installed-but-unused, per-platform divergence (§11.4.275(A), §11.4.280).

**Evidence — the effective capability matrix, read from each platform's live config:**

| capability | Claude Code | Pi | opencode | Gemini | Qwen |
| --- | --- | --- | --- | --- | --- |
| CodeGraph | `~/.claude.json` → `mcpServers.codegraph` ✓ | `npm:@henryqw/pi-codegraph` package ✓ | `opencode.jsonc` only (SC-06) ~ | `~/.gemini/settings.json` → `mcpServers: ["codegraph"]` ✓ | ✗ |
| Lumen | ✗ | `~/.pi/agent/mcp.json` → `ory-lumen` ✓ **but** see below | ✗ (absent from all 21) | ✗ | ✗ |
| Jev | `~/.claude/.mcp.json` → `jev` + PreToolUse hook ✓ | `plugins/pi-jev-gate/pi-jev-gate.ts` extension ✓ | `plugins/jev-gate.js` ✓ | ✗ | ✗ |

and the contradiction inside Pi's own config:

```text
$ python3 -c "import json;d=json.load(open('/home/milosvasic/.pi/agent/mcp.json'));print(list(d['mcpServers']))"
['ory-lumen']
$ python3 -c "import json;d=json.load(open('/home/milosvasic/.pi/agent/settings.json'));print(d['extensions'])"
['-builtin:mcp']
```

`~/.pi/agent/mcp.json` declares an MCP server; `~/.pi/agent/settings.json` disables the `mcp` extension
with the `-` prefix. There are also two MCP mechanisms present in Pi — the disabled builtin and the
active `npm:pi-mcp-adapter` package — so whether `ory-lumen` is reachable depends on which loader reads
`mcp.json`, which no config states.

This is the mechanism behind the measured "0 of 26 212 tool calls used CodeGraph or Lumen": on the
primary review/audit platform (Claude Code) Lumen is not wired at all, and on the platform where it is
wired (Pi) the declaring config is contradicted by the loader setting. It is not a behavioural quirk;
it is the wiring.

**Resolution.** Declare the capability×platform matrix as consumer DATA (one TSV, in the shape of
`scripts/agent_extensions/platforms.tsv`) and have a verifier assert, per detected platform, that each
capability resolves from the config the platform actually loads. Re-enable Pi's `mcp` extension or
delete `mcp.json` — declaring a server whose loader is off is the worst of both states. Add Lumen to
Claude Code and opencode.

**How to prove it after.** A probe that, per platform, lists the effective tool/command surface and
grep-asserts `lumen`, `codegraph`, `jev`; the gate fails when a platform's row claims a capability its
config cannot deliver. Fixture: the current state must FAIL.

---

### SC-08 — `N_RELINKED` is a dead counter: the summary always reports `relinked=0`

**Class:** invalid metric / proxy signal (§11.4.273, §11.4.201(8)).

**Evidence.** Exactly three occurrences, none of which increment:

```bash
$ grep -n 'N_RELINKED' scripts/agent_extensions/install_agent_extensions.sh
173:N_INSTALLED=0; N_ALREADY=0; N_RELINKED=0; N_UNSUPPORTED=0; N_FAILED=0; N_DETECTED=0
458:        "$N_DETECTED" "$N_INSTALLED" "$N_ALREADY" "$N_RELINKED" ...
462:    printf '%s\n' "install_agent_extensions: detected=$N_DETECTED installed=$N_INSTALLED already-present=$N_ALREADY relinked=$N_RELINKED ..."
```

The `record()` dispatcher maps `relinked` into `N_INSTALLED` (`scripts/agent_extensions/install_agent_extensions.sh:180`)
and touches `N_RELINKED` nowhere. So the counter is structurally pinned at 0 and relinks are silently
reported as installations — observed directly in SC-01 step D: eleven links were rewritten and the
summary still printed `relinked=0`.

**Severity.** IMPORTANT: the machine-readable SUMMARY is the number a consuming gate or operator would
read to decide whether a pull mutated the tree, and it cannot move.

**Resolution.** Increment `N_RELINKED` in the `relinked)` arm and stop counting it into `N_INSTALLED`,
or delete the field. Validate the metric against its definition of done (§11.4.201(8)): at the correct
end state (11 relinks performed) the counter must read 11.

**How to prove it after.** Force the SC-01 ping-pong and assert `relinked=11 installed=0`; then re-run
and assert `relinked=0 installed=0`.

---

### SC-09 — The post-update hook cannot fail on an agent-wiring failure

**Class:** fail-open (pipeline).

**Evidence.** `install_action_plugins` documents the decision at `scripts/post_update_hook.sh:721-725`:
*"this step NEVER returns non-zero … A missing installer is surfaced as a WARNING … never as an abort."*
Every failure path returns 0 (`:726-728` missing installer → `return 0`; `:736-739` installer non-zero →
`warn` + `WARNINGS+=` … `return 0`). `install_agent_extensions` behaves the same
(`scripts/post_update_hook.sh:951-952`). The summary then decides the exit code on ERRORS only:

```json
$ sed -n '1415,1428p' scripts/post_update_hook.sh
    if [ ${#ERRORS[@]} -gt 0 ]; then
        ...
        return 1
    fi
    echo "Post-update hook completed successfully."
    return 0
```

Consequence: a host on which **every** skill and extension failed to link, or where
`install_agent_extensions` exits 4 (BLIND — no platform detected), produces
"Post-update hook completed successfully." and exit 0. When the hook runs from `git pull` in a
non-interactive or background context, the WARNING lines are not read by anyone.

**Resolution.** Keep the deliberate "do not abort later steps" behaviour (that fix was correct) but stop
conflating *continue* with *succeed*: record wiring failures in `ERRORS` (or a new `DEFECTS` array) while
still running every subsequent step, and have `report_summary` return non-zero when they are non-empty.
BLIND should be its own non-zero status, distinct from both PASS and FAIL (§11.4.201).

**How to prove it after.** With `install_agent_extensions.sh` temporarily made to exit 4, run the hook
and assert a non-zero exit with the reason named; then restore and assert exit 0.

---

### SC-10 — 13 tracked `.pi/**` symlinks store absolute host paths

**Class:** copy-vs-symlink-drift (the committed face of SC-01).

**Evidence.** `git ls-files -s .pi` lists 13 mode-`120000` entries plus 3 tracked todo files
(`.pi/todos/*.md`); `.pi` is not gitignored. Blob content:

```text
$ git cat-file -p HEAD:.pi/skills/constitution
/home/milosvasic/Projects/constitution/skills/constitution
$ git cat-file -p HEAD:.pi/extensions/pi-constitution.ts
/home/milosvasic/Projects/constitution/plugins/pi-constitution/pi-constitution.ts
```

Every one of those links dangles on any other host, which directly contradicts §11.4.228(A) reachability
and the `portable_symlink_lib.sh` rationale. It also means a fresh clone of this repository *appears* to
have Pi skills wired while it does not.

**Resolution.** Same fix as SC-01 step 2 (re-link relative and commit), plus **decide whether the links
belong in git at all**: a link whose target is inside the same repository adds nothing that
`install_agent_extensions.sh` cannot produce on demand, and tracking it converts a derived artefact into
shared state (§11.4.30 recreatable-content test). Recommended: **untrack** `.pi/skills/**` and
`.pi/extensions/**`, gitignore them, and let the installer own them — with the installer's absolute/
relative behaviour fixed first.

**How to prove it after.** `git grep -l '^/' -- '*.pi*'`-equivalent over symlink blobs returns nothing;
a fresh worktree checkout shows `.pi/skills` either absent (untracked design) or resolving correctly
(relative design).

---

### SC-11 — Two Pi subagent packages installed simultaneously

**Class:** competing-implementations (§11.4.227 extend-don't-duplicate).

**Evidence.**

```text
$ ls -d /home/milosvasic/.pi/agent/npm/node_modules/*subagent* /home/milosvasic/.pi/agent/npm/node_modules/@tintinweb/*subagent*
/home/milosvasic/.pi/agent/npm/node_modules/@tintinweb/pi-subagents
/home/milosvasic/.pi/agent/npm/node_modules/pi-subagents
$ python3 -c "import json;print([p for p in json.load(open('/home/milosvasic/.pi/agent/settings.json'))['packages'] if 'subagent' in p])"
['npm:@tintinweb/pi-subagents', 'npm:pi-subagents']
```

Both are loaded (`extensionChangelogVersions` records `@tintinweb/pi-subagents` 0.26.3 **and**
`pi-subagents` 0.90.0 as installed extensions). Two implementations of delegation compete for the same
capability; whichever registers a tool name second wins or shadows, and the operator has no single
source of truth for subagent semantics. (This session's own tool surface shows both families'
vocabulary, e.g. `Agent`/`get_subagent_result` beside `subagent`/`subagents_enable`.)

**Resolution.** Choose one (record the decision), remove the other from the `packages` array, and note it
in the session-sync/handoff docs so another host does not reinstall the loser.

**How to prove it after.** After removal, restart Pi and assert exactly one delegation tool family is in
the tool list, and that `settings.json` names exactly one subagent package.

---

### SC-12 — Claude Code MCP state in four places; a permission grant and a hook point at a server the repo never declares

**Class:** config-conflict, dangling grant.

**Evidence.** Four distinct locations participate, all live at once:

```text
~/.claude/settings.json          permissions.allow: ["mcp__codegraph__*"]
                                 hooks.UserPromptSubmit: "codegraph prompt-hook"
                                 hooks.PreToolUse (3): destructive-guard.py | jev-gate.sh (JEV_MODE=shadow) | rtk hook claude
~/.claude/.mcp.json              mcpServers: jev
~/.claude.json  (user scope)     mcpServers: codegraph (stock, watcher on — SC-02), headroom
~/.claude.json  (per project)    mcpServers {} ; disabledMcpServers 163 entries ; enabledMcpjsonServers []
~/.claude/settings.local.json    enableAllProjectMcpServers: true (SC-04)
<repo>/.mcp.json                 ABSENT (git log --all -- .mcp.json is empty)
```

Three observations that only a cross-file read surfaces:
* the `mcp__codegraph__*` **permission grant** and the `codegraph prompt-hook` are declared while the
  repository declares no project MCP server, so what the agent can actually call depends entirely on a
  user-scope file that a consuming project never sees;
* a **163-entry** `disabledMcpServers` list sits beside `enableAllProjectMcpServers: true` — two opposing
  policies whose effective outcome no single file states;
* the Jev hook hard-codes `JEV_MODE=shadow`, so the decision gate can never enforce on this platform,
  and `JEV_AGENT=claude` is hard-coded while the Pi side uses a separate extension — two substrates,
  one intended behaviour, no shared record of which is authoritative.

**Resolution.** One declarative source per capability, resolved into each platform's config by the
installer, plus a verifier that reports the **effective** server set and fails when it disagrees with the
declaration. Concretely: land the repo `.mcp.json` (SC-02), stop using user-scope `~/.claude.json` for
project capabilities, delete the stale `disabledMcpServers` bulk, and make `JEV_MODE` derive from the
calibration record (§11.4.285) rather than a literal in a hook command.

**How to prove it after.** A read-only verifier prints, per platform, the effective server set plus the
resolved permission decisions; assert it equals the declaration; inject a stray user-scope server and
assert the verifier reports the divergence.

---

## MINOR

### SC-13 — Plaintext password in `~/.config/opencode/service.json`

**Evidence.** The file (mode `0600`, outside any git repository) contains a `password` key with a
32-byte random-looking value. **The value is deliberately not reproduced here** (§11.4.10). No exposure
path was found: it is not tracked, not under a repo, and the mode is `0600`; the sibling
`opencode.jsonc` is `0664` but holds no secret.

**Resolution.** Move the value to an environment variable or keyring read by name (§11.4.10 indirection),
and rotate it if it has ever left this host. Record the variable name only, never the value.

**How to prove it after.** `grep -rIl 'password' ~/.config/opencode` returns no file containing a literal
secret; the service still authenticates after the change.

---

### SC-14 — No `timeout` on any Claude Code hook

**Evidence.**

```text
UserPromptSubmit -> command: codegraph prompt-hook                                    timeout=None
PreToolUse       -> command: python3 -I .../guard-destructive-paths.py               timeout=None
PreToolUse       -> command: JEV_BASE_URL=https://api.typesafe.ai ... jev-gate.sh    timeout=None
PreToolUse       -> command: rtk hook claude                                         timeout=None
```

Two of these do network I/O (the Jev gate posts to `https://api.typesafe.ai`; `codegraph prompt-hook`
reads an index). With no `timeout`, a hung endpoint stalls **every** tool call with no bound — the
decision layer's own measured failure mode (18 859 of 18 866 calls answering `endpoint_error`) is the
same subsystem, and a network stall there is a whole-session stall here.

**Resolution.** Set an explicit `timeout` on all four (seconds; the Jev gate's own SDK timeout should be
strictly smaller than the hook's). Fail-closed semantics for the guard, fail-open-with-record for the
decision gate — either way, bounded.

**How to prove it after.** Point the Jev gate at an unroutable host and assert a tool call still
completes within the configured budget and records the degradation.

---

### SC-15 — Pi compaction: disabled, but fully configured

**Evidence.**

```text
"compaction": {"enabled": false, "contextCap": 65536, "reserveTokens": 12288, "keepRecentTokens": 12000}
```

All the tuning is present and none of it can take effect. `npm:pi-compaction-control` is also installed.
This is configuration that reads as active in review and does nothing — a small but real
truthfulness defect in a file that agents and operators read to reason about behaviour.

**Resolution.** Either enable compaction (the caps are sensible) or delete the three tuning keys so the
disabled state is unambiguous.

**How to prove it after.** `settings.json` either has `enabled: true` or has no `contextCap`/
`reserveTokens`/`keepRecentTokens` keys.

---

### SC-16 — `docs/qa/README.md` document count is stale and unreconcilable

**Class:** invalid metric / documentation drift.

**Evidence.** The index declares a count that does not match the tree, measured reproducibly from
git rather than from a working directory (control needle: a known document is found).

```text
$ git ls-tree -r --name-only HEAD -- docs/qa | grep -c '\.md$'
313                                   (control needle: bug-audit VERIFICATION.md -> 1)
$ ... | grep '\.md$' | grep -vc '/README\.md$'
213                                   (of the 313, 100 are per-directory README.md files)
$ grep -n 'documents\.' docs/qa/README.md
13:**300 documents.**
```

Neither 313 nor 213 is 300, and the file does not state its counting rule, so the figure cannot be
verified against anything. A number in an index that is read to judge completeness and that cannot be
reproduced is the same defect class as SC-08 in a document rather than a script.

**Resolution.** State the counting rule and the measured value together, and regenerate the figure
mechanically (or drop it). This audit sets it to the measured total and names the rule.

**How to prove it after.** The stated number equals
`git ls-tree -r --name-only HEAD -- docs/qa | grep -c '\.md$'`, asserted by a one-line check.

---

## Cleared suspicions (with the reason each is fine)

| ID | Suspicion | Why it is cleared |
| --- | --- | --- |
| C-1 | `install_agent_extensions` is invoked twice per hook run (`post_update_hook.sh:1494` and `:1509`) | The two calls are in **mutually exclusive** branches: `:1494` precedes an early `return 0` taken only when all eight change arrays are empty (`:1472-1488`); the normal path reaches `:1509` after that branch cannot execute. Each run calls it once. |
| C-2 | `extensions.tsv` declares sources that do not exist / the two installers wire different skill sets | Re-measured with an explicit tab split and control needles (positive `'constitution'` → present; negative `'no-such-ext-xyz'` → absent): 13 rows parsed, **0** missing sources, **0** missing liveness probes, skills on disk (11) == declared skills (11), no set difference in either direction. The first measurement was an `awk` instrument bug, not a repo defect. (SC-01 remains a link-*text* disagreement, not a set disagreement.) |
| C-3 | Installer B will clobber or destroy links created by installer A | `scripts/agent_extensions/install_agent_extensions.sh:279-283` refuses a foreign non-symlink with an explicit CONFLICT and exit 1, and treats a correct existing symlink as `already-present` (`:258-262`). The overlap is a rewrite of an equivalent link, never a destruction. |
| C-4 | CodeGraph is unreachable from Claude Code, which would explain the 0-of-26,212 usage stat directly | It **is** reachable: `~/.claude.json` user-scope `mcpServers.codegraph` exists. My first read of `~/.claude/.mcp.json` (only `jev`) was an incomplete instrument — a good reminder that "not in the file I opened" is not "absent". The divergence in SC-07/SC-12 is real but different from "unreachable". |
| C-5 | Unbounded parallelism somewhere in the script fleet (`xargs -P $(nproc)`) would explain host stalls | Grep across `scripts/**/*.sh` finds no `-P` bound derived from `nproc`; the single `xargs -P 3` is inside a test fixture (`scripts/fastcycle/tests/test_gate_shard_red.sh:148`). |
| C-6 | An installer can hang without a TTY | `scripts/agent_extensions/install_agent_extensions.sh:342-350` refuses immediately when there is no TTY and no `--non-interactive`, and documents exit 2 for it. This is the §3/TTY hazard handled correctly — worth keeping as the model for SC-14. |

## Proposed gate additions (each with a paired §1.1 mutation)

| gate | asserts | mutation that must make it FAIL |
| --- | --- | --- |
| `CM-TRACKED-SYMLINK-NOT-ABSOLUTE` | no tracked symlink blob begins with `/` or a host-specific root | commit an absolute link |
| `CM-CODEGRAPH-SINGLE-WRITER` | stock `codegraph init\|index\|sync\|reindex` appears only inside `codegraph_safe.sh` | add `codegraph sync .` to `codegraph_sync.sh` |
| `CM-CODEGRAPH-MCP-SERVER-IS-READONLY` | every codegraph MCP entry passes `--no-watch` and names no stock binary | drop `--no-watch` from one entry |
| `CM-AGENT-CAPABILITY-MATRIX` | each platform's live config delivers each capability its row claims | mark a capability claimed-but-absent |
| `CM-POST-UPDATE-NO-FAIL-OPEN` | a wiring failure or BLIND yields a non-zero hook exit | restore `return 0` on the failure path |
| `CM-INSTALLER-SUMMARY-COUNTERS-LIVE` | every SUMMARY counter moves under a forced mutation of its condition | pin `N_RELINKED` at 0 |

These are proposed, not implemented: this audit changed nothing.

## Artefacts

- This document: `docs/qa/stack_conflict_audit_2026_12_05/AUDIT.md`
- Machine-readable: `docs/qa/stack_conflict_audit_2026_12_05/findings.json`
- Reachability: indexed from `docs/qa/README.md` (§11.4.212 — no orphans).

Roadmap-Item: CON-653
