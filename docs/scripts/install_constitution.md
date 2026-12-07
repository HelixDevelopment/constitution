# install_constitution.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:48:16Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Flags](#flags)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The **full installer**: it adds (or updates) the Helix Constitution in a project as a git submodule at
`submodules/constitution`, then optionally lets an AI agent finish the wiring with the setup prompt.

Run it when: you want a project onboarded end to end — submodule added from a fallback list of upstreams, nested
submodules initialised, `setup.sh` run, `helix-deps.yaml` created, agent instruction files amended, an agent
dispatched to finish the work, and the whole thing verified.

For a minimal install, `scripts/install.sh` → `scripts/setup.sh` is enough. This script is the one with the
upstream table, the agent wiring, the backup/restore mechanism and the plan printer.

**Documented from source only — this script was not executed in this pass.** It is an installer: it clones, writes,
and can dispatch an agent. Per this documentation pass's rules it is read, not run.

## Prerequisites

- `bash` ≥ 4.4 and `git`. A non-bash shell re-executes the file under bash **only** when it can prove the file is
  the installer (a `…sh` path and the exact last line `main "$@" __helix_installer_eof__`); a piped
  `… | sh` gets an error and exit `2` instead.
- A **TTY**, unless `--non-interactive`. Questions are read from `/dev/tty` so `curl | bash` stays interactive.
  No TTY and no `--non-interactive` → exit `2`.
- `sha256sum` or `cksum` on `PATH` — **required** for the post-run "the agent never pushed" check. With neither, the
  run **fails closed** (refused).
- Optional: `claude` / `kimi` / `opencode` / `pi` for `--agent`.
- Env vars: agent credentials are handled for you — `ANTHROPIC_API_KEY` is **removed** from the agent's environment
  (native Claude accounts use `CLAUDE_CONFIG_DIR`). Secrets are never printed and never stored; a URL carrying a
  password is skipped.
- Permissions: not root, unless `--yes`.

## Usage examples

```bash
# Interactive, the published one-liner
curl -fsSL <RAW_URL> | bash

# Non-interactive, GitLab upstream, no agent
curl -fsSL <RAW_URL> | bash -s -- --upstream gitlab --non-interactive --agent none

# Read the full flag list (this is the authoritative source; the table below is a summary)
bash scripts/install_constitution.sh --help

# The curl one-liner for EVERY supported upstream, then exit
bash scripts/install_constitution.sh --print-snippets

# Print the full plan, write nothing
bash scripts/install_constitution.sh --project-root ~/Projects/thing --dry-run

# Read-only inspectors
bash scripts/install_constitution.sh --detect-agents --json
bash scripts/install_constitution.sh --detect-layout

# Undo the file changes of an install
bash scripts/install_constitution.sh --project-root ~/Projects/thing \
  --restore .constitution-install-backup/<stamp>
```

What you should see: a printed plan (in `--dry-run`, the whole thing), progress per stage, a report, and a verdict.
`--print-snippets` prints only the curl lines. `--detect-layout` prints one of
`none|standard|legacy|both|partial|inconsistent|constitution-repo` and exits.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Success |
| `1` | Failure |
| `2` | Usage; no TTY without `--non-interactive`; an insecure URL without `--allow-insecure-url`; a limit an agent cannot enforce (`--model`/`--effort` for `kimi`/`opencode`/`pi`); `--agent <number>` that resolves to nothing |
| `3` | Precondition blocked — including: the target **is** the constitution repository itself, a core tool is missing, a git call was not on the allow-list |
| `4` | The agent failed |
| `5` | Verification failed |
| `6` | The agent ran but its success is **UNVERIFIED** (`opencode`, `pi`: exit code only, no result event to read) |
| `130` / `143` | Interrupted (`SIGINT` / `SIGTERM`) |

The installer **never pushes**.

## Flags

