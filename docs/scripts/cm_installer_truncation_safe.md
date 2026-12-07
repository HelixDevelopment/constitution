# cm_installer_truncation_safe.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-INSTALLER-TRUNCATION-SAFE`.

`scripts/install_constitution.sh` is meant to be run as `curl -fsSL URL | bash`. **A download cut short must
execute nothing.** This gate proves that on the real file, statically and dynamically:

| Id | Asserts |
| --- | --- |
| (1) | The last line is **exactly** `main "$@" __helix_installer_eof__` — the sentinel call. |
| (2) | `main` **refuses** (exit 2, prints no snippet) when its last argument is not the sentinel. |
| (3) | **DYNAMIC:** every prefix of the file — one every `--step` bytes, plus each of the last 96 incomplete prefixes — is executed exactly like a broken download (`stdin` into `bash -s -- --print-snippets`) in an empty scratch directory. None may print a snippet line or create a file. |
| (4) | **DYNAMIC, ZERO ARGUMENTS** (the plain `curl … \| bash` form): the same prefixes are executed with **no** argument and `HELIX_INSTALLER_TEST=1 HELIX_INSTALLER_TTY=/dev/null`. None may print an installer line (`[constitution]`) or create a file. |

The static sentinel check (1)–(2) is necessary but not sufficient: (3)–(4) are what actually prove a truncated
body is inert, because they *run* it.

## Prerequisites
- `bash`, `find`/`ls`, `mktemp`.
- The installer at `scripts/install_constitution.sh`, or `--installer` pointing at it.
- A scratch dir under `$TMPDIR` (removed with `rm -f`/`rmdir` of known names only).

## Usage examples
```bash
# the standard invocation, default step of 211 bytes
bash scripts/gates/cm_installer_truncation_safe.sh

# denser prefix coverage (slower, finer-grained)
bash scripts/gates/cm_installer_truncation_safe.sh --step 50

# check a mutated installer copy
bash scripts/gates/cm_installer_truncation_safe.sh --installer /tmp/mutant/install_constitution.sh
```
Flags: `--installer <path>`, `--step <positive integer>`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | **PASS** — sentinel present, `main` refuses without it, and no prefix printed a snippet or installer line or created a file. |
| `1` | **FAIL** — a static finding, or at least one prefix misbehaved (the message reports how many prefixes were executed, and the scratch dir is **kept** when a prefix created files). |
| `2` | **BLIND** — the installer is missing, `mktemp` failed, or **a control needle was not found**. |
| `64` | Usage error — a flag without a value, or `--step` not a positive integer. |

Two control needles make BLIND meaningful, and they cut in opposite directions:

- the **COMPLETE** file with `--print-snippets` must print the **5** snippet lines;
- the **COMPLETE** file with **no argument** must print an installer line (`[constitution]`) — it stops at the
  closed input.

If either needle is missing, the instrument is blind and the gate reports **BLIND (2), never PASS**. The reason
is decisive: if the complete file no longer runs at all, every "a prefix printed nothing" assertion is vacuously
true — you would be certifying a broken installer as truncation-safe. Exit 2 means **the installer itself is
probably broken**, and that is a different defect from a truncation hole.

## Edge cases
- **Kept scratch dir on failure.** When a prefix creates files the gate prints the scratch path and `trap - EXIT`
  so you can inspect what the truncated body wrote. That directory is deliberately leaked; clean it up yourself.
- **`--step` trades coverage for time.** Smaller steps mean more prefixes executed; the 96 tail prefixes are
  always run because truncation damage concentrates near the end.
- **Zero-argument execution is the form users actually type.** `curl … | bash` supplies no arguments, so (4) is
  not a redundant variant of (3).
- **Environment is pinned** (`HELIX_INSTALLER_TEST=1`, `HELIX_INSTALLER_TTY=/dev/null`) so an interactive read
  cannot hang the sweep.
- **Git-environment scrubbed first** (`CL_GIT_SCRUB_VARS` list, checked by
  `scripts/validation/git_env_class_census.py`).
- **Honest scope (§11.4.6).** A PASS proves the *sampled* prefixes are inert. A prefix boundary that lands
  mid-token inside a construct the shell completes differently is covered only at the granularity `--step`
  provides — raise the resolution if you suspect a specific byte offset.

## Internal behaviour
Parses `--installer` / `--step`, guards readability (BLIND 2), creates a `mktemp -d`. It runs the static checks
(1)–(2), then the two control needles on the complete file (BLIND 2 if either is absent), then iterates the
prefix set — one per `--step` bytes plus the 96 tail prefixes — executing each twice (with `--print-snippets`,
then with no argument) in a fresh empty `run/` directory, asserting no output line matched the needle and the
directory stayed empty. Findings accumulate; exit 1 on any, else 0.

## Related scripts
- `scripts/install_constitution.sh` — the installer under test, whose sentinel line is asserted.
- `scripts/gates/cm_installer_truncation_safe_mutation_test.sh` — the paired §1.1 mutation test; it removes the
  sentinel guard and proves the gate flips to exit 1.
- `scripts/gates/cm_installer_no_push_no_force.sh`, `cm_installer_script_modes.sh`,
  `cm_installer_snippets_consistent.sh` — the other installer-family gates.

## Last verified
2026-12-04 — the four assertions, both control needles, flags and exit contract read from
`scripts/gates/cm_installer_truncation_safe.sh` (74 lines) in this worktree.
