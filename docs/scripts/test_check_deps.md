# test_check_deps.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

Guard for `scripts/fastcycle/tests/check_deps.sh` (the suite's `SUT`): a dependency probe must exit `4` and
**name the tool it could not find**, rather than printing a cheerful list or an empty one. The header states
the two claims in one line — "scrubbed PATH lacking one tool ⇒ exit 4 naming it; full PATH ⇒ lists all found
(or 4 honestly)".

The hard part is not the probe, it is manufacturing a PATH in which **exactly one** tool is absent while
every other executable on the host still resolves, so that "git is missing" is a fact and not a byproduct of
a broken environment.

This file also carries an explicit `fastcycle-timeout-s: 600` header line, with its justification inline:
"measured serial 210 s at load ~35; the 240 s default leaves no margin. 600 s = ~3x, operator-tunable, not a
data-derived bound". A runner that honours the annotation must not apply the 240 s default here.

## Prerequisites

- `bash` (the shebang is `#!/bin/bash`, and `mkpath_build` uses `local`).
- `check_deps.sh` **beside** this file, executable — otherwise the suite exits `1` immediately with
  `FAIL: $SUT missing/not executable`.
- A host PATH populated with real executables, plus `mktemp`, `cp`, `chmod`, `sort`, `grep`, `kill`, `timeout`.
- The eight probed tools are hardcoded: `git sqlite3 strace pandoc weasyprint shellcheck python3 mmdc`. Any of
  them genuinely absent on the host is tolerated — the expected set is recomputed from `command -v`.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_check_deps.sh
```

```bash
# stop at the first failed case (the mode mutation sweeps use)
FC_TEST_FAILFAST=1 bash scripts/fastcycle/tests/test_check_deps.sh
```

`FC_TEST_FAILFAST` is the only environment variable the suite honours; it is read as "non-empty means
fail-fast". Nothing else is configurable — there is no case-selection filter here (unlike its sibling
`test_collect_baseline_red.sh`, which has `CB_ONLY`).

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every case held — the last line printed `PASS test_check_deps`. |
| `1` | At least one case failed, **or** `check_deps.sh` was missing/non-executable (immediate exit before any case runs). |

Points a caller must know:

- **The suite has no explicit `exit 0`.** Its last statement is
  `[ $fail -eq 0 ] && echo "PASS test_check_deps" || exit 1`, so success is the *exit status of the echo*.
  It works, but it means any future edit that appends a line after it silently changes the contract.
- **Do not confuse the suite's `1` with the SUT's codes.** The suite asserts that `check_deps.sh` exits `4`
  on blindness (C-001 row 4, correctly propagated) and `2` on a refused probe timeout, a non-numeric timeout,
  or a signal. Those numbers appear only in assertion messages (`FAIL case1: rc=$rc want 4`); the suite itself
  never emits `2`, `3` or `4`.
- A case that fails prints `FAIL ...` and sets `fail=1`; it does not abort unless `FC_TEST_FAILFAST` is set.
  So a single run can report several failures and still exit `1`.

## Internal behaviour

- **Builds a shim template once.** `mkpath_build` walks every directory on the real `PATH` and, for each
  executable not already taken, writes a `#!/bin/sh exec "<real path>" "$@"` **exec-shim** — not a symlink,
  deliberately, because tool wrappers that resolve their own directory via `$0` keep working through an exec
  shim but not always through a symlink. The template is then `cp -an`'d per case, which is the fix recorded
  in the header for a real performance regression: building the shims per call "cost ~20 s per call at load 13
  and made this file a runner TIMEOUT (root-cause report part 2)".
- **`mkpath <dir> <skip_tool>`** copies the template without overwriting files already in `<dir>`, then
  deletes `<skip_tool>` unless the caller had written one there — so a case can substitute a *broken* `git`
  and have it survive.
- **Case 1** runs `check_deps.sh` with the scrubbed PATH, requires `rc=4`, compares the emitted `MISSING <x>:`
  set against `git` ∪ (host-absent tools) as a sorted string, and additionally requires the message
  `BLIND: missing/unusable: git` when git is the only gap.
- **F14 case**: writes a `git` shim that prints `error while loading shared libraries: libfoo.so` and exits
  `127`, and requires the loader-broken tool to be classified MISSING/unusable rather than FOUND — plus a
  variant where a tool exits `0` with empty output (also unusable).
- **R3-F6 case**: probe timeout `0` and a non-numeric timeout must be refused with `2`; a TERM-ignoring tool
  must be KILLed promptly rather than waited on forever.
- **Signal cases**: a signal during a hung probe must yield `2`, kill the probe's whole process group, and
  remove the scratch dir. Group reaping is done through `lo_kill`/`lo_pids` helpers that refuse `p <= 1`
  (the §11.4.263 killpg guard) — and one case explicitly asserts an *inherited stale* `tpid`'s group is spared.
- **Broken-`mktemp` cases** loop over four shim bodies (`exit 0`, `echo /nonexistent-r6b-dir; exit 0`,
  a path to a regular file, `echo MKTEMP-NOISE >&2; exit 1`) — an unusable scratch root must be reported, not
  silently treated as a working directory.
- **Case 2** runs the SUT against the real PATH: `rc` must be `0` or `4`, every one of the eight tools must
  appear in the output either way, and `rc=0` with any `MISSING` line is a failure.

## Edge cases

- **The suite is host-dependent by construction.** The expected MISSING set is recomputed from the host, so it
  cannot fail merely because a tool is not installed — but the *output shape* expectations (`MISSING <x>:`,
  `BLIND: missing/unusable:`) are hardcoded strings copied from the SUT's own format, and a wording change
  in `check_deps.sh` fails nine cases at once.
- **A slow host inflates wall-clock toward the 600 s annotation.** The 210 s measurement was taken at load ~35;
  the header says the bound is operator-tunable, not derived.
- **`command_not_found_handle() { return 0; }`** is written into one fixture's `env.sh` — a deliberately
  hostile shell environment probing whether the SUT trusts the shell's "not found" convention.
- **Not covered:** whether `check_deps.sh` behaves correctly when the *same* tool appears twice on PATH (the
  first-entry-wins rule is only applied by the shim builder), and any Windows/WSL PATH semantics.
- The suite leaves nothing behind: every scratch root is removed by an `EXIT` trap that is re-declared as more
  directories are created.

## Related scripts

- `scripts/fastcycle/tests/check_deps.sh` — the SUT.
- `scripts/lib/constitution_layout.sh` — the `CL_GIT_SCRUB_VARS` list this file copies verbatim into its
  `git-env-hermetic` prelude, checked by `scripts/validation/git_env_class_census.py`.
- `test_collect_baseline_red.sh` — the sibling harness in this group that *does* offer case selection
  (`CB_ONLY`) and mutant redirection (`FC_CB_UNDER_TEST`).
- `docs/scripts/fc_common.md` — the C-001 exit table the SUT's `0`/`2`/`4` behaviour is asserted against.