| Flag | Effect |
| --- | --- |
| `--project-root DIR` | Project to install into (default: current directory) |
| `--upstream KEY` | `github` (default), `gitlab`, `gitlab-vasic`, `gitflic`, `gitverse`, `github-vasic`. Unreachable upstreams fall back to the next one |
| `--upstream-url URL` | Explicit clone URL, **repeatable**, tried in order; **replaces** the table. `http://` and `git://` refused unless `--allow-insecure-url` |
| `--allow-insecure-url` | Accept `http://` and `git://` upstream URLs (unauthenticated transport) |
| `--ssh` | Use SSH clone URLs from the table instead of HTTPS |
| `--ref REF` | Tag/branch/commit (default: newest `helixconstitution-v*` tag, else `main`) |
| `--agent ID\|none` | `claude`, `claudeN`, a provider alias, `kimi`, `opencode`, `pi` (default `none`) |
| `--allow-unrestricted-agent` | **Required** for `kimi`, `opencode`, `pi` — they run with their own default permissions (shell, file edits, network in the project directory) and the installer has no verified way to restrict them. Without it, `--non-interactive` refuses them (exit `3`); interactively a separate question asks (default **no**) |
| `--model M` | Agent model (default `sonnet`) — claude/claudeN/provider aliases only |
| `--effort E` | `low\|medium\|high\|xhigh\|max` (default `medium`) — same restriction |
| `--max-budget-usd N` | **TOTAL** spending cap, USD, `> 0` and `<= 50` (default `2`) |
| `--timeout-sec N` | Wall-clock limit per agent run, `1..86400` (default `1800`) |
| `--followups on\|off` | Run `docs/prompts/setup/followups/*.md` in the same session (default `off`) |
| `--decision-layer off\|shadow\|enforce` | Jev decision layer (default `off`) |
| `--edit-agent-docs on\|off` | Write the inheritance block into `CLAUDE.md`/`AGENTS.md` (default `on`) |
| `--register-hooks on\|off` | Allow the agent to register hooks in `.claude/settings.json` (default `off`) |
| `--run-setup on\|off` | Run `submodules/constitution/scripts/setup.sh` after adding (default `on`) |
| `--commit on\|off` | Commit the result locally (default `off`) |
| `--git-init` | Consent to `git init` when the directory is not a git repository |
| `--not-constitution-repo` | The project has its own `Constitution.md` and is **not** the constitution repository: skips only the heuristic self-checks. A repository whose history starts with the constitution's first commit, or whose remote is a known constitution upstream, is refused regardless |
| `--dry-run` | Print the full plan; write nothing |
| `--non-interactive` | Never ask; use flags and defaults |
| `--yes` | Allow running as root; skip the final confirmation |
| `--report-json FILE` | Also write the report to `FILE` |
| `--restore DIR` | Copy the files saved in a backup directory back into the project |
| `--detect-agents [--json]` | List detected agents and exit (read-only) |
| `--detect-layout` | Print the layout and exit (read-only) |
| `--print-snippets` | Print the curl one-liner for every upstream and exit |
| `--version`, `--help` | Version / this text |

`--flag value` and `--flag=value` are both accepted; a lone `--` ends the flags.

## Edge cases

- **Truncated download.** Everything lives in functions and the **last line** calls `main` with a sentinel
  (`main "$@" __helix_installer_eof__`); `main` refuses to run without it. A prefix either fails to parse or ends
  before that call, so nothing executes.
- **Never a destructive delete.** Every file it changes is first copied to
  `<project>/.constitution-install-backup/<stamp>/files/`. Leftovers of an interrupted run are **moved** into that
  backup, never deleted.
- **`--restore DIR` is deliberately narrow.** `DIR` must be a backup directly inside
  `.constitution-install-backup/`, owned by you, mode `700`, and not tracked by git. Entries under `.git/`,
  `constitution/`, `submodules/constitution/`, absolute paths and `..` segments are **skipped**, as is anything
  reached through a symlink.
- **Clone shape.** The constitution is cloned **blobless** (full commit history and tags, file contents fetched on
  demand); a server without partial-clone support gets a full clone.
- **`--max-budget-usd` is a TOTAL, not per follow-up.** Each follow-up gets what is left, computed from the
  `total_cost_usd` the agent reports. **If a run reports no cost**, the remainder cannot be tracked: each later
  follow-up then gets `N` again, so the worst case is `(1 + number of follow-ups) × N`. The installer says so when it
  happens.
