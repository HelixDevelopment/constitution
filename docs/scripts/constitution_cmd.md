# constitution_cmd.sh — the one engine behind the `/constitution` command family

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:18:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The single implementation behind every surface of the command family: bare `/constitution` through
`skills/constitution`, `/helix:constitution` through the generated plugin command, and the generated
shims for other CLIs. Release 2, workstream E2. Every front end delegates here, so the behaviour cannot
differ per platform.

Subcommands: `status`, `update [--check|--dry-run] [--ref REF]`, `doctor`, `anchors <N>`,
`gates [list]` / `gates run <name>`, `report|issue|bug|task|feature <text>`, `skills`,
`extensions <…>`, `wiring <inventory|check>`, `install-extension <src>`.

## Prerequisites

`bash`, `python3` (for `--args-file` and for delegating subcommands), and the delegated scripts under
`scripts/` — `update_constitution.sh`, `reporting/report_item.sh`, `skill_activation/skill_activate.sh`
and `constitution_ext/constitution_ext.sh`. A controlling terminal for the interactive paths.

## Usage examples

```bash
bash scripts/constitution_cmd/constitution_cmd.sh status
bash scripts/constitution_cmd/constitution_cmd.sh anchors 288
bash scripts/constitution_cmd/constitution_cmd.sh gates run CM-DOC-REACHABILITY
bash scripts/constitution_cmd/constitution_cmd.sh --args-file /tmp/constitution_args_ab12cd34.txt
```

A single string argument is split on blanks, so an agent that only has one argument slot can still pass
a full command line.

## Edge cases

**`--args-file` is a hardened input path, not a convenience.** The file must be
`/tmp/constitution_args_<[a-z0-9]{8,64}>.txt` (or the same shape under `$TMPDIR`), is read through
`args_file_read.py` (regular file, single link, owned by the effective uid, opened `O_NOFOLLOW`), is
**deleted after use**, and its content is refused if longer than 8000 characters or if it contains any
control character. The id is unpredictable precisely so one agent cannot feed another agent's command.

**`update` never applies anything.** `--check` is the default and nothing in this script applies an
update; the delegated `update_constitution.sh` is meant to be run directly for that. The delegated
script may fetch — that is its choice, not this dispatcher's.

**A missing delegated tool returns `3`, not `1`.** `need_tool` distinguishes "this subcommand is
unavailable in this checkout" from "the subcommand ran and failed", so a caller can degrade honestly.

**Usage errors return `2`.** Arity, an invalid `--ref`, and control characters in arguments are all
usage-class refusals, kept separate from runtime failure.

**`anchors <N>` prints a bounded block.** The number must be `^[0-9]{1,3}(\.[0-9]+)?$` and the output is
capped, so an accidental huge range cannot flood a session's context.

## Internal behaviour

Argument parsing handles either a single split string or the `--args-file` path, then a `case` dispatches
on the subcommand. Read-only subcommands (`status`, `doctor`, `anchors`, `gates list`, `wiring`) run
in-process; anything that mutates or belongs to another tool delegates by `exec`-style invocation of the
owning script rather than re-implementing it. `die` writes the reason to stderr and the dispatcher maps
each refusal class onto the exit code listed above.

## Related scripts

`args_file_read.py` (the hardened args-file reader) · `scripts/update_constitution.sh` ·
`scripts/reporting/report_item.sh` · `scripts/skill_activation/skill_activate.sh` ·
`scripts/constitution_ext/constitution_ext.sh`.

## Last verified

2026-11-24.
