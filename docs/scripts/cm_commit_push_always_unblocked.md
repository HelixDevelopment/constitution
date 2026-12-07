# `cm_commit_push_always_unblocked.sh` — user guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:22:38Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [What this gate does NOT prove (§11.4.6)](#what-this-gate-does-not-prove-1146)

**Gate:** `CM-COMMIT-PUSH-ALWAYS-UNBLOCKED`
**Anchor:** §11.4.234(B), (C), (D)
**Script:** `scripts/gates/cm_commit_push_always_unblocked.sh`
**Paired mutation test:** `scripts/gates/cm_commit_push_always_unblocked_mutation_test.sh`
**Last verified:** 2026-12-06 (real tree PASS · mutation suite 6/6 `MUTATION PAIR VALID`)

## Overview

§11.4.234 records a measured incident: a consumer wired its whole local gate
suite as a git `pre-push` hook, so routine pushes took minutes and one failing
stage left the repository unpushable — the commit/push mechanism itself became
blocked, with `--no-verify` the only way out. The anchor's rule is that
validation may run anywhere except in a way that can take the operator's only
forward path away.

This gate asserts the decidable half of that rule on a tree:

| Check | Condition it asserts | Anchor |
| --- | --- | --- |
| C0 | control needle — a planted executable `pre-push` wired via `core.hooksPath` is DETECTED | §11.4.201(7)(b) |
| C1 | no routine script runs `git commit`/`git push` with `--no-verify` | §11.4.234(B) |
| C2 | no automatic BLOCKING hook is wired (`core.hooksPath` unset, or its hook files are non-executable) | §11.4.234(B) |
| C3 | the hook logic is still in the tree (`scripts/hooks` by default) — disconnecting must not delete the checks | §11.4.234(C) |
| C4 | a recorded-deferral / skip escape is documented | §11.4.234(D) |

## Prerequisites

- `bash`, `git`, `awk`, `grep`, `find`, `mktemp`.
- Run from (or point `--root` at) a git working tree. Outside one the gate
  exits 3 SKIP — never PASS.

## Usage examples

```bash
# the project tree (default root)
bash scripts/gates/cm_commit_push_always_unblocked.sh

# a consumer tree whose hook logic lives elsewhere
bash scripts/gates/cm_commit_push_always_unblocked.sh \
    --root /path/to/project --hooks-dir scripts/ci-hooks

# quiet mode for a sweep (PASS lines suppressed, FAIL/BLIND/SKIP always print)
bash scripts/gates/cm_commit_push_always_unblocked.sh --quiet
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `3` SKIP.

## Edge cases

- **A comment that names `--no-verify`** (a guard that forbids the flag, a
  guide) is a CARRIER, not a use (§11.4.201(7)(a)) — comment text is stripped
  before judging.
- **A heredoc body** that plants the flag as fixture DATA (a test that proves a
  detector fires) is skipped for the same reason (§11.4.201(1): refusing it
  would be a false positive on correct code).
- **Test and gate sources** (`*/tests/*`, `*_test.sh`, `*_mutation_test.sh`,
  `*/gates/*`) are excluded: they are the instruments, not the routine path.
- **`--no-verify-signatures`** is a different flag and never fires.
- **A non-executable hook file** cannot block anything, so it does not fail C2.
- **`core.hooksPath` set to a directory with no hook files** is compliant — the
  condition asserted is the presence of a blocking hook, not the setting.

## Internal behaviour

1. `_blocking_hooks <repo>` reads `core.hooksPath`, resolves it (absolute, or
   relative to the repository root), and prints the BASENAMES of
   `pre-commit`/`pre-push`/`commit-msg`/`pre-merge-commit` that exist AND are
   executable.
2. The control needle builds a `mktemp -d` git repository, plants an executable
   `pre-push`, and requires `_blocking_hooks` to report it. If the detector
   cannot see a planted blocker the gate exits 2 BLIND and claims nothing.
3. C1 walks `scripts/` and `bin/` shell files and judges only EXECUTABLE lines
   (`_exec_lines`: comments stripped, heredoc bodies dropped).
4. C3/C4 read the tree (`scripts/hooks` contents; a `docs/` corpus line naming
   a recorded deferral).

## Related scripts

- `scripts/hooks/` — the hook logic this gate requires to stay preserved.
- `scripts/gates/cm_dedicated_hook_validation_script.sh` — §11.4.234(A): the
  validation runs as an explicit stage of the dedicated script.
- `scripts/gates/cm_upstream_parity_mutation_test.sh` — the §11.4.299 mirror
  proof that a merge is not delivered until it is pushed.

## What this gate does NOT prove (§11.4.6)

It proves the mechanism stays reachable. It does not prove any gate is strong
(their own paired mutation tests do, §1.1), does not run the commit/push path,
and does not inspect a consumer's CI configuration outside the repository.
