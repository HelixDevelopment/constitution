# Constitution Command Manual — `scripts/constitution_cmd/`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:39:28Z |
| Status | active (release 2, workstream E2) |
| Status summary | Reference for the single engine behind the `/constitution` command family: subcommand table, argument intake, exit codes, timeouts, redaction, interactive routes, and the constraints it enforces on itself. |
| Authority | The script governs. §11.4.28 (resolver), §11.4.287 (safe delete), §11.4.202 (reporting), §11.4.272 (skill activation), §11.4.228 (extension lifecycle), §11.4.10 (credentials), §11.4.18 (script documentation). Where this document and the script disagree, the script is right and this document is wrong. |
| Scope | Universal (§11.4.17). The engine carries no project literal; it locates the constitution tree from its own path. |
| Measured | 2026-12-04, read off `scripts/constitution_cmd/constitution_cmd.sh` and `scripts/constitution_cmd/args_file_read.py`. |
| Twins | `.html` / `.pdf` not produced: the formats-export switch ships `false` (§11.4.106(E)). |

## Table of contents

- [Purpose](#purpose)
- [Invocation](#invocation)
- [Subcommand table](#subcommand-table)
- [Argument intake](#argument-intake)
  - [`--args-file`](#--args-file)
- [Exit codes](#exit-codes)
- [Timeouts](#timeouts)
- [Interactive routes](#interactive-routes)
- [Security posture](#security-posture)
- [Side-effects](#side-effects)
- [Dependencies](#dependencies)
- [Companion documents](#companion-documents)


## Purpose

`constitution_cmd.sh` is the **one** engine behind every surface of the `/constitution` command
family:

- bare `/constitution` — via `skills/constitution`
- `/helix:constitution` — via the generated plugin command
- generated shims for Gemini, Qwen and Codex

Each of those surfaces is a thin wrapper. The behaviour, the argument validation and the exit codes
live here once, so the surfaces cannot drift apart. A wrapper that reimplemented a subcommand would
be a second engine, and the two would disagree within a release.

The command is a **dispatcher**, not a reimplementation: almost every subcommand delegates to a
sibling engine (`scripts/update_constitution.sh`, `scripts/reporting/report_item.sh`,
`scripts/skill_activation/skill_activate.sh`, `scripts/constitution_ext/constitution_ext.sh`,
`scripts/jev/jev-status.sh`). Writes happen only through those tools.

## Invocation

```text
constitution_cmd.sh <subcommand> [args]
constitution_cmd.sh --args-file PATH
```

- A **single string argument** is split on blanks, so a wrapper may pass the whole user line as one
  word.
- **`--args-file PATH`** is the safe path for free text. The agent writes the user's text to a file
  with its file-write tool, so the text never becomes part of a shell command and no heredoc
  delimiter exists to break out of. See [Argument intake](#argument-intake).

## Subcommand table

| Subcommand | What it does | Delegates to |
| --- | --- | --- |
| `status` | layout, pinned version, latest local release tag, Jev state | own + `jev-status.sh` |
| `update [--check\|--dry-run] [--ref REF]` | report whether an update exists. `--check` is the **default**; nothing here ever applies an update | `scripts/update_constitution.sh` |
| `doctor` | read-only diagnosis: layout, registry row, shims, drift, skill link, hooks, collisions with user `/constitution` commands | own (writes a throw-away tree under `mktemp`) |
| `anchors <N>` | print the block of anchor `11.4.<N>` from `Constitution.md`. `N` must match `^[0-9]{1,3}(\.[0-9]+)?$` | own (output bounded) |
| `gates [list]` | list the `cm_*` gates | own |
| `gates run <name\|CM-NAME>` | run one gate under a timeout | the gate |
| `report\|issue\|bug\|task\|feature <text>` | create a tracked workable item (§11.4.202 / §11.4.213) | `scripts/reporting/report_item.sh` |
| `skills [list\|status]` | skill activation surface | `scripts/skill_activation/skill_activate.sh` |
| `extensions <list\|info\|add\|remove\|adopt-install\|enable\|disable\|verify\|lock\|catalog\|wire\|unwire\|doctor\|validate> [args]` | extension lifecycle (§11.4.228) | `scripts/constitution_ext/constitution_ext.sh` |
| `wiring <inventory\|check>` | read-only: what constitution wiring exists / does every ledger row still classify as ours. Exit 1 = not ok. Also spelled `--inventory` / `--check` | own |
| `install-extension <src>` | alias of `extensions add <src>` | `constitution_ext.sh` |
| `jev` | decision-layer status | `scripts/jev/jev-status.sh --no-validate` |
| `release-notes` | head of `CHANGELOG.md` | own |
| `help` | usage | own |

`extensions update` is **not implemented** and says so: the extension engine has no update command,
because changing a version is remove-then-add. It returns 2 rather than pretending.

## Argument intake

Two rules, both enforced before any subcommand runs:

1. **Control characters are refused** in every argument. A control character in a dispatcher's
   argv is either a mistake or an injection attempt; there is no third case worth supporting.
2. Every argument is validated against an allow-list. There is **no `eval`** anywhere in the
   dispatcher.

### `--args-file`

The path must be **exactly** `<dir>/constitution_args_<id>.txt` where:

- `dir` is `/tmp` or `$TMPDIR`, absolute, with no extra components and no `..`
- `id` matches `[a-z0-9]{8,64}`

`args_file_read.py` performs the verification and the deletion: an fd-relative `O_NOFOLLOW` open, a
check that it is a regular file with exactly one link, that the owner is the caller, a size cap, and
a same-inode check. It deletes only that one verified file. At most **8000 characters** are used;
longer input is refused with exit 2.

The file is deleted after use. Nothing else in the directory is touched.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | the subcommand succeeded |
| `1` | failure, or the requested thing was not found |
| `2` | usage error, or an argument was rejected (control characters, bad `anchors N`, unimplemented subcommand) |
| `3` | a **delegated tool is unavailable** (missing script, missing helper, no controlling terminal for an interactive route) |
| `124` | a delegated tool **timed out** |

`3` and `124` exist so a caller can tell "the tool is not installed here" from "the tool failed" and
from "the tool is still running somewhere". A single non-zero code would make those three
indistinguishable, and the remedies differ completely.

## Timeouts

| Variable | Range | Default | Covers |
| --- | --- | --- | --- |
| `CONSTITUTION_CMD_GATE_TIMEOUT` | 1..600 s | 120 | one `gates run` |
| `CONSTITUTION_CMD_EXT_TIMEOUT` | 1..600 s | 300 | every `extensions` subcommand |
| `CONSTITUTION_CMD_USER_HOME` | — | `$HOME` | read-only; used to look for user `/constitution` commands when detecting collisions |

If `timeout` is not installed, the delegated command runs unbounded — that is a degraded mode, not
a silent success, and it is the only branch where the budget does not apply.

## Interactive routes

`extensions add`, `install-extension`, `extensions enable` and `extensions adopt-install` always
reach an engine prompt on `/dev/tty`. The dispatcher **never forwards `--yes`**, so a caller cannot
consent on the operator's behalf.

- They run under `timeout --foreground`, so `timeout` and its child stay in the terminal's
  foreground process group and a prompt that reads `/dev/tty` is not stopped by `SIGTTIN`. Without
  `--foreground` the prompt was displayed and the answer never read — a measured defect, not a
  theoretical one.
- **Without a controlling terminal they refuse at once with exit 3.** They do not hang, and they do
  not proceed with a default.

## Security posture

| Property | How |
| --- | --- |
| No `eval` | arguments are never re-parsed as code |
| Allow-listed arguments | unknown shapes are refused before dispatch |
| Control characters refused | exit 2, with the reason on stderr |
| Credential-shape redaction | all delegated output passes through a redactor before it reaches the caller's transcript: private-key blocks, `AIza…`, URL userinfo, `ghp_/gho_/ghu_/ghs_/ghr_`, `github_pat_`, `glpat-`, `sk-`, `AKIA…`, `xox[bap]-`, `Bearer <token>`, `TOKEN=`/`SECRET=`/`PASSWORD=`/`API_KEY=` assignments, `sk_live`/`sk_test`/`pk_live`/`rk_live` (§11.4.10) |
| Size-bounded output | delegated output is capped so one runaway tool cannot flood a session |
| Git-environment hermeticity | the caller's repository-locating `GIT_*` variables are cleared first, so the tree measured is the one on disk, not the one the calling shell happened to be inside |

## Side-effects

None of its own. `doctor` writes a throw-away tree under `mktemp` and removes it with `safe_rm_rf`
(§11.4.287). Every other write happens inside a delegated tool. The dispatcher makes no network
request of its own; `update` may fetch, because the delegated script chooses to.

## Dependencies

`bash`, `awk`, `git` (optional), coreutils, and `scripts/lib/constitution_layout.sh` for layout
resolution. `--args-file` additionally needs `python3`.

## Companion documents

Task-oriented walkthrough: [`../guides/constitution_command_guide.md`](../guides/constitution_command_guide.md).
Real questions: [`../faq/constitution_command_faq.md`](../faq/constitution_command_faq.md).
