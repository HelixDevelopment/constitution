# Hooks Manual — `scripts/hooks/` (PreToolUse guards, git-native hooks, exit contracts)

| Field | Value |
| --- | --- |
| Revision | 6 |
| Created | 2026-12-04 |
| Last modified | 2026-12-19T12:00:00Z |
| Status | active |

## Table of contents

- [1. Purpose](#1-purpose)
- [2. Two families](#2-two-families)
- [3. PreToolUse exit contract (identical for every guard)](#3-pretooluse-exit-contract-identical-for-every-guard)
- [4. Guard inventory](#4-guard-inventory)
  - [4.1 `guard-forbidden-commands.sh`](#41-guard-forbidden-commandssh)
  - [4.2 `guard-destructive-paths.py`](#42-guard-destructive-pathspy)
  - [4.3 `guard-branch-consistency.sh`](#43-guard-branch-consistencysh)
  - [4.4 `guard-work-track-binding.sh`](#44-guard-work-track-bindingsh)
  - [4.5 `guard-track-branch-label.sh`](#45-guard-track-branch-labelsh)
  - [4.6 `guard-evidence-store-write.sh`](#46-guard-evidence-store-writesh)
  - [4.7 git-native hooks](#47-git-native-hooks)
  - [4.8 Test suites (`test_*`)](#48-test-suites-test_)
- [5. Configuration](#5-configuration)
- [6. Contracts and exit codes](#6-contracts-and-exit-codes)
  - [6.1 Setup-dependency preflight (`post_update_hook.sh`, `setup.sh`)](#61-setup-dependency-preflight-post_update_hooksh-setupsh)
- [7. Honest limits](#7-honest-limits)

Reference documentation for every hook in `scripts/hooks/`. For task-shaped walkthroughs see
[`../guides/hooks_guide.md`](../guides/hooks_guide.md); for recurring confusion see
[`../faq/hooks_faq.md`](../faq/hooks_faq.md). The destructive-path guard has its own deeper manual at
[`destructive_path_safeguard_manual.md`](destructive_path_safeguard_manual.md).

## 1. Purpose

A hook turns a constitution rule into a **mechanical block at the tool-call boundary**, so enforcement does
not depend on any agent remembering to paste a rule into a prompt (§11.4.109 anti-forgetting). Every guard here
is documented in-source as **best-effort prevention, NOT a security boundary** (§11.4.6): the DETECTIVE pre-build
gate that inspects real repository state is the actual enforcement boundary.

## 2. Two families

| Family | How it is invoked | Where registration lives |
| --- | --- | --- |
| **PreToolUse guards** (`.sh`, `.py`) | Claude Code calls the script with the tool invocation as **JSON on stdin** | project/user `settings.json` hooks block (operator consent) |
| **git-native hooks** | git calls them at the named lifecycle point | `.git/hooks/` or `core.hooksPath`, or a wrapper that calls them |

## 3. PreToolUse exit contract (identical for every guard)

- **stdin**: the tool invocation as JSON. For `tool_name == "Bash"` the command string is at `.tool_input.command`.
- **exit 0** → allow; the agent proceeds normally.
- **exit 2** → BLOCK; the text printed to **stderr** is fed back to the agent as the refusal reason.
- **any other exit** → non-blocking error. Guards never use those codes.

This means a hook refusal is never silent: the reason the call was refused is delivered in-band.

## 4. Guard inventory

### 4.1 `guard-forbidden-commands.sh`

Blocks categories that are mechanical rather than judgement calls:

| Class | Constitutional clause |
| --- | --- |
| raw host-direct `emulator` / `adb install` / `am instrument` | §6.X / §6.V / §6.AG |
| `git push --force` / `-f` / `--force-with-lease` / `--no-verify` / `--no-gpg-sign` | §6.T.3, §11.4.113 |
| `sudo` / `su` | §6.U |
| host power management (suspend / hibernate / poweroff) | Host Stability Directive (§12) |

**Escape hatch**: a command containing the literal marker `# guardrails:allow <reason>` is printed as a WARNING to
stderr and allowed. The reason text is mandatory so the exception is self-documenting and auditable in the
transcript. The hatch **never** applies to host-power commands — there is no in-band reason that overrides
"do not power off the operator's machine".

### 4.2 `guard-destructive-paths.py`

Enforces §11.4.287 (destructive-path safeguard). Quote-aware shell splitter; recurses into `bash -c`, `eval`,
`$(…)`, backticks and heredocs; also scans script content on `Write`/`Edit`/`MultiEdit` for shell files,
Makefiles, justfiles, CI YAML and Containerfiles.

Five finding classes:

| Class | Meaning | Overridable by `# guardrails:allow`? |
| --- | --- | --- |
| **P** protected | recursive delete / re-permission aimed at a PROTECTED TARGET (root, system dirs, `/home`, `$HOME`, an ancestor of `$HOME`, a protected child of `$HOME`) or a glob that can match one | **no** |
| **X** parse/desync/degraded | text that cannot be parsed reliably and contains a destructive command; a destructive command the DEGRADED CHECK could not judge; an internal guard failure or non-string input | **no** (fails closed) |
| **H** home reassignment | `HOME` reassigned from an unguarded expansion, then a destructive command under it | yes |
| **V** tainted/empty variable | delete target derives from a tainted or empty variable, a never-assigned variable, or an inline interpreter delete on a computed path | yes |
| **U** unreadable source | code fed to a shell from a source the guard cannot read | yes |

Full treatment, the protected-path list, and the measured bypass limits are in
[`destructive_path_safeguard_manual.md`](destructive_path_safeguard_manual.md).

### 4.3 `guard-branch-consistency.sh`

Enforces §11.4.181 at **create time**. Blocks a manual git feature-branch CREATE whose name is not a registered
`logic_groups.destination` in the workable-items DB. Catches the create forms in spaced (`-b NAME`), glued
(`-bNAME`) and `=`-joined (`--branch=NAME`) shape for `git checkout`, `git switch`, `git branch`,
`git worktree add`, and `git fetch`/`push` refspec creation of `feature/<name>`.

Untouched (exit 0): a **delete** (`git branch -d/-D`, bare-src push refspec delete), a plain **list**, and any
**non-feature** branch. A create whose name is a command substitution, or a same-segment variable containing
`feature/`, fails closed. A cross-segment variable (`b=feature/x; git checkout -b $b`), `eval`, and encoded
indirection are **not** caught — the detective gate `CM-BRANCH-NAME-CONSISTENCY` inspects real
`refs/heads/feature/*` state and is the actual boundary.

### 4.4 `guard-work-track-binding.sh`

Enforces §11.4.191 (work-to-track/branch binding). Two handled classes; everything else passes through:

- **`Bash`** → a git-commit-class command. The to-be-committed file set is derived from **git plumbing**
  (staged, else the dirty worktree for a commit_all-class broad stage), never from argv.
- **`Agent` / `Task` / `TaskCreate`** → an agent dispatch. The §11.4.182 label and the `ATM-`/`SPK-` ticket(s)
  in the description are resolved against the ticket's group's canonical `(branch, track)`.

The `(branch, track)` decision is delegated to one shared resolver (`multitrack_work_binding.sh`), so both entry
points use a single code path. It **fails closed** (exit 2) when the registry cannot be read or a scope is
ambiguous. An unclassified file (no glob owner) and an unticketed dispatch are allowed — honest partial coverage
(§11.4.3). The `# guardrails:allow <reason>` marker downgrades a commit-path block to an audited WARN.

### 4.5 `guard-track-branch-label.sh`

Enforces §11.4.182 work-stream labelling for `Agent` / `Task` / `TaskCreate` only. The dispatch `description`
(or, as fallback, a `subagent` label) must **begin** with one accepted label shape:

| Form | Shape | Example |
| --- | --- | --- |
| 3-field (legacy) | `(T<N>/<branch> - <alias>)` | `(T1/main - claude1) ATM-312 …` |
| 4-field | `(T<N>/<branch> - <alias> - <model>)` | `(T1/main - claude1 - opus) ATM-312 …` |
| 5-field | `(T<N>/<branch> - <alias> - <model> - <effort>)` | `(T1/main - claude1 - opus - high) ATM-312 …` |

All three are accepted so a dispatcher mid-migration is never blocked. An honest `?` model, `?` effort, or a
missing model/effort field is a valid label and never a block-cause.

Beyond format, the `<alias>` field (always the second field) must match the **live** alias derived from
`CLAUDE_CONFIG_DIR` (basename `.claude-<alias>` → `<alias>`); a hand-typed alias is not accepted. Every
non-agent tool passes through untouched.

### 4.6 `guard-evidence-store-write.sh`

T122 / spec 002 FR-031: a **producer** may not write the evidence/verdict store directly. Matches `Write` and
`Edit` tool calls only.

The measured limit is documented rather than implied away: **one level of indirection defeats it** — a `Bash`
call that appends (`printf … >> store`), a helper script, a symlink, or an editor invoked through a shell
presents no `Write` to the store path and is not blocked here. The real guarantee lives in the **reader**
(`scripts/lib/critical_blocker_gate.sh`, T118), which checks authorship on every **read**, so a forged row is
caught regardless of how it was written. `test_guard_evidence_store_write.sh` **asserts the bypass still
succeeds**, making the coverage claim a measured fact.

### 4.7 git-native hooks

| File | Point | Role |
| --- | --- | --- |
| `pre-commit-submodule-pin-not-downgraded` | `pre-commit` | refuses a commit that moves a submodule pointer **backwards** |
| `constitution-submodule-post-checkout` | submodule checkout | post-checkout wiring for a constitution submodule |
| `post-merge` | `post-merge` | post-merge follow-up |
| `issue_sync_pre_commit.sh` / `issue_sync_post_merge.sh` | commit / merge | triggers the §11.4.300 workable-items mirror |
| `credential_scan_lib.sh` | library | shared credential-scan helpers (sourced, not a hook) |

### 4.8 Test suites (`test_*`)

Each guard ships its own suite: `test_guard_forbidden_commands.sh`, `test_guard_destructive_paths.sh`,
`test_guard_bypasses.py` (the bypass suite), `test_guard_branch_consistency.sh`, `test_guard_work_track_binding.sh`,
`test_guard_track_branch_label.sh`, `test_guard_agent_type_label.sh`, `test_guard_evidence_store_write.sh`,
`test_guard_nul_regression.sh`, `test_credential_scan_lib*.sh`, `test_issue_sync_hooks.sh`,
`test_label_sync_hooks.sh`. The bypass suites are payload-assembled in Python so a mis-quoted payload can never
execute (§11.4.287(D)).

## 5. Configuration

- **Registration** is per project or user `settings.json`. Shipping a guard file **protects nothing** until it is
  registered. `guard-destructive-paths.py` is deliberately **not** self-registered: registration needs the
  operator's consent.
- **`# guardrails:allow <reason>`** must be a real single-line comment at the top level of the command. Text
  inside quotes, a heredoc body, `bash -c`, a trap, or `$(…)` does not count. A marker downgrades every
  overridable (H/V/U, commit-path) finding in the same payload — not only the next statement.
- Guards read no project-specific configuration except the workable-items DB and the multitrack registry; they are
  portable by design and depend on no `jq`.

## 6. Contracts and exit codes

| Behaviour | Exit | Meaning for the caller |
| --- | --- | --- |
| allow | 0 | proceed |
| block | 2 | stop; stderr carries the reason and the fix |
| other | non-zero | non-blocking error (not used by these guards) |

Fail-closed is deliberate: an uninspected destructive command is never allowed (§11.4.201(4)). The stated cost is
that a guard defect can block harmless commands until fixed.

### 6.1 Setup-dependency preflight (`post_update_hook.sh`, `setup.sh`)

`scripts/lib/setup_dependencies.sh` is the one place that knows the host tools a pull needs. `sd_have_tool` is true only for an executable regular
file found through `PATH` (not a function, directory, dangling link or non-executable file); `sd_require_pdftotext` calls `sd_pdftotext_usable`, which extracts a tiny embedded test PDF holding a per-run token under a time bound
(`SD_PROBE_TIMEOUT`, a positive number of seconds, default 10) and requires the token in the output (silent, failing, crashing, hanging stubs, `/bin/true` and `/bin/false` are absent; on a host without `timeout`/`gtimeout` the probe reads the exit status itself and kills the child's whole process group), and returns 0 (present) or 3 (absent, with the six per-distro install lines on stderr; an invalid `SD_PROBE_TIMEOUT` or an unusable `TMPDIR` is also 3 but with its own message and no install lines, because the check could not run). `post_update_hook.sh` (`require_setup_dependencies`, first
thing in `main`; a lone copy with no `scripts/lib` carries the same probe and lines inline), `setup.sh` hook mode (step 1b, before any write) and `setup.sh`
bootstrap (inline in `hs_main`, because the constitution is not on disk yet; also reached through `install.sh` and `curl | bash`) stop with exit 1.
`setup.sh --check-only` runs its drift check first: exit 1 = drift, exit 4 = in sync but the tool is missing. `scripts/install_constitution.sh` checks first (exit 3, before any write, `--dry-run` included); `scripts/update_constitution.sh` updates and then stops with exit 1 (update kept); `scripts/update.sh` warns and exits 0. `scripts/gates/cm_exported_doc_visually_validated.sh`
calls the same `sd_pdftotext_usable` (a tool that cannot extract gives exit 2, never a verdict on the document). The probe block is byte-identical in four files, compared by sha256. Skipped only for `CONSTITUTION_RULES_SWEEP=rules-only|off` (not checked, not reported). Test: `tests/deps/test_pdftotext_setup_dependency.sh [--mutants]`.

## 7. Honest limits

No guard is a security boundary. Class P is the only non-overridable destructive-path class; a non-JSON hook
payload is allowed (fail-open) because the harness always sends JSON; `NotebookEdit` and MCP shell/file tools
bypass the PreToolUse matchers entirely; and every guard's "cannot catch" list is enumerated in its own header and
in [`destructive_path_safeguard_manual.md`](destructive_path_safeguard_manual.md).