- **"The agent never pushes" rests on three things**, and the script is honest about which is weakest: the prompt
  rules; a deny list of web tools and `git push` forms passed as `--permission-mode acceptEdits --disallowedTools`
  (never `--dangerously-skip-permissions`) — **whether `claude` enforces every form was not checked by a live run:
  UNCONFIRMED**; and a post-run check that fails the run (exit `5`) on any of: a new "update by push" reflog entry on
  any remote-tracking ref of the project or the constitution; a change in what any configured remote advertises
  (full `git ls-remote`: branches, tags, notes, every namespace, before and after); a remote-tracking ref that is new
  or moved with no fetch in its reflog (a push with reflogs off); a remote removed or renamed during the run; a
  remote whose `url`/`pushurl` changed.
- **Push-detection limits** (stated by the script, not detected): a push by URL to a remote that is not configured
  (or added during the run) which updates no tracking ref; a push to a repository other than the project and the
  constitution; a push the remote reverses before the second look; and somebody else's push during the run is a
  **false positive** (refused). The deny list covers `gh`, `glab`, `curl`, `wget`, but forge APIs reachable through
  other tools (python, node, ssh…) are **not** blocked — the post-run check is the backstop, with the limits above.
- **`curl -fsSL … | bash` and a redirected stdin.** Because questions come from `/dev/tty`, interactivity survives the
  pipe.
- **Signals.** `INT`/`TERM` are acted on when the foreground step ends (bash defers traps while a child runs): a long
  `git clone` is cut off by its own timeout, an agent is stopped at once.

## Internal behaviour

1. Refuse a non-bash shell unless it can prove this file is the installer; otherwise re-exec under bash.
2. Reset the inherited shell state (see `hi_reset_shell_state`), locate the project, parse flags.
3. Detect layout (`none|standard|legacy|both|partial|inconsistent|constitution-repo`) and refuse when the target is
   the constitution repository itself.
4. Build the upstream list (`--upstream` table or `--upstream-url`), probe with credentials stripped, fall back on
   unreachable entries.
5. Clone the constitution **blobless** at `--ref`, add it as `submodules/constitution`, initialise nested submodules.
6. Run `setup.sh` (`--run-setup on`), create `helix-deps.yaml` when missing, amend the agent instruction files
   (`--edit-agent-docs`), write the Jev decision layer config (`--decision-layer`).
7. Optionally dispatch the agent (`--agent`, `--model`, `--effort`, `--max-budget-usd`, `--timeout-sec`,
   `--followups`), then run the **no-push verification** (reflog + full `ls-remote` fingerprint comparison).
8. Optionally commit (`--commit`), write the report (`--report-json`), and remove the `ANTHROPIC_API_KEY` from the
   agent's environment throughout.

## Related scripts

- `scripts/install.sh` — the minimal one-liner; reaches `setup.sh` in bootstrap mode, nothing more.
- `scripts/setup.sh` — hook wiring + bootstrap (`docs/scripts/setup.md`); this installer runs it.
- `scripts/update_constitution.sh` — fast-forward-only update of an installed submodule
  (`docs/scripts/update_constitution.md`).
- `scripts/update.sh` — recursive rebase update of the whole tree (`docs/scripts/update.md`).
- `docs/prompts/setup/` — the setup prompt and `followups/` this installer can dispatch.

## Last verified

2026-12-04 — source read (2327 lines), `bash -n` clean, and the flag list and exit codes taken from the script's own
`hi_help` block (the same text `--help` prints):

```bash
$ bash -n scripts/install_constitution.sh && echo PARSE-OK
PARSE-OK

$ grep -n 'hi_help()' scripts/install_constitution.sh
172:hi_help() { # one single-quoted literal (no here-document: see hi_shell_state)
```

**Not executed** in this pass — it clones, writes files and can dispatch an agent. The read-only
subcommands (`--detect-layout`, `--detect-agents`, `--print-snippets`, `--help`) are safe to run anywhere and are
the recommended first contact with this script.
