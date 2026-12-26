# scripts/context/operator_trims.sh

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-25 |
| Last modified | 2026-12-26T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Output](#output)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
WP11 of the context-efficiency plan (`docs/superpowers/plans/2026-12-24-context-efficiency.md`). The operator
approved applying three trims to their own configuration, with timestamped backups and an undo command. This tool
is the mechanism: `plan` measures, `apply` writes only after a verified backup, `undo` restores. It never prints file
content or setting values. Tokens are estimates (bytes / 4).

Targets:

| Target | What `apply` does | Opt-in |
| --- | --- | --- |
| User-scope `CLAUDE.md` (the file the `~/.claude*/CLAUDE.md` links point at) | Replaces ONLY the fenced anchor list under `## Anchor index` with a short pointer to canon; refuses unless the text between the heading and the fence is exactly the known intro (so a rule placed there is never deleted) and the heading is unique. The three intro lines and the list are replaced by the pointer; every other line stays. | `--claude-md --file PATH` (PATH must be one file the plan lists) |
| Plugin enablement in per-alias `settings.json` | Flips `enabledPlugins.<name>` from true to false for the named plugins in the named aliases. Plugin files are never edited. | `--plugins --alias A ...` or `--all-aliases`, plus `--disable-plugin NAME@MARKETPLACE` |
| Hook texts | Not possible: no setting reduces a hook's output text. `plan` reports command lengths; `apply --hooks` refuses. | none |

`plan` also reports which enabled plugins add skill, agent, command, MCP and hook surface (`listing_bytes_est` is
the name plus description text of skills, agents and commands; MCP tool schemas are not measured) and which are named
by the project (`KEEP`: text under `<project>/.claude`, `CLAUDE.md` or `AGENTS.md` names the plugin; this over-detects
on purpose). Use of a plugin is not measured; the report says `UNCONFIRMED`.

## Prerequisites
`bash`, `python3` (standard library only). No network, no model call. `nice -n 15` is applied by the callers in the tests.

## Usage examples
```bash
operator_trims.sh plan --project-root "$PWD"                  # read-only report
operator_trims.sh plan --json --save /scratch/plan.json       # also keep the proposal
operator_trims.sh apply --claude-md --file ~/.claude-shared/CLAUDE.md --expect-plan /scratch/plan.json
operator_trims.sh apply --plugins --alias claude1 --disable-plugin some-plugin@marketplace
operator_trims.sh list
operator_trims.sh undo --backup 20261225T101500Z-1a2b3c4d
```
`--expect-plan FILE` refuses when a file to be written is not in the saved plan or changed after it. Without it, `apply` prints a loud WARNING on stderr: the plan is then computed just now, so close running sessions first and prefer `--expect-plan` on the real HOME.
Backups live in `$HELIX_TRIMS_BACKUP_ROOT` (default `$HOME/.helix-operator-trims`): directory mode 0700, files 0600,
a manifest with sha256 of every before and after copy, and `manifest.sha256`.

## Output
Text or `--json`. Paths are shown with `~`. Aliases that share one file through a link are listed together
(the user-scope `CLAUDE.md` is one file for every alias that links to it). `apply` prints the backup directory and the
exact undo command.

## Exit codes
| Code | Meaning |
| --- | --- |
| 0 | done, or nothing to do (already trimmed) |
| 1 | refused: unknown or kept plugin, target not in the proposal or changed after it, odd content inside the anchor fence, backup not byte-identical, unusable backup root, write that did not verify, undo of a changed file or a tampered backup or manifest |
| 2 | could not measure or bad usage: no HOME, nothing found, `undo` without `--backup` |

## Edge cases
- `apply` refuses before the first write when any selected target is in doubt; it never trims part of a selection.
- Writes go through a temp file in the target's directory, are verified (hash and mode), then renamed; links keep pointing
  at the real file. ANY failure after the first write (refusal, OSError, interrupt, SIGTERM, SIGHUP) rolls every touched target back, per target, from the verified backup; the backup id and each target's final state (`untouched`, `original (not changed)`, `rolled back to original`, `left as is (changed by someone else; original is in the backup)`, or `STILL CHANGED - restore with: undo --backup ID`) are always printed.
- Termination signals: the first SIGTERM, SIGHUP or SIGINT during `apply` stops the writing and switches all three to ignored, so signals arriving together cannot interrupt the rollback. Once the last target is written they stay ignored; if the applied marker then cannot be written, the command still exits 0 and says the targets ARE changed and how to undo.
- The backup manifest is written once, before the first target is touched, and never rewritten; "applied" is a separate marker file, so `undo` works after a completed apply.
- A project that cannot be checked (`--project-root` missing or mistyped, a project file or directory unreadable or too large, a special file such as a FIFO, a broken `.claude` link) keeps the plugin: fail closed. Linked directories under `.claude` are followed (with a loop guard). A dotted name (`a.b`) is also matched as `mcp__plugin_a_b_`. Both spellings of a plugin's tool prefix (`mcp__plugin_a-b_` and `mcp__plugin_a_b_`) count as naming it.
- A selected settings file that is unreadable (including with `--all-aliases`) is a refusal naming the aliases, never skipped. A directory or file that is not writable is refused before the backup is made.
- `plan --json` carries no hook matcher, event name or setting value, only a command byte count.
- `undo` checks every backup hash first. A file that equals the applied version is restored; one that equals the original
  is left alone (a second undo is a no-op); anything else is refused with the first differing line, and nothing is written.
- Settings are edited by replacing `true` with `false` for the one matching key, then re-parsed and compared with the
  intended object, so formatting and every other byte stay. A duplicate key or a key found twice is a refusal.
- `OPERATOR_TRIMS_FAULT` (backup-corrupt, write-corrupt, write-fail-second, oserror-mkstemp, interrupt-second, rollback-fail, touch-before-write, edit-first-then-fail-second, rollback-fail-third, stat-vanish-rollback, signal-in-rollback, multisig-second, sighup-second, interrupt-after-rename, marker-fail) works only with `OPERATOR_TRIMS_TESTING=1`; the tests use it for the refusal paths.
- The saved size of the `CLAUDE.md` trim is per session; the same file is loaded by every alias that links to it.

## Known limits (not fixed in this change)
- Hard links and ACLs on a target are not preserved or detected (review F10); the temp file and the target's directory are fsynced, but the new backup directories are not, so power loss during apply is not fully covered (F14); a settings.json that a running session rewrites between plan and apply is only caught by the pre-rename hash check, not locked (F13).

## Internal behaviour
`operator_trims.sh` is a thin wrapper that runs `operator_trims.py` (`OPERATOR_TRIMS_PY` selects another copy for mutation tests).
The engine discovers `~/.claude` and `~/.claude-*`, groups files by real path, builds the plan, and for `apply` builds the
changes in memory, backs up, then writes. Real operator files are never touched by tests: they run on fixture HOMEs.

## Related scripts
`scripts/context/session_usage.py` (measures before and after), `tests/context/test_operator_trims.sh`,
`tests/context/test_operator_trims_mutation.sh`, `docs/scripts/operator_trims_py.md`.

## Last verified
See `docs/qa/ctx_wp11/` for the RED run, the GREEN run, the mutation result and the read-only plan against the operator's real files.
