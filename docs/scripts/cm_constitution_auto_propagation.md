# cm_constitution_auto_propagation.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T18:30:30Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)

## Overview
The `CM-CONSTITUTION-AUTO-PROPAGATION` gate for **§11.4.164**, which requires that a constitution pull
propagates automatically into the consuming project. The anchor states the gate as *"post_update_hook.sh
exists + executable, invoked after every pull, logs changes or failures"* — and the way that promise
fails in practice is not "the file is missing" but "the file is bound and never invoked", which is the
§11.4.205 configured-is-not-in-use shape. The gate therefore checks the SEAM, not just the artifact.

| Id | Class | Asserts |
| --- | --- | --- |
| `C0` | instrument | control needle: the invocation-search grep is certified on a synthetic `bash "$HOOK"` line |
| `C1` | structural | `scripts/post_update_hook.sh` exists as a regular file |
| `C2` | structural | it is executable |
| `C3` | structural | it parses under `bash -n` (§11.4.67 — a hook that only looks like a script propagates nothing) |
| `C4a` | structural | it carries the §11.4.18 `# Purpose:` documentation line |
| `C4b` | structural | it carries the machine-read `HELIX_HOOK_CAPABILITIES:` marker the invoking seam probes before passing `--project-root` |
| `C5` | structural | the constitution-pull seam exists (`scripts/hooks/constitution-submodule-post-checkout`) |
| `C6` | structural | that seam BINDS the hook path (`HOOK=…/scripts/post_update_hook.sh`) |
| `C7` | structural | that seam INVOKES it (`bash "$HOOK"`) |
| `C8` | structural | the line after the invocation captures `$?`, so a failing propagation is recorded instead of swallowed |

## Prerequisites
- `bash`, `grep`, `sed`, `mktemp`.
- A project root that vendors this constitution and therefore carries both files.

## Usage examples
```bash
# the pre-build check
bash scripts/gates/cm_constitution_auto_propagation.sh

# another project root
bash scripts/gates/cm_constitution_auto_propagation.sh --root /path/to/project

# quiet
bash scripts/gates/cm_constitution_auto_propagation.sh --quiet
```

## Edge cases
- **Hook absent / not executable / not parseable** → `C1`/`C2`/`C3` FAIL. Each is a distinct way the
  propagation silently stops.
- **Seam binds the hook but never runs it** → `C6` PASSes and `C7` FAILs. This is the case a
  presence-only check would miss entirely.
- **Invocation whose status is discarded** → `C8` FAILs. Without it, a failed propagation looks
  identical to a successful one and the pending-stamp retry path cannot fire.
- **A different hook filename** → `C1` FAILs. §11.4.164's contract names `scripts/post_update_hook.sh`;
  a rename is an anchor-level decision, not a gate-level tolerance.
- **The gate never executes the hook.** Executing it mutates the project, so verification stops at
  parse + wiring; what happens INSIDE the hook is the hook's own tests' business.

## Internal behaviour
1. Certifies the invocation instrument on a needle line.
2. Evaluates `C1`…`C4b`, then `C5`, then (if the seam exists) `C6`, `C7`, and `C8` — the last by taking
   the LAST invocation line (a seam may print a re-run command earlier in its body) and reading forward
   past blank lines, at most five, for a `$?` capture.
3. `FAILN` drives the exit code. Nothing is executed beyond `bash -n` on the hook; the scratch
   directory holds the needle only.

## Related scripts
- `scripts/gates/cm_constitution_auto_propagation_mutation_test.sh` — the paired §1.1 meta-test (9
  golden cases built from the REAL hook and seam, 5 mutants, all caught).
- `scripts/post_update_hook.sh` — the hook itself.
- `scripts/hooks/constitution-submodule-post-checkout` — the pull seam that invokes it.
- `scripts/verify-all-constitution-rules.sh` + `config/constitution_rules_sweep.tsv` — the §11.4.32
  sweep that runs this gate after every constitution pull.

**Last verified:** 2026-12-06 — gate exit 0 on this repository; mutation test `SUMMARY pass=15 fail=0`,
`MUTATION PAIR VALID`.
