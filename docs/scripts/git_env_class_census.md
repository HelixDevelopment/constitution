# git_env_class_census — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:27:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [The methodological lesson (round 3, review of 005bcfd1, R3-1)](#the-methodological-lesson-round-3-review-of-005bcfd1-r3-1)
- [Why this is a correctness bug, not a hygiene issue](#why-this-is-a-correctness-bug-not-a-hygiene-issue)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/validation/git_env_class_census.py` (1536 lines).

## Overview

A closed-world census of the **"ambient git variables redirect git"** class.

The mechanism, from the header: a script that runs `git` inherits the caller's repository-locating git
variables. **`GIT_DIR` beats `git -C <dir>` and `cd <dir>`**, and `GIT_INDEX_FILE` names the index
every index-writing command uses. So under a git hook (a pre-commit hook receives `GIT_INDEX_FILE`;
wrappers set `GIT_DIR`) such a script writes into **another repository**.

Measured instances (dates in the header): 2026-11-13 for `scripts/gates/cm_agent_type_label.sh` and
`cm_anchor_record_complete.sh`; 2026-11-15 for `scripts/gates/cm_rule_binds_to_seam.sh`, whose
`--selftest` exited 0 while it committed into a sentinel repository.

## Prerequisites

- `python3`; a checkout of the tree being censused.

## Usage

The census is run as a gate input and as a standalone audit; see `--help` for the modes.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | no in-scope script can be redirected by an ambient variable |
| non-zero | at least one script still reads ambient git state, with the file and line |

## The methodological lesson (round 3, review of 005bcfd1, R3-1)

> Detecting the CALL SHAPE of a git write is not a safe basis for …

The header records that round 3 abandoned call-shape detection. The reason is the general one: a text
scan for `git commit` misses `$GIT commit`, a helper function, a variable-expanded command, or a
`git` invoked through a wrapper. The **class** is "the process inherits a variable that redirects it",
which is decidable from the environment and the invocation, not from a spelling.

## Why this is a correctness bug, not a hygiene issue

A census script that commits or writes an index under a hook does not merely write in the wrong place:
it can commit the operator's staged work into a scratch repository, or corrupt the real index. The
`--selftest` example is the sharpest form — a self-test that passes while performing exactly the side
effect it is supposed to detect.

## Edge cases

- **The scrubbed-variable list must match the consumers'.** Test files in this tree clear the same
  variables at the top (`CL_GIT_SCRUB_VARS` of `scripts/lib/constitution_layout.sh`), and this census
  checks that list — two divergent lists would let a newly added variable slip through both.
- A script that legitimately operates on a foreign repository must scrub the variables **before**
  doing so, and the audit needs a recorded reason for the exception.
- Scrubbing must happen at process start. A scrub after the first `git` call is a no-op for that call.
- `GIT_INDEX_FILE` is the most dangerous of the set for hooks, because it is *always* present under a
  pre-commit hook and redirects index writes silently.

## Internal behaviour

Enumerate in-scope scripts → for each, determine whether it can be redirected (environment reads,
`git` invocations, `-C`/`cd` usage) → classify → report findings with file and line.

## Related scripts

- [`run_verification`](run_verification.md) — the harness whose submodule runners this class protects.
- [`meta_test_verification`](meta_test_verification.md) — the paired-mutation proof family.
- `scripts/lib/constitution_layout.sh` — `CL_GIT_SCRUB_VARS`, the shared list.

## Last verified date

2026-12-05 — header mechanism, the measured instances and the round-3 methodology note read at this
revision. Not executed.
