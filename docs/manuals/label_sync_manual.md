# Label-Sync Manual — `scripts/label-sync/` (§11.4.182 labels + real-time sync)

**Revision:** 2
**Last modified:** 2026-12-07T17:42:50Z

## What this component is for

`scripts/label-sync/` implements the §11.4.182 **work-stream label** discipline: every agent session,
subagent and track carries a label naming *which track and branch*, *which alias* and *which model* is
answering, and that label is kept in sync with reality in real time rather than reconstructed later.

The label form is `(T<N>/<branch> - <alias>)`, extended by the 2026-07-26 mandate to
`(T<N>/<branch> - <alias> - <model> - <effort>)`. Older 3-field and 4-field forms remain valid during
migration; a field the execution path cannot resolve degrades **honestly to `?`** rather than being
guessed (§11.4.6).

| Piece | Role |
| --- | --- |
| `install_label_sync.sh` | The **auto-wiring installer** (§11.4.228(D) / §11.4.164 / §11.4.75). Merges the hook entries and the `statusLine` entry into a target Claude Code `settings.json`. Default is `--dry-run`. |
| `labelctl.sh` | Bash entry point. Builds the Go binaries `labelctl` and `label-busd` when missing **or stale**, then execs them. |
| `cmd/labelctl`, `cmd/label-busd` | The Go tools: the state machine and its event-bus daemon. |
| `hooks/label-sync-*.sh` | The hook scripts the installer wires: session start/prompt/stop/end, agent register, subagent start/stop, model + alias switch. |
| `adapters/` | Per-platform installers (aider, codex, crush, gemini, generic, kimi, opencode, qwen). |
| `render/statusline.sh` | The status line renderer. |

### The hooks the installer wires

| Claude Code event | Script |
| --- | --- |
| `SessionStart` | `hooks/label-sync-session-start.sh` |
| `UserPromptSubmit` | `hooks/label-sync-prompt.sh` |
| `PreToolUse (Agent\|Task)` | `hooks/label-sync-agent-register.sh` |
| `SubagentStart` | `hooks/label-sync-subagent-start.sh` |
| `SubagentStop` | `hooks/label-sync-subagent-stop.sh` |
| `Stop` | `hooks/label-sync-stop.sh` |
| `SessionEnd` | `hooks/label-sync-session-end.sh` |
| `PostModelSwitch` | `hooks/label-sync-model-switch.sh` (**opt-in**: `--with-model-switch`) |
| `statusLine` | `render/statusline.sh` (skipped with `--no-statusline`) |

The merge is **structural** (`jq`), **preserves** every existing key and hook, **never duplicates** (an
entry of ours is recognised by its script name, de-duplicated and refreshed in place), is **idempotent**
(apply × N ⇒ byte-identical file, no extra backup), writes a **backup** before the first change, and
**refuses** a settings file that is not valid JSON. A foreign `statusLine` is never clobbered.

## Prerequisites

