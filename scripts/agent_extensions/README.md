# Cross-agent extension installer (`scripts/agent_extensions/`)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T00:00:00Z |
| Status | active |
| Status summary | Installer + data tables land here. Wiring is verified at FILE level (each symlink resolves to its canonical source); platform RUNTIME load is not probed for any platform, so every catalogue cell stays CONFIG-ONLY, never SUPPORTED. |
| Authority | §11.4.228 (A)-(D) / §11.4.280 / §11.4.272 / §11.4.201 / §11.4.289 / §11.4.177 |
| Scope | the wiring seam only: detection, symlink install, self-validation. Not the extension payloads themselves, and not the config-file seams (Claude plugin marketplace install, OpenCode `plugin` entry, MCP registrations) which keep their existing owners. |

## Why this exists

§11.4.228's own forensic anchor records the defect this closes: extensions
existed in the source tree and were wired into **no** platform — source present,
runtime absent (§11.4.108). Before this installer, `plugins/pi-constitution/`
was a working Pi extension that nothing installed, and the skills reached only
Claude Code through one project-scoped seam.

## Contents

| File | Role |
| --- | --- |
| `install_agent_extensions.sh` | the installer (detect → plan → apply/verify, idempotent, `--dry-run`, `--off`-able, exit 4 = BLIND) |
| `platforms.tsv` | **DATA**: which directories each agent loads extensions from, and the evidence for it (§11.4.35) |
| `extensions.tsv` | **DATA**: the per-extension per-platform compatibility declaration (§11.4.228(A)(1), closed vocabulary) |

Override the data with `HELIX_AGENT_PLATFORMS_FILE` / `HELIX_AGENT_EXTENSIONS_FILE`
(a consumer with a different layout never edits the engine).

## The mechanism per platform (verified, with its evidence)

| Platform | Mechanism actually used | Evidence the mechanism exists |
| --- | --- | --- |
| Pi | symlink `skills/<name>` into `.pi/skills/` and `pi-constitution.ts` into `.pi/extensions/` (project) or `~/.pi/agent/{skills,extensions}` (user) | pi 1.7.0 `docs/extensions.md` "Extension Locations" (`*.ts`/`*.js`, or a dir with `index.ts`/`package.json`) and `docs/skills.md` "Add it to Pi"; both dirs exist on the build host |
| Claude Code | symlink `skills/<name>` into `.claude/skills/` (project) or `~/.claude/skills/` (user). The `helix` **plugin** stays with `scripts/install_cli_agent_plugins.sh` (`claude plugin marketplace add` + `install`) — delegated, never duplicated | `~/.claude/skills` is populated on the host; `claude` 2.1.334 exposes `claude plugin` subcommands (marketplace, install, list, validate); the project seam is the pre-existing, tested one |
| OpenCode | symlink `skills/<name>` into `.opencode/skills/` (project) or `~/.opencode/skills` (user) | `~/.opencode/skills` exists on the host; opencode 2.3.2; project path per §11.4.228(D)(2). Runtime load **not** probed |
| Kimi, Qwen, Codex, Gemini, Cursor | **nothing is wired** — `mechanism=none` | their config dirs exist on the host but none of them has a skills/extension directory, so a path would be a guess. They get command shims from `scripts/generate_agent_prefix_commands.sh` (a different, CONFIG-ONLY seam) |

## Guarantees and refusal behaviour

- **Single canonical source, by reference.** Every link points into this
  repository (§11.4.228(B)(2)); no copy is ever made, so divergence is
  mechanically visible as a wrong `readlink`.
- **Idempotent.** A second `apply` reports `already-present` for every row and
  writes nothing — asserted by the test (`T4`), and the second run's tree
  snapshot is byte-identical.
- **Verify after write (§11.4.200).** After every write the link is re-read:
  it must still be a symlink, must point at the canonical source, must resolve,
  and a skill link must still carry `SKILL.md`; a Pi extension link must keep its
  `.ts`/`.js` suffix (Pi would not discover a suffix-less file). Anything else is
  reported `failed` — the installer never reports a success it did not observe.
- **Never clobbers.** A real file or directory at a link path is a CONFLICT: it
  is reported, left untouched, and the run exits 1.
- **No config files.** It never edits a platform config, so it never needs a
  config backup; the config seams stay with their owners.
- **Never hangs.** No TTY and no `--non-interactive`/`--yes` exits 2 immediately.
- **Empty is BLIND, not clean.** Zero platforms detected exits 4 and reports
  `detection-unsupported` per platform (§11.4.201).

## Exit codes

`0` pass (or `--off`/`--list`) · `1` a link failed or conflicted · `2` usage /
unreadable data / no-TTY · `4` BLIND (no platform detected).

