# cm_script_target_shell_parseable_mutation_test.sh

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
The paired §1.1 meta-test for `cm_script_target_shell_parseable.sh`
(`CM-SCRIPT-TARGET-SHELL-PARSEABLE`, §11.4.67). It proves the gate is falsifiable **on
its condition**: §11.4.67's condition is "every in-scope shell script parses under the
shell its shebang declares", so each case builds a whole scratch project tree of real
`.sh` files and asks the gate to judge it. No ledger, register or record is mutated.

## Prerequisites
`bash`, a POSIX `sh`, `python3` (mutant generation), `mktemp`.

## Usage examples
```bash
scripts/gates/cm_script_target_shell_parseable_mutation_test.sh
# exits 0 only when every case holds AND every mutant is caught
```

## Edge cases
- `CM_SHELLPARSE_GATE_UNDER_TEST` overrides the gate path — the harness uses it for mutant
  copies only; the real gate's verdict logic reads `--root`/`--roots` and nothing else.
- `G4` is the deliberate-exemption guard: a broken script **under a `fixtures/` directory**
  must exit 0, because demanding that a golden-bad fixture parse is a §11.4.201(1) false
  refusal. `GM3` removes the exemption rule so that `G4` fails, proving the exemption line
  is live rather than assumed.
- `G5` requires `SKIP` (exit 3) on an empty tree: a null must never read as a pass.

## Internal behaviour
1. Five cases are run against the real gate: clean tree, broken-bash script, bash-only
   `#!/bin/sh` script (the incident class), broken script under `fixtures/`, empty tree.
2. Four one-place mutants are generated in a scratch directory (`GM0` identity, `GM1` `C1`
   disabled, `GM2` `C2` disabled, `GM3` fixtures exemption removed) and must each be
   caught; `GM0` proves the harness itself is not the reason a mutant is caught.
3. Output is `PASS:`/`FAIL:` lines plus `SUMMARY pass=N fail=M`; a surviving mutant is a
   FAIL. Measured 2026-12-06: `SUMMARY pass=9 fail=0`.

## Related scripts
- `scripts/gates/cm_script_target_shell_parseable.sh` — the gate under test.
- `docs/scripts/cm_script_target_shell_parseable.md` — the gate's guide.
- `scripts/fastcycle/tests/run_all.sh` — the shebang-derived interpreter selection the
  gate protects.

## Honest boundary
The harness proves falsifiability with respect to the tree it builds; it does not prove
that a real repository tree's scripts are correct, only that the gate can see the classes
it claims to see.

**Last verified:** 2026-12-06 (`pass=9 fail=0`).
