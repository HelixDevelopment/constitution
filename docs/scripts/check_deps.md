# `check_deps.sh` — the prerequisite probes (two scripts, one name)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [`scripts/anchors/check_deps.sh`](#scriptsanchorscheck_depssh)
- [`scripts/fastcycle/tests/check_deps.sh`](#scriptsfastcycletestscheck_depssh)
- [BLIND vs PASS](#blind-vs-pass)
- [Related documents](#related-documents)

## Overview

Two different scripts carry this basename, and the §11.4.18 ratchet matches a script to its guide by
**basename**, so this one guide is credited with both. It therefore documents both:

| Script | What it is |
| --- | --- |
| `scripts/anchors/check_deps.sh` | an eight-line PyYAML importability probe |
| `scripts/fastcycle/tests/check_deps.sh` | a bounded, by-real-invocation probe of nine external tools |

Neither is called by the other, and their exit codes are only superficially similar — both use `4` for
"the environment is not usable", but the fastcycle probe also uses `2` for a usage/config error, which the
anchors probe never emits.

## `scripts/anchors/check_deps.sh`

```
bash scripts/anchors/check_deps.sh        # no arguments, no options
```

Asks the local `python3` whether `import yaml` works and prints `PyYAML OK: <version>`. On failure it prints a
`FATAL:` line naming the fix (`pip3 install --user PyYAML`) and a pointer to contract G-005, then exits `4`
(not importable). With `set -euo pipefail`, an unexpected error is also non-zero, so it cannot half-succeed.

It installs nothing, repairs nothing, decides nothing. It proves IMPORTABILITY, not API compatibility: a very
old PyYAML that imports but lacks a used API is not detected here.

## `scripts/fastcycle/tests/check_deps.sh`

```
bash scripts/fastcycle/tests/check_deps.sh     # no arguments, no options
```

Probes the tools the fastcycle suites need — `git sqlite3 strace pandoc weasyprint shellcheck python3 mmdc` —
plus `timeout` and `mktemp` themselves. The distinction that makes it worth more than a `command -v` loop:
**usable** means `--version` exited 0 AND printed at least one non-whitespace character. A loader error that
exits 127 is NOT usable, and neither is a tool that exits 0 with empty output.

Prints `FOUND <tool>: <first non-blank line>` or `MISSING <tool>: --version rc=<n>, output '<out>' (absent or
unusable)` per tool, then `BLIND: missing/unusable:<list>` on stderr.

**Exit codes:** `0` every tool usable; `4` (BLIND) at least one missing or unusable, each named; `2` a
usage/config error or a HUP/INT/TERM signal.

**Edge cases it is built around,** and these are the reason the script is not four lines:

- `FC_PROBE_TIMEOUT_S` (default 30) bounds each probe; it must be a positive integer of at most six digits,
  because GNU `timeout 0` DISABLES the bound. A bad value exits `2`.
- Each probe writes its output to a temp FILE, never a pipe a descendant could hold open, and once the probe
  returns, `SIGKILL` goes to its whole process group — so a background descendant can neither delay the
  verdict nor outlive the call. A descendant that escapes the group with its own `setsid` is explicitly out of
  scope and not reaped.
- A signal that lands between the fork of the probe and the shell recording its pid is still handled: the
  still-running job is found through the shell's own job table, so no window leaves the probe group alive.
- The `timeout` self-probe runs AFTER the traps are installed, so a signal during it exits `2` like any other.

## BLIND vs PASS

Both scripts distinguish "not usable" from "not present", and the fastcycle probe names every offender.
Neither can report a clean result while blind: the anchors probe withholds `0` unless the import succeeds,
and the fastcycle probe exits `4` with a `BLIND:` line rather than printing a cheerful summary.

## Related documents

`docs/scripts/constitution_generate.md`, `docs/scripts/constitution_link_check.md`,
`docs/scripts/constitution_wiring_audit.md`, `docs/scripts/run_all.md`,
contract G-005 of `specs/003-reorganize-constitution-yaml/contracts/generator-cli.md`,
`Constitution.md` §11.4.201(6), §11.4.201(11), §11.4.263.
