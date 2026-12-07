# test_repo_verify_red.sh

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

T154 (SpecKit-004, User Story 7) is both the RED baseline and, from 2026-09-30 onward, the functional
suite for `verify/repo_verify.py --recursive`, per `contracts/recursive-verification.md` (FR-020, FR-021,
SC-008). It implements the whole RED-fixtures table the contract names: `rv_good_clean`,
`rv_bad_dirty_submodule`, `rv_bad_lagging_remote`, `rv_bad_rejected_push`, `rv_bad_uninit_submodule`,
`rv_bad_unfetchable_pointer`, `rv_blind_remote`, `rv_negctrl_ignored_file`, `rv_determinism`,
`rv_no_mutation` and the paired mutation legs.

Every fixture is a **real git repository** with throwaway LOCAL bare remotes built fresh in a temp
directory on every run — no network, and no fakes beyond this being a functional/integration-class test
per C-005 / §11.4.27. At authoring time `verify/` held only `plan_struct_check.py`; invoking the contract's
own CLI shape gave python3's `can't open file … [Errno 2]` signature with `rc=2`, captured rather than
assumed (§11.4.6).

## Prerequisites

- `bash`, `git`, `python3`, and enough local disk for a fresh fixture tree per run (~2500 lines of suite).
- Git hygiene: the suite first unsets every repository-locating `GIT_*` variable (`GIT_DIR`,
  `GIT_WORK_TREE`, `GIT_INDEX_FILE`, … — the `CL_GIT_SCRUB_VARS` list of
  `scripts/lib/constitution_layout.sh`), so a caller inside another repository cannot redirect the
  fixtures.
- No network access is required or used.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_repo_verify_red.sh
```

```bash
# the contract's own invocation shape, which the suite drives
python3 constitution/scripts/fastcycle/verify/repo_verify.py --recursive --root . --out /tmp/x.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The suite held: every fixture produced its contracted verdict and every mutation was killed. |
| `1` | Any check FAILed (ends with `[ "$fail" -eq 0 ] && exit 0 || exit 1`). |
| `2` | `mktemp -d` failed — scratch dir unusable. |

The suite **asserts** the tool's own contract codes rather than emitting them: `0`/`1` for CLEAN vs
NOT_CLEAN naming each offender, `2` for a malformed `--remotes-config` (naming the specific problem),
`3` for a failed `self_check()`, and `4` for `UNVERIFIED` (unreachable remote, probe timeout, SIGTERM
mid-run). The distinction that matters operationally: an unreachable remote must read `UNVERIFIED`/exit
`4`, **never** `POINTER_UNFETCHABLE`/`NOT_CLEAN`.

## Internal behaviour

- **Control needle first.** Before any finding is trusted, a synthetic throwaway repo with one
  known-present dirty file is proven to be reported dirty by plain `git status --porcelain`, and a
  fabricated file is proven NOT reported — the same discipline `repo_verify.py`'s own `self_check()`
  re-implements independently (§11.4.273).
- **Fixture construction** uses only plain `git` / `python3 -c` plumbing, never code shared with
  `repo_verify.py` (§11.4.240 producer ≠ verifier).
- **Mutation legs** build a copy of the tool in `$TMP` and apply one exact-text mutation (for example
  `self_check()` gutted to `return None`, or `worktree_status()` forced to report clean) and require the
  mutant to be caught. A mutation whose anchor text no longer matches is reported, never silently skipped.
- **No-mutation leg**: the real fixture repos' refs and object counts are asserted byte-identical before
  and after a run, including after a real `SIGTERM` mid-flight (the handler converts the signal to exit
  `4`).
- **Determinism leg**: two runs over the same fixture tree must produce equal document hashes.

## Edge cases

- Several legs are bounded by a per-remote `--timeout` (4s in the pointer-probe cases); a slow host turns a
  probe into `REMOTE_UNREACHABLE`/`UNVERIFIED` rather than a failure — which is the contracted answer, but
  means a loaded machine can mask a genuinely fetchable remote.
- Windows-less hosts only: the ownership/permission legs assume POSIX modes.
- The suite is large enough that `run_all.sh`'s per-test timeout is the binding constraint on slow CI.

## Related scripts

- `run_all.sh` — executes this suite with a per-test timeout and propagates non-zero as FAIL.
- `test_tower_detector_red.sh`, `test_render_keys_wiring_red.sh` — the other suites that clear the same
  `GIT_*` scrub list before building fixtures.
