# test_disk_floor_red.sh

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

T145 RED test for `host/host_report.py floor` — SpecKit-004 User Story 6, plan T-F05, contract
`host-resource-attribution.md`, memory card 2026-09-24b. The task line it implements:

> "golden: a simulated free-space drop below the largest floor raises the alert before a planned heavy task;
> negative control: ample space raises none."

`floor` reads **real** free space via `df` by default. The suite pins a deterministic value through
**`FC_FLOOR_FREE_KB`**, documented as "analogous to `host_guard.sh`'s own `FC_GUARD_*` injectable-override
convention" — an established house pattern, not an invention local to this test.

The floors come from the suite's own `fastcycle.yaml`: `codegraph_launcher_floor: 20` and
`build_output_estimate: 30`, so the largest floor is **30 GiB**. The two cases are therefore a clean pair at 10 GiB
and 500 GiB.

## Prerequisites

- `bash`, `python3`, `df`-capable host (irrelevant to the pinned cases but relevant to the tool's default path),
  `mktemp`.
- `host/host_report.py` at `$FC_ROOT/host/host_report.py`.
- The repository root, because the suite `cd`s to `$REPO_ROOT` before running the tool — the tools resolve paths
  relative to it.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_disk_floor_red.sh
```

```bash
# the two pinned simulations, as the suite runs them
FC_FLOOR_FREE_KB=$((10 * 1024 * 1024)) python3 scripts/fastcycle/host/host_report.py floor --config cfg.yaml --out bad.json
FC_FLOOR_FREE_KB=$((500 * 1024 * 1024)) python3 scripts/fastcycle/host/host_report.py floor --config cfg.yaml --out ok.json
```

`FC_FLOOR_FREE_KB` is the only injectable override; it is an input to the tool, not a control of the suite.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | `SUMMARY pass=N fail=0` — every assertion held. |
| `1` | Any `FAIL`, **or** `host_report.py` absent (which prints `RED: host_report.py absent` and an immediate `SUMMARY pass=0 fail=1`). |

The interesting codes are the **tool's**, and they encode the alert:

- **`1` is the alert.** 10 GiB free with a 30 GiB floor must produce `exit 1` **and** an output document. A caller
  that treats `1` as "tool error" reads a correct pre-flight warning as a crash.
- **`0` is no-alert.** 500 GiB free must produce `exit 0` and a document with `alert: false`.
- The suite itself only ever emits `0`/`1`, and its terminal statement is `[ "$FAIL" -eq 0 ]` after the `SUMMARY`
  line — success is that test's status.
- Note the asymmetry with C-001: here `1` is the *desired* outcome of the golden case, not a finding about the test.
  The suite never uses `2`, `3`, `4` or `77`.

## Internal behaviour

- Writes a `fastcycle-config/v1` config into the scratch root with **empty** `attribution_roots`,
  `session_scratch_roots` and `hardlink_mirror_roots`, a deliberately non-existent
  `worktree_prefix: ".claude/worktrees-does-not-exist-t145"`, the two floors above, and a
  `needle_scratch_dir` under `qa-results/fastcycle/`. The empty roots are what keep the run from scanning the real
  host — a scan of the operator's actual trees would make the case non-deterministic and slow.
- Runs the golden case at 10 GiB and asserts **both** the exit code and the document shape: `alert` is `True` and
  `largest_floor_gib == 30` (compared as a number, accepting `int` or `float`, so `30` and `30.0` both pass).
- Runs the negative control at 500 GiB and asserts `exit 0` and `alert: false`. Without this half, an implementation
  that always alerts would pass the golden case.
- Asserts a third, easy-to-miss property on the ample-case document: **`wal_checkpoint_proposal`** must be an object
  with `operator_confirmed: false` and `codegraph_safe.sh` named in its `mechanism`. That encodes the
  "propose, never auto-apply" rule: the floor tool may *suggest* a WAL checkpoint and must reuse the existing
  `codegraph_safe.sh` wrapper rather than inventing a second checkpoint mechanism.
- `cd "$REPO_ROOT"` before every tool invocation, so config-relative paths resolve the way they do in production.

## Edge cases

- **The `df` path is not exercised.** Both cases pin `FC_FLOOR_FREE_KB`, so the default real-disk path — and the
  parse of `df`'s output format, which differs across `coreutils`/BusyBox/BSD — is untested here. That is an honest
  gap, not a claim.
- **The floors are fixture data**, so a change to `floors_gib` in a real config does not change this test; it tests
  the *comparison*, not the operator's chosen numbers.
- **`largest_floor_gib == 30` is asserted by value**, which means adding a third floor to the fixture would silently
  change which floor is "largest" — the number in the assertion is the anchor.
- The `worktree_prefix` that cannot exist is deliberate: it guarantees the attribution scan finds nothing.
- A missing tool produces `exit 1` with a `SUMMARY` line, not a `77` skip; this file has no topology-skip path at all.

## Related scripts

- `scripts/fastcycle/host/host_report.py` — the tool under test (`floor` subcommand).
- `scripts/codegraph/codegraph_safe.sh` — the single writer entry the `wal_checkpoint_proposal` must name rather
  than reimplement.
- `scripts/fastcycle/lib/host_guard.sh` — the `FC_GUARD_*` injectable-override convention `FC_FLOOR_FREE_KB`
  follows.
