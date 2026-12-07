# install_action_prefix.sh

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
- [Edge cases — the safety design, which is most of this script](#edge-cases-the-safety-design-which-is-most-of-this-script)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Idempotent installer that wires the universal **`ACTION_NAME ::` prompt-prefix system** (§11.4.140) into a consuming
project. It does two things:

1. registers the Claude Code **`UserPromptSubmit` hook** in the project's `.claude/settings.json`, referencing the
   constitution's hook **by reference — never copying it** (§11.4.80);
2. **regenerates the per-agent slash commands** via `scripts/generate_agent_prefix_commands.sh`.

Run it when: a project that includes the constitution should get the action-prefix system out of the box (the
§11.4.75 install seam), or after the registry changed. Re-running is safe and idempotent — the hook entry is added
once.

Usually invoked for you by `scripts/post_update_hook.sh` (STEP 4b) and by `scripts/setup.sh`.

**What it edits:** one file, `<project>/.claude/settings.json`, plus a one-time original backup
`<project>/.claude/settings.json.bak`, plus the generated command tree under `actions/generated/<agent>/`.

## Prerequisites

- `bash` 4.x+, and **`jq` OR `python3`** — one is required to edit `settings.json` safely. Neither → exit `1` with
  `need jq OR python3 to edit settings.json safely` and `settings.json left UNCHANGED`.
- The hook must exist: `<constitution>/scripts/hooks/action_prefix_expand.sh`. The script `chmod +x`es it if needed and
  exits `1` when it is missing.
- Optional: `<constitution>/scripts/generate_agent_prefix_commands.sh` (best-effort; its absence or a warning does not
  fail the run).
- Write permission on `<project>/.claude/` (or on the project root, to create it).
- Env vars (NAMES only): `HELIX_ACTION_REGISTRY` — optional registry override, forwarded to the generator (this
  script does not read the registry itself).
- **No positional flags.** The only argument is the project root: `$1`, default `$PWD`. There is **no `--help`**.

## Usage examples

```bash
# From the consuming project root
bash constitution/scripts/install_action_prefix.sh

# An explicit project root (the only accepted argument)
bash constitution/scripts/install_action_prefix.sh /path/to/project

# Re-run after the action registry changed — idempotent, the hook entry is not duplicated
bash constitution/scripts/install_action_prefix.sh

# A registry outside the constitution
HELIX_ACTION_REGISTRY=/path/to/registry.yaml bash constitution/scripts/install_action_prefix.sh
```

What you should see (all three lines go to **stderr**):

```text
install_action_prefix: wired UserPromptSubmit hook -> <relative-or-abs path to action_prefix_expand.sh>
install_action_prefix:   settings: <project>/.claude/settings.json (original backup: <project>/.claude/settings.json.bak)
install_action_prefix: done.
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Hook wired (or already present) and settings committed |
| `1` | Any refusal or failure — see the list below |
| `130` / `143` | `INT` / `TERM` |

There is **no exit `2`**: this script does not distinguish usage errors from failures, because it has no flags. Every
`exit 1` path leaves `settings.json` **unchanged** unless stated otherwise.

The `1` paths, each with its own message:

- the hook file does not exist;
- any of `.claude`, `settings.json`, `settings.json.bak`, `settings.json.tmp` resolves **outside the project**;
- `settings.json` is a directory (or a symlink to one);
- a UTF-8 BOM at the start of `settings.json`;
- `settings.json` is not exactly one JSON object with a well-formed `hooks` structure and finite numbers;
- the `jq` merge or the `python3` merge failed;
- neither `jq` nor `python3` is available;
- a `mktemp`/`cp`/`chmod`/`mv` step failed.

## Edge cases — the safety design, which is most of this script

- **Validate and merge FIRST, write second.** The merged, verified document is built in a temp file. `settings.json`
  and `.bak` are written **only after** validation succeeded — so a refused run writes nothing at all, not even a
  backup.
- **The `.bak` is ORIGINAL-PRESERVING.** It is created **once** from the pre-install `settings.json` and never
  overwritten by later runs. To refresh it, delete it by hand.
- **Never written through.** Every file the script creates is a fresh `mktemp` inode renamed into place (`mv -f`).
  Rename replaces the directory entry; it never follows or truncates the old inode. This is also why a hard-linked
  `settings.json` is safe: the other links keep the old content (the script says so with a `WARNING`, so you know they
  are now stale).
- **A symlinked `settings.json`** is replaced by a **regular file** (with a warning). The link's target keeps its old
  content.
- **A read-only (`0444`) `settings.json` is still rewritten** and keeps its `0444` mode — `rename` needs only the
  *directory* to be writable. An **existing** file keeps its own mode (`stat -L`, so a symlink to a `0644` file yields
  `644`); a **new** file gets `0666 & ~umask & ~022` — at most `0644`, never group/other writable. A newly created
  `.claude` directory is created without group/other write, regardless of the ambient umask.
- **Containment before any write.** `.claude`, `settings.json`, `.bak` and `.tmp` must all resolve (symlinks followed,
  may not exist yet) strictly inside the project — else `REFUSED, nothing written`.
- **BOM refused on both paths.** `jq` would accept a UTF-8 BOM and Python's strict parser would not; the script
  refuses it up front with a clear message so the two code paths cannot disagree.
- **One JSON object, strictly.** Empty, whitespace, `null`, an array, several concatenated documents, `NaN`/`Infinity`,
  or a malformed `hooks` structure is refused on **both** the `jq` and the `python3` path.
- **Numbers are preserved textually.** The `python3` path carries numbers as marker strings holding their **original
  token** and swaps them back after dumping, so `1e400`, `1e-400`, `1.0000000000000000001` and `1.5e3` round-trip
  unchanged — matching the `jq` path. The merged output is then **strictly re-parsed** and compared with the in-memory
  merge result; a mismatch is refused as an internal error.
- **`python3 -I`** is used, so neither the current directory nor `PYTHONPATH` is on `sys.path` and a `json.py` sitting
  next to the caller cannot replace the standard module.
- **Idempotent matching.** The hook group is added only when **no existing** `hooks.UserPromptSubmit[].hooks[].command`
  already equals the computed command string. The command is single-quoted only when it holds characters outside a safe
  set, so existing installs with a plain path still match and are not duplicated.
- **By reference, not by copy.** When the constitution lives under the project, the hook command is the **relative**
  path from the project root; otherwise it is absolute. Either way the hook file is never copied into the project.
- **Signals.** Temp files the script created are removed on `EXIT`, `TERM` and `INT` (tracked paths only, never a
  glob). A signal is acted on after the foreground child (`jq`/`python3`) finishes. `kill -9` cannot be handled and may
  leave `.settings.new.*` / `.settings.bak.*` / `.settings.seed.*` behind.
- **KNOWN LIMIT (TOCTOU), stated by the script itself:** containment and link-count checks run **before** the writes;
  a local attacker able to swap a path component between check and use is **not** defended against (no
  `openat`/`O_NOFOLLOW` chain in shell). The fresh-inode-plus-rename discipline is what bounds the damage.
- **The slash-command regeneration is best-effort.** If `generate_agent_prefix_commands.sh` is missing, not
  executable, or returns non-zero, the run prints a warning and still exits `0` — the hook is the primary deliverable
  and it has already landed.

## Internal behaviour

1. `hi_reset_shell_state` when the file is **run** (not sourced): shell options and `IFS` from the caller are reset, so
   `bash -e`, `bash -o posix`, `CDPATH`, `TMOUT`, `GLOBIGNORE` handed down cannot change what the script decides.
2. Locate `self_dir`, `const_root`, and `project_root` (`$1`, default `$PWD`, resolved physically).
3. Compute `hook_abs` = `<const>/scripts/hooks/action_prefix_expand.sh`; `chmod +x` it; exit `1` if missing.
4. Compute `hook_cmd`: relative to the project when the constitution is under it, else absolute; single-quote if
   needed.
5. **Containment checks** for `.claude`, `settings.json`, `.bak`, `.tmp`; refuse if `settings.json` is a directory;
   create a new `.claude` with a restricted umask.
6. Warn on a symlinked or hard-linked `settings.json`.
7. Install `EXIT`/`TERM`/`INT` cleanup for the tracked temp paths; compute `new_mode`.
8. If `settings.json` is absent, seed `{}` via a fresh inode.
9. Refuse a UTF-8 BOM.
10. **Merge** with `jq` (a validating program that also checks the hook is present afterwards) or `python3` (isolated,
    numeric-preserving, strictly round-tripping) into `$NEW_TMP`. Nothing else is written yet.
11. Create `.bak` **once** (if absent) from the pre-install file; commit by `chmod` + `mv -f` into place.
12. Best-effort regenerate the per-agent slash commands (`env -u HELIX_ACTION_OUT_ROOT`).
13. Print the three confirmation lines to stderr.

## Related scripts

- `scripts/action_prefix_lib.sh` — the parsing/expansion engine this installer wires. `docs/scripts/action_prefix_lib.md`.
- `scripts/hooks/action_prefix_expand.sh` — the `UserPromptSubmit` hook that gets registered.
- `scripts/generate_agent_prefix_commands.sh` — regenerates the per-agent slash commands.
- `scripts/post_update_hook.sh` (STEP 4b) — invokes this on every propagation.
- `scripts/setup.sh` — the install seam; `scripts/install_cli_agent_plugins.sh` shares the identical
  `hi_reset_shell_state` block.
- `actions/registry.yaml` — the action registry (47 KB) the hook reads.
- §11.4.140 (mandate), §11.4.75 (out-of-the-box install), §11.4.80 (inherit by reference), §11.4.28 (decoupling),
  §11.4.67 (parse-clean).

## Last verified

2026-12-04 — `bash -n` clean; the script was **not executed** in this pass, because it edits a project's
`.claude/settings.json`. Its full exit surface was read from source:

```bash
$ bash -n scripts/install_action_prefix.sh && echo PARSE-OK
PARSE-OK

$ grep -c 'exit 1' scripts/install_action_prefix.sh
17
$ grep -c 'exit 2' scripts/install_action_prefix.sh
0
```

Confirmation that its dependencies exist in this tree:

```bash
$ ls -l scripts/hooks/action_prefix_expand.sh scripts/generate_agent_prefix_commands.sh
-rwxrwxr-x 1 … 8873 … scripts/hooks/action_prefix_expand.sh
-rwxrwxr-x 1 … 23911 … scripts/generate_agent_prefix_commands.sh
```

To verify safely, run it against a throwaway project copy and inspect `.claude/settings.json` plus
`.claude/settings.json.bak`; a second run must leave both byte-identical apart from nothing at all (idempotence).