## The host surface inventory (added 2026-12-05, CON-657)

The installer can only own what it can symlink. The rest of
`~/.pi/agent/extensions/` — and the whole `packages` array of
`~/.pi/agent/settings.json` — is other people's surface, so it is DECLARED here
rather than assumed:

| File | Declares |
| --- | --- |
| `extensions.tsv` | the registry: which extensions this repository ships, their canonical source and per-platform status |
| `host_pi_extensions.tsv` | every entry of the Pi extension directory: `managed-symlink` (ours) / `external-file` / `external-config-data`, each external row naming its owner and a reason |
| `host_pi_packages.tsv` | every registered Pi package, with an EVIDENCED capability (or `-` for not assessed) and an implementation role (`authoritative` / `superseded-by:<source>`) |
| `capabilities.tsv` | the capability x platform reachability matrix, with a re-runnable check per `REACHABLE` cell |

Enforced by `scripts/gates/cm_agent_extension_surface_complete.sh`: an
UNEXPLAINED entry is a FAIL; a managed entry that is not a verified symlink is a
FAIL; two LIVE implementations of one capability are a FAIL, or PENDING (exit 5)
when the duplicate is a recorded decision with a removal ticket. Capability cells
that cannot be reached are printed as `GAP` lines.

Counter change in the same revision: `relinked=` now moves (it was structurally
pinned at 0 — audit SC-08), and the five SUMMARY counters are disjoint.

Docs: `docs/scripts/cm_agent_extension_surface_complete.md`,
`docs/manuals/agent_extensions_manual.md`, `docs/faq/agent_extensions_faq.md`,
`docs/extensions/EXTENSIONS_CATALOG.md`.

### Reachability means MEASURED, not merely present (codegraph, 2026-12-07)

A declaration row can name a package that is installed and still be wrong about
the capability. The `npm:@henryqw/pi-codegraph` row (`codegraph-index`) was
re-measured because async runner stderr carried
`pi-codegraph: setup skipped. codegraph --version failed (timed out or killed)`,
which reads like an absent dependency. The measurement says otherwise:

| Check | Result |
| --- | --- |
| `pi list` | package registered, resolving to `~/.pi/agent/npm/node_modules/@henryqw/pi-codegraph` (v0.10.0) |
| `codegraph --version` via Pi's own `execCommand` | `code=0 killed=false`, 164 ms, stdout `1.6.4` |
| `codegraph` resolution on Pi's PATH | `/home/milosvasic/.local/bin/codegraph` -> `@colbymchenry/codegraph/npm-shim.js` |
| 20-way concurrent burst of that call | 0 failures, max 561 ms |

The warning is the extension's 10 s version probe being killed during a cold
multi-runner startup burst. It is NON-FATAL: the extension catches its own
`PrerequisitesError` and only `console.warn`s it (`codegraph.ts`, the
`session_start` catch), so the runner continues without the index. The four
runners that printed it were terminated together by SIGTERM
(`process-terminal.json`: `signal=SIGTERM`, `state=unknown`,
`reason=writer-close-unverified`) after ~8 minutes of real tool work, so their
failure has a different cause than the warning.

Consequences for anyone re-reading a row here: a package being PRESENT is not
the claim; the claim is that the capability's entry point exits 0 through the
path the platform actually uses. Where that is measurable, measure it and put
the measurement in the row. The residual risk is stated in the row itself - a
future startup burst can kill the probe again, and the row records reachability,
not probe latency.

## Honest gaps (tracked, not hidden)

1. **No platform runtime-load probe exists yet.** Every catalogue cell is
   `CONFIG-ONLY`: the installer proves the link is right, not that the agent
   loaded it. A per-platform probe is the §11.4.228(C)(3) obligation still owed.
2. **No `--remove`.** Un-wiring is a manual `rm` of a symlink; an unattended
   remover is deliberately not shipped until it is reviewed (§11.4.287 class).
3. **Kimi/Qwen/Codex/Gemini/Cursor have no verified skills dir**, so they are
   reported unsupported rather than guessed at.
4. **OpenCode skill loading is unprobed** (the directory exists; the loader is
   not exercised).

## Tests

```bash
bash tests/extensions/test_install_agent_extensions.sh            # 12 assertions
bash tests/extensions/test_install_agent_extensions_mutation.sh   # 3 paired §1.1 mutants
```

Both run against a `mktemp -d` fixture home and project; neither touches the real
`~/.pi`, `~/.claude` or `~/.config`.

## Docs

- `docs/guides/agent_extensions_installer.md` — operator guide (run it, read the
  report, wire a new platform, roll back)
- `docs/extensions/EXTENSIONS_CATALOG.md` — the catalogue with the per-platform
  compatibility matrix and liveness evidence
