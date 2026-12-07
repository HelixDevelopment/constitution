# cm_script_target_shell_parseable.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T19:21:10Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Honest boundary](#honest-boundary)

## Overview
The `CM-SCRIPT-TARGET-SHELL-PARSEABLE` gate for **§11.4.67** — the shell-script
target-shell-parseability mandate. The anchor's forensic incident is the reason this
gate exists: a test script declared `#!/bin/sh`, `scripts/fastcycle/tests/run_all.sh`
derives the interpreter **from that shebang** (`case $(head -n 1 "$t") in *bash*)
interp="bash" ;; *) interp="sh" ;;`), so the script was executed by mksh/sh. mksh
parses the **whole file before running any of it**, so a bash-only construct was
rejected at parse time and the cycle never started — the runtime guard inside the
script never got a chance to help. §11.4.67 names this gate in its
"Captured-evidence enforcement" clause and requires a 30-second per-file timeout.

| Id | Class | Asserts |
| --- | --- | --- |
| `C1` | structural | every in-scope `.sh` parses under `bash -n` |
| `C2` | structural | every in-scope `.sh` whose **shebang** names `sh` (`sh`, `dash`, `/bin/sh`, `/system/bin/sh`) parses under `sh -n` |
| `C0` | instrument | three control needles certify the parse instruments before any PASS |

Scope is `scripts/` by default (`--roots` overrides). Any path with a `fixtures`
directory component is **out of scope and printed as a count on every run**: a
`fixtures/` tree ships deliberately-malformed golden-bad inputs (§11.4.107(10)), and
demanding that a golden-bad fixture parse would be a §11.4.201(1) false refusal. The
exemption is visible, not silent.

## Prerequisites
- `bash` and a POSIX `sh` on the host (the gate runs both parsers).
- `find`, `awk`-free (pure bash/grep), `mktemp`.
- Optional `timeout(1)`: when it is absent the per-file bound is not applied and the
  summary line says so — the check still runs, the gap is reported, never hidden.

## Usage examples
```bash
# the whole engine tree (this repository's default)
scripts/gates/cm_script_target_shell_parseable.sh

# a consumer tree, quiet, different scan roots
scripts/gates/cm_script_target_shell_parseable.sh --root ../myproject --roots scripts,tests --quiet
```
Exit codes: `0` PASS · `1` FAIL · `2` BLIND (an instrument could not be certified) ·
`3` SKIP (no in-scope script exists) · `64` usage.

## Edge cases
- **A missing `timeout(1)`** degrades the per-file bound only; the verdict is unchanged
  and the summary states `timeout(1) absent`.
- **A symlinked scripts tree** is followed by `find` as usual; the gate reports paths
  relative to `--root`.
- **An empty scan** is `SKIP`, never `PASS` — a null result is not evidence
  (§11.4.201(6)).
- **A `#!/bin/bash` script** is out of `C2`'s reach by design: it does not claim to be
  POSIX. Only shebang-honest scripts are held to the POSIX parser.
- **A script with no shebang at all** is not judged by `C2` (34 library sources in this
  tree have none); `C1` still applies.

## Internal behaviour
1. Two needles (`N1` a broken bash script, `N2` a clean one) certify that `bash -n` both
   rejects and accepts; a third (`N3`) certifies that `sh -n` rejects bash-only process
   substitution — the exact incident class. A failing needle ⇒ `BLIND`, exit 2.
2. Scope is collected once into a scratch list; the `fixtures/` class is counted, not
   dropped silently.
3. `C1` runs `bash -n` on every in-scope file; `C2` re-runs `sh -n` only on files whose
   first line names an `sh` interpreter, and prints the parser's own error message so the
   fix location is unambiguous.

**Measured on this tree (2026-12-06):** 1147 in-scope scripts, 126 sh-shebang scripts,
111 fixture-exempt scripts. The gate's first run found a **real live violation** —
`scripts/fastcycle/tests/test_consumer_enumerate_red.sh` declared `#!/bin/sh` while using
process substitution and was therefore rejected at parse time by `run_all.sh`'s
shebang-derived interpreter. It was fixed at source (shebang → `#!/bin/bash`, per the
anchor's clause 4 "honest shebangs") in the same change; the guide
`docs/scripts/test_consumer_enumerate_red.md` was corrected with it (§11.4.18).

## Related scripts
- `scripts/fastcycle/tests/run_all.sh` — the shebang-derived interpreter selection this
  gate protects.
- `scripts/gates/cm_script_target_shell_parseable_mutation_test.sh` — the paired §1.1
  mutation test (5 cases + 4 mutants).
- `scripts/gates/cm_shell_exec_redirection_scoped.sh` — §11.4.67(6), the adjacent
  sourced-`exec` discipline.
- `docs/guides/shell_instrument_footguns.md` — §11.4.201(12) instrument catalogue.

## Honest boundary
`-n` is a **parse** check and nothing more. A script that parses may still be wrong at run
time; this gate does not run any script, does not prove any script correct, and does not
check that callers invoke a script with the interpreter its shebang names.

**Last verified:** 2026-12-06 (gate exit 0; mutation pair `pass=9 fail=0`).
