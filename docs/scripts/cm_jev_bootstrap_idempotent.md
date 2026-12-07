# cm_jev_bootstrap_idempotent.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge Cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts **§11.4.281(E)** — the decision-layer **bootstrap wizard** is auto-triggered and **idempotent**. Four clauses:

1. `scripts/post_update_hook.sh` contains the **bootstrap invocation marker block** (the pull-time auto-trigger);
2. two consecutive `--non-interactive` bootstrap runs in a fixture host produce **identical resulting-state digests**;
3. `--defer` writes the **pending stamp** and exits `0`;
4. a **submodule-absent** bootstrap falls back to a **managed clone pinned to the ref** recorded in `helix-deps.yaml`.

Anchor context: §11.4.281 — an idempotent bootstrap is what makes "re-run it on every constitution pull" safe. A
wizard that mutates differently on each run turns a pull seam into an unpredictable state machine.

## Prerequisites
- `bash`, `git`, `sha256sum`, `mktemp`.
- Environment overrides (names only):
  - `JEV_HOOK_FILE` — the hook to inspect (default `<repo>/scripts/post_update_hook.sh`);
  - `JEV_BOOTSTRAP_STUB` — bootstrap binary for the fixture runs (default: the real `scripts/jev/bootstrap.sh` when
    present, else `scripts/gates/fixtures/jev/bin/bootstrap.sh` **with a NOTE**);
  - `JEV_FIXTURE_DEPS` — pinned-ref source for clause 4 (default: a fixture `helix-deps.yaml`).
- Fixture runs are **hermetic**: no network, no real-tool call (clause 5 asserts the guard control needle was seen).
- Writes only inside `mktemp` directories it removes.

## Usage examples
```bash
# the release-gating check
bash scripts/gates/cm_jev_bootstrap_idempotent.sh

# inspect a different hook and use the real bootstrap binary explicitly
JEV_HOOK_FILE=/path/to/post_update_hook.sh \
  JEV_BOOTSTRAP_STUB=/path/to/scripts/jev/bootstrap.sh \
  bash scripts/gates/cm_jev_bootstrap_idempotent.sh
```
No CLI flags — environment-driven. `--quiet`/`--root` are **not** supported.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | `GREEN` — every clause holds. |
| `1` | `RED` — at least one clause fails (e.g. non-identical digests, missing marker block, `--defer` not exiting 0). |
| `2` | BLIND — a required input could not be read, so no verdict is possible. |

## Edge Cases
- **Real bootstrap absent** → a fixture stub is used and the run says so in a `NOTE`. A NOTE does not change the
  verdict, but it *does* mean the green is a green over the stub — read it before claiming the wizard works.
- **Non-idempotent wizard** → clause 2's digest comparison fails ⇒ RED. This is the load-bearing clause: it is what
  makes the pull-time auto-trigger safe.
- **`--defer` not exiting 0** → RED; a deferral that reports failure would make the hook's bound-deferral path
  unusable.
- **Submodule absent** → clause 4 asserts the managed-clone fallback pins to the `helix-deps.yaml` ref. A fallback
  cloning an unpinned or moving ref fails.
- **Hermeticity is asserted, not assumed**: clause 5 checks that no run reached the network or a real tool, and that
  the guard's control needle was seen.

## Internal behaviour
1. Resolves the hook file, the bootstrap binary and the fixture deps source.
2. Clause 1: greps the hook for the bootstrap invocation marker block.
3. Clauses 2–3: runs the bootstrap twice with `--non-interactive` in a fixture host, digests the resulting state and
   compares; then runs `--defer` and requires exit `0` plus the pending stamp.
4. Clause 4: simulates submodule absence and asserts the managed clone is pinned to the `helix-deps.yaml` ref.
5. Clause 5: asserts hermeticity (no network/real-tool call; the guard control needle was observed).
6. Prints one `ok:`/failure line per clause plus the `GREEN`/`RED` verdict.

## Paired mutation
`scripts/gates/cm_jev_bootstrap_idempotent_mutation_test.sh` is the §1.1 paired mutation and the file the release
suite invokes. It makes the stub bootstrap write a non-deterministic value on the second run (must RED), removes the
hook marker block (must RED), and makes `--defer` exit non-zero (must RED) — proving all three clauses can refuse.

## Related scripts
- `scripts/jev/bootstrap.sh` — the wizard under test (§11.4.281).
- `scripts/post_update_hook.sh` — the pull-time auto-trigger the marker block lives in.
- `scripts/gates/cm_jev_detection.sh`, `cm_jev_wiring.sh`, `cm_jev_token_reduction.sh` — the sibling Jev gates.
- `helix-deps.yaml` — the pinned refs clause 4 asserts against.
- `Constitution.md` §11.4.281, §11.4.279, §11.4.286 — the anchors.

## Last verified
2026-12-04T19:40:00Z — `bash scripts/gates/cm_jev_bootstrap_idempotent.sh` → exit `0`:

```text
CM-JEV-BOOTSTRAP-IDEMPOTENT ok: clause 5: every bootstrap run was hermetic (no network / real-tool call; guard control needle seen)
CM-JEV-BOOTSTRAP-IDEMPOTENT: GREEN
```
