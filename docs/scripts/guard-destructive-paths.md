# guard-destructive-paths — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:12:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract (the load-bearing part)](#exit-codes-failure-contract-the-load-bearing-part)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Sharp edges](#sharp-edges)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/hooks/guard-destructive-paths.py` (3772 lines).
Tests: `test_guard_destructive_paths.sh` (golden-TRUE / golden-FALSE-carrier / incident replay),
`test_guard_bypasses.py` (the review-round bypass suite), `test_guard_nul_regression.sh`,
`spelling_battery_report.py` (option-spelling battery, machine evidence for the CHANGELOG totals).

## Overview

The `PreToolUse` guard for §11.4.287. Its forensic anchor is stated in the file (lines 11-16): a
reviewer subagent wrote a scratch script headed `W="$2"; export HOME="$W/home"; rm -rf "$HOME"` and
ran it with **no arguments** — `W` expanded empty, `HOME` became `/home`, and `rm -rf /home` ran as
the operator until a timeout killed it. The guard exists so that a recursive delete, a recursive
permission change, `find -delete`, `rsync --delete` or a directory `mv` can never reach `/`,
`/home`, a user's home, or a well-known top-level system/personal directory, whether the path is
literal or arrives through a variable that can expand to nothing.

Tools inspected: `Bash` (the command, plus the bodies of `bash -c`, `eval`, `trap`, `$(...)`,
backticks, strings piped or here-stringed into a shell, functions at their call sites, and heredocs
written to a script or fed to a shell) and `Write`/`Edit`/`MultiEdit` of shell scripts, Makefiles,
justfiles and CI yaml (lines 17-21).

## Prerequisites

- `python3` (3.8+; standard library only).
- Registered as a `PreToolUse` hook for **Bash, Write, Edit and MultiEdit** in the consumer's
  settings. Registering only Bash leaves the Write-a-script-then-run-it path open in the tool set
  the guard does inspect.
- The protected-path list is a *separate* data file: `scripts/lib/protected_paths.list` is consumed
  by the runtime helper `safe_rm_rf`, while the hook carries its own defaults. The two are aligned
  by a test but are not the same data — see the honest boundary.

## Usage

The harness invokes it. Input is a JSON payload on stdin.

## Exit codes / failure contract (the load-bearing part)

| Status | Class | Meaning |
| --- | --- | --- |
| `0` | allow | permitted |
| `2` | P / X / H / V / U | BLOCK, reason on stderr |
| other | — | Claude Code treats it as **ALLOW**, so the script never emits one |

The header states the rule the code is built around: any other exit status is treated by Claude
Code as ALLOW, so **the guard never lets an exception escape** (lines 22-27). An internal failure
in analysing a text is class X (blocked, with a fallback scan for a reason); an internal failure
anywhere else in `run()` blocks with `exit 2`; a non-string command or content is class X.

Classes, and which of them the allow marker may downgrade:

- **P — protected target**: never overridable. The audited marker does not downgrade P.
- **X — parse error / desync / degraded check**: never overridable. A text that cannot be parsed
  reliably *and* contains a destructive command; anything seen only by the degraded check; a
  guard-internal failure.
- **H — HOME reassigned from an unguarded expansion**, then a destructive command under it: the
  incident shape. Overridable by `# guardrails:allow <reason>`.
- **V — tainted or empty variable** as the delete target, an unknown-recursive target, a computed
  path in an inline interpreter delete: overridable.
- **U — code fed to a shell from a source the guard cannot read**: overridable.

One deliberate fail-open exists and is named: a payload that is **not JSON at all** is allowed with
a warning, and blocked when its raw text shows a destructive command (lines 27-30). The header
states the reasoning — Claude Code always sends JSON, so a non-JSON payload is not a reachable tool
call, and blocking would stop all work (§11.4.201(1) false-refusal guard).

## Edge cases

- **The working directory is threaded as state**, with three values: KNOWN (a literal path), None
  (payload gave none) and LOST (something moved the shell somewhere unresolvable). A relative
  target is resolved against the payload `cwd`; a LOST cwd narrows what the guard can prove.
- Trigger tokens in this project's own test files are assembled from fragments (`RM="r""m"`) so the
  test files are inert if a hook scans them. Do the same in any new fixture.
- `test_guard_bypasses.py` asserts that named bypasses **still succeed** (e.g. a helper script the
  text scan cannot follow). That assertion is the coverage claim; deleting it would turn a stated
  limit into a bluff.

## Internal behaviour

A quote-aware splitter tokenises the shell text; analysis recurses into nested interpreters and
command substitutions; a classification pass assigns P/X/H/V/U; `run()` decides and emits `0`/`2`.
For `Write`/`Edit`/`MultiEdit`, script-shaped files (`.sh .bash .zsh .ksh`, Makefiles, justfiles,
CI yaml, `Dockerfile`/`Containerfile`, or content starting with a shell shebang) are analysed as
shell text rather than as prose.

## Sharp edges

- This is a **text scan, not a security boundary**. `NotebookEdit` and MCP shell/file tools are not
  inspected; run-time-assembled targets, downloaded scripts, binaries and language runtimes
  deleting through their own API are invisible. File-system permissions, backups (§9.2) and the
  §12 host-safety rules remain the real defences.
- The shipped-but-unregistered state is the defect to avoid repeating: the guard protects nothing
  until the consumer registers it.

## Related scripts

- [`guard-forbidden-commands`](guard-forbidden-commands.md) — the older class-list guard.
- [`spelling_battery_report`](spelling_battery_report.md) — replays the option-spelling battery and
  prints one line per spelling with the real exit code.
- [`test_guard_destructive_paths`](test_guard_destructive_paths.md) — the shell suite, including the
  2026-10-23 incident replayed through Bash, through a Write and through a heredoc.
- [`test_guard_bypasses`](test_guard_bypasses.md) — the payload suite; every payload is assembled in
  Python and fed on stdin, so nothing in it can execute.

## Last verified date

2026-12-05 — header, class list and exit-status contract read at this revision. No case was
executed while writing this guide.