- `bash`, `jq` (the installer's merge engine)
- **Go toolchain** for `labelctl` / `label-busd` — built on demand by `labelctl.sh` when the binary is
  missing or stale. The first invocation therefore takes as long as a Go build; subsequent runs reuse
  `bincache.sh`.
- A writable state directory. Default `$HOME/.local/state/constitution-label-sync`, overridable with
  `LABEL_SYNC_DIR`.
- For `install_label_sync.sh`: an existing (or creatable) `settings.json` at the chosen scope.

## Usage — the installer

```bash
install_label_sync.sh [--apply | --dry-run] [--platform claude|all]
                      [--scope project|user] [--project-root DIR]
                      [--home DIR | --config-dir DIR | --settings FILE]
                      [--constitution-root DIR] [--render-path FILE]
                      [--no-statusline] [--force-statusline] [--with-model-switch]
                      [--request-ledger PATH] [--other-settings FILE]...
                      [--allow-both-scopes] [--uninstall] [--brief]
```

| Flag | Effect |
| --- | --- |
| `--dry-run` | **The default.** Nothing is written; a unified diff is shown. |
| `--apply` | Write the merged settings (backup first). |
| `--scope project` | Target `<project-root>/.claude/settings.json`. Hook commands use `bash "$CLAUDE_PROJECT_DIR/<rel>/..."` when the constitution lives **inside** the project (portable, tracked, by reference per §11.4.28/§11.4.177), else absolute paths. |
| `--scope user` | Target `<config-dir>/settings.json` with absolute paths. |
| `--home DIR` | Treat `DIR` as `$HOME` for `--scope user` (tests use a temp dir; the process `$HOME` is never written). |
| `--platform all` | Also **reports** the platforms this installer does *not* wire (opencode / gemini / qwen: no Claude-style hook interface) — an honest SKIP, never a pretended install. |
| `--force-statusline` | In `--scope project`, wire the `statusLine` anyway. |
| `--with-model-switch` | Also wire `PostModelSwitch` (opt-in). |
| `--uninstall` | Remove our entries. |

### Example 1 — the dry run (safe, verified)

Always start here. This is the documented default and it writes nothing.

```bash
bash scripts/label-sync/install_label_sync.sh --dry-run
```

Executed on this checkout, exit code **0**, 88 lines of output. First line:

```
note: --scope project: statusLine NOT wired — a PROJECT-scope statusLine overrides every contributor's
personal statusLine. Pass --force-statusline to wire it anyway, or wire it per user (--scope user).
```

followed by a unified diff against `.claude/settings.json`, opening:

```
--- /home/milosvasic/Projects/constitution/.claude/settings.json (current)
+++ /home/milosvasic/Projects/constitution/.claude/settings.json (after)
@@ -5,11 +5,82 @@
```

**Read the diff before you `--apply`.** On this checkout the diff shows the installer would also
**rewrite** the existing `UserPromptSubmit` command from the portable
`bash "$CLAUDE_PROJECT_DIR/scripts/label-sync/hooks/label-sync-prompt.sh"` form to an absolute
`bash "/home/milosvasic/Projects/constitution/..."` form, and add the `SessionStart`, `SubagentStart`,
`SubagentStop`, `Stop` and `SessionEnd` entries. A dry run is the only way to see that substitution
before it lands.

## Usage — `labelctl`

```bash
bash scripts/label-sync/labelctl.sh <labelctl args...>   # e.g. list --text
bash scripts/label-sync/labelctl.sh busd [args]          # run the daemon
bash scripts/label-sync/labelctl.sh --build              # build only, print bin dir
bash scripts/label-sync/labelctl.sh --bin-dir            # print the bin dir, no build
```

`labelctl` commands: `register`, `update`, `heartbeat`, `unregister`, `reap`, `switch-alias`, `get`,
`list`, `snapshot`, `watch`, `verify`, `repair`, `label`.

### Example 2 — the command contract

```bash
bash scripts/label-sync/labelctl.sh --help
```

Executed, exit code **0**. It prints the full usage, including:

```
usage: labelctl [--dir DIR] [--lock-timeout D] <command> [flags]
...
ids: ^[A-Za-z0-9._:@/-]{1,160}$ (others: exit 1). --lock-timeout / LABEL_SYNC_LOCK_TIMEOUT
bounds the writer-lock wait (default 2s; timeout = exit 2).
exit: 0 ok, 1 finding/invalid, 2 cannot determine (never a pass)
```

### Example 3 — `verify` against a throwaway state dir

Use a temp `LABEL_SYNC_DIR` so you never mutate the operator's real state directory:

```bash
export LABEL_SYNC_DIR=$(mktemp -d)
bash scripts/label-sync/labelctl.sh verify
echo "rc=$?"
rm -rf "$LABEL_SYNC_DIR"
```

Executed on this checkout, exit code **0**:

```
labelctl verify: OK seq=0 dir=/mnt/DATA7TB/claude-tmp/tmp.ULxiAo87ao
```

`seq=0` is correct for a fresh directory: `verify` re-folds `base.json` + `events.jsonl` and reports the
sequence position it reached — zero events, zero seq. A **non-zero seq with a mismatch** is the real
finding shape.

### Example 4 — where the binaries live

```bash
bash scripts/label-sync/labelctl.sh --bin-dir
```

Executed, exit code **0**:

```
/home/milosvasic/.cache/constitution-label-sync/bin-4862bbb1
```

The build cache is keyed by a hash of the source tree, which is why the path is not a fixed name: a
different checkout or uncommitted source changes produces a different bin dir. `bincache.sh
ls_bin_stale` decides staleness on a different source tree or uncommitted/newer sources, which is what
makes every consuming project behave identically after a constitution pull with **no manual build step**.

## Exit codes

**`labelctl`:** `0` ok · `1` finding/invalid · `2` cannot determine (**never a pass**).

Note the §11.4.201 discipline encoded here: `2` is a distinct "the instrument could not decide" state. Do
not collapse it into `1`, and never into `0`.

**`install_label_sync.sh`:** `0` on success for both `--dry-run` and `--apply`. A settings file that is
not valid JSON is **refused** rather than merged.

## Failure modes

1. **First `labelctl` invocation is slow.** `labelctl.sh` builds `labelctl` and `label-busd` when the
   cached binary is missing or stale. A cold cache means a full Go build. This is expected, not a hang —
   subsequent runs reuse `bin-<hash>`.

2. **Wired hooks pointing at an absolute path break when the checkout moves.** The project-scope
   installer prefers `$CLAUDE_PROJECT_DIR`-relative commands *when the constitution lives inside the
   project*. When it does not, it writes absolute paths. If a checkout is relocated after `--apply`, the
   hooks keep pointing at the old absolute path — re-run the installer to refresh. This is visible in the
   dry-run diff (Example 1) before it bites.

3. **A foreign `statusLine` is never clobbered, and project-scope `statusLine` is not wired by default.**
   The `note:` on every project-scope dry run says why: a project-scope `statusLine` overrides every
   contributor's personal one. Use `--force-statusline` deliberately, or wire per user with
   `--scope user`.

4. **`--platform all` is a report, not an install.** Platforms without a Claude-style hook interface
   (opencode, gemini, qwen) are reported as an honest SKIP. A green run of `--platform all` does **not**
   mean those platforms were wired — use the `adapters/` installers for them.

5. **Lock contention.** `--lock-timeout` / `LABEL_SYNC_LOCK_TIMEOUT` bounds the writer-lock wait
   (default 2 s); a timeout exits **2**, i.e. "cannot determine", never a success.

6. **`?` in the label is not a bug.** An unresolved model or effort field degrades to `?` on purpose
   (§11.4.6): the execution path genuinely cannot report it there. Never "fix" it by hardcoding a value
   — that is the bluff the `?` exists to prevent.

## What this manual does not cover

- The **Go internals** of `labelctl` / `label-busd` (the state machine, the event bus, the fold). See
  `scripts/label-sync/cmd/`.
- The **per-platform adapters** under `adapters/` — each has its own installer and its own config
  surface.
- The **status line renderer's** formatting rules — see `render/statusline.sh`.
- How the label is *consumed* by the multitrack ruler and the agent-type label generator — see
  `docs/manuals/multitrack_manual.md` and §11.4.182/§11.4.231(F).

## Related

- `scripts/label-sync/install_label_sync.sh` — the auto-wiring installer (`--help` for the full contract)
- `scripts/label-sync/labelctl.sh` — the CLI entry point
- `scripts/label-sync/hooks/` — the hook scripts the installer wires
- `scripts/label-sync/adapters/install_adapters.sh` — per-platform wiring
- `scripts/label-sync/label-busd` — the state event-bus daemon
- `docs/manuals/multitrack_manual.md` — the track this label identifies
- `docs/guides/llm_alias_health_guide.md` — the alias layer the `<alias>` field names
