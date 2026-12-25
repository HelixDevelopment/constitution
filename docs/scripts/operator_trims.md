# scripts/context/operator_trims.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-25 |
| Last modified | 2026-12-25T18:47:22Z |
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
| User-scope `CLAUDE.md` (the file the `~/.claude*/CLAUDE.md` links point at) | Replaces the fenced anchor list under `## Anchor index` with a four-line pointer to canon. Every other line stays. | `--claude-md` |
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
operator_trims.sh apply --claude-md --expect-plan /scratch/plan.json
operator_trims.sh apply --plugins --alias claude1 --disable-plugin some-plugin@marketplace
operator_trims.sh list
operator_trims.sh undo --backup 20261225T101500Z-1a2b3c4d
```
`--expect-plan FILE` refuses when a file to be written is not in the saved plan or changed after it.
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
  at the real file. A failure after the first write rolls the earlier writes back from the verified backup.
- `undo` checks every backup hash first. A file that equals the applied version is restored; one that equals the original
  is left alone (a second undo is a no-op); anything else is refused with the first differing line, and nothing is written.
- Settings are edited by replacing `true` with `false` for the one matching key, then re-parsed and compared with the
  intended object, so formatting and every other byte stay. A duplicate key or a key found twice is a refusal.
- `OPERATOR_TRIMS_FAULT` (backup-corrupt, write-corrupt, write-fail-second) works only with `OPERATOR_TRIMS_TESTING=1`; the tests use it for the refusal paths.
- The saved size of the `CLAUDE.md` trim is per session; the same file is loaded by every alias that links to it.

## Internal behaviour
`operator_trims.sh` is a thin wrapper that runs `operator_trims.py` (`OPERATOR_TRIMS_PY` selects another copy for mutation tests).
The engine discovers `~/.claude` and `~/.claude-*`, groups files by real path, builds the plan, and for `apply` builds the
changes in memory, backs up, then writes. Real operator files are never touched by tests: they run on fixture HOMEs.

## Related scripts
`scripts/context/session_usage.py` (measures before and after), `tests/context/test_operator_trims.sh`,
`tests/context/test_operator_trims_mutation.sh`, `docs/scripts/operator_trims_py.md`.

## Last verified
See `docs/qa/ctx_wp11/` for the RED run, the GREEN run, the mutation result and the read-only plan against the operator's real files.
