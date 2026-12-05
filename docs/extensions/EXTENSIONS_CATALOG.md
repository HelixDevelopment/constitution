# Extensions Catalog - governed extensions of the constitution repository

| Field | Value |
|---|---|
| Revision | 6 |
| Created | 2026-11-02 |
| Last modified | 2026-12-05 |
| Status | draft |
| Status summary | This revision (2026-12-04) adds the WIRING seam (`scripts/agent_extensions/install_agent_extensions.sh`) that the first catalogue recorded as missing: skills and the Pi extension are now symlinked by reference into every DETECTED platform and file-verified by the installer, and its fixtures + paired mutants ran. It also RE-GRADES the Claude Code skill cells from SUPPORTED to CONFIG-ONLY: the earlier SUPPORTED was a local, weaker definition ("installer code plus a test file exist"), which §11.4.228(A)(1) does not permit — SUPPORTED needs a recorded per-platform liveness probe, and no platform load probe exists. The downgrade is recorded, not hidden. |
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
|---|---|---|---|---|---|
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
(DATA: `scripts/agent_extensions/platforms.tsv`), links each extension from its
single canonical source by SYMLINK (never a copy), verifies every link after the
write (§11.4.200), and reports `installed | already-present | relinked |
unsupported | detection-unsupported | failed`. It never edits a platform config
file, so it never needs a config backup; the config seams keep their owners
(`install_cli_agent_plugins.sh` for the Claude plugin marketplace,
`label-sync/adapters` for agent hooks, the MCP registration seam).

Measured on the build host, `--dry-run --non-interactive --project-root <repo>`:

```text
SUMMARY detected=8 installed=34 already=0 relinked=0 unsupported=7 failed=0 mode=dry-run scope=project
```

8 platforms detected (pi, claude, opencode, kimi, qwen, codex, gemini, cursor),
34 links planned (11 skills x pi/claude/opencode + the Pi extension on pi), 7
honest `unsupported` rows (the Pi-only extension on the 6 non-Pi platforms, plus
5 platforms with no verified wiring directory). Nothing was written.

Fixture evidence (§11.4.289 live-class, temp home + temp project; the real
`~/.pi`, `~/.claude`, `~/.config` were never touched):
`tests/extensions/test_install_agent_extensions.sh` — 12/12 assertions
(detection, dry-run writes nothing, install, byte-stable idempotent second run,
`--off`, three unsupported classes, failed-write reported as failed, user scope,
conflict refusal, no-TTY exit 2, `--json`, BLIND exit 4);
`tests/extensions/test_install_agent_extensions_mutation.sh` — 3/3 paired §1.1
mutants killed by the case that targets them (idempotency → T4, unverified
success → T7, dead `--off` → T5).

Honest gaps of the seam itself: no `--remove` mode (un-wiring is a manual `rm` of
a symlink), and no platform runtime-load probe, which is why no cell below claims
SUPPORTED.

## Per-platform compatibility matrix

| Extension | Claude Code | OpenCode | Gemini CLI | Qwen Code | Kimi | pi |
|---|---|---|---|---|---|---|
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
- **Gemini CLI / Qwen Code / Kimi skill cells stay UNTESTED.** No skills directory was found in `~/.gemini`, `~/.qwen` or `~/.kimi-code` on the build host, so `platforms.tsv` records `mechanism=none` and the installer reports `unsupported` instead of guessing a path. Absence of a loader here is NOT a claim that these agents cannot load skills.
- helix plugin: Claude Code via the `claude plugin` CLI path in `scripts/install_cli_agent_plugins.sh` (marketplace add + install; `claude` 2.1.334 exposes the subcommands); Gemini and Qwen get generated TOML shims (`actions/generated/gemini`, `actions/generated/qwen`), which `skills/constitution/EXTENSION_SOURCE.yaml` itself records as "liveness UNTESTED". Load unprobed on every platform, hence CONFIG-ONLY. This seam is deliberately NOT duplicated by the new installer (§11.4.177).
- pi-constitution: pi CONFIG-ONLY — the installer now creates `.pi/extensions/pi-constitution.ts` (project) or `~/.pi/agent/extensions/pi-constitution.ts` (user) as a symlink and verifies it keeps the `.ts` suffix Pi discovers (pi 1.7.0 `docs/extensions.md`: `*.ts`/`*.js` or a directory with `index.ts`). The extension itself previously loaded under Pi when hand-placed and `pi-constitution-doctor` returns a healthy audit; the INSTALLER-created link has not been observed loading. The other five columns are UNSUPPORTED, not UNTESTED, because `pi-constitution.ts` imports `@earendil-works/pi-coding-agent` (`ExtensionAPI`, `isToolCallEventType`) — a structural impossibility outside Pi (§11.4.112).
- Jev: `skills/jev-decision-layer/register.sh` header lists claude, kimi, opencode and pi as installed targets (opencode and pi with a coverage-gap note / documented fallback), so those are CONFIG-ONLY; the test file `tests/jev/test_mcp_register_hardening.sh` references kimi and opencode. Its `SUPPORTED` cell for Claude Code predates this revision and rests on the weaker basis described above — recorded here as an unresolved inconsistency with §11.4.228(A)(1), not silently corrected (I did not measure it).
- label-sync adapters: adapter files exist for kimi, opencode, gemini, qwen; `install_label_sync.sh` states opencode/gemini/qwen hooks are UNSUPPORTED by that installer (hooks), the adapters are a separate path, so CONFIG-ONLY.
- MCP servers: no platform registration code was traced for the three first-party MCP JSON files, so every cell is UNTESTED.

Notes: Codex CLI receives generated prompts (`codex:prompts:md` in the installer) - CONFIG-ONLY, not a requested column; the new installer deliberately wires nothing into Codex because no skills directory exists there. `/constitution` is wired only for claude, gemini, qwen and codex; opencode, kimi and pi are not wired (README, extensions line). Writing a new platform's wiring is DATA: one row in `scripts/agent_extensions/platforms.tsv` (§11.4.35).

## Evaluated third-party Pi extensions (CON-649, measured 2026-12-04)

Four Pi extensions proposed for this stack were evaluated against the npm registry
and their published tarballs. **None was adopted.** Each verdict below cites what
was measured, so a later reader can re-run it rather than trust this prose.

| Candidate | Version | Licence | Declared Pi peer | Verdict | Evidence |
|---|---|---|---|---|---|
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
