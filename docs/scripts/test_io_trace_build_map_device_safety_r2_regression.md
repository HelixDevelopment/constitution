# test_io_trace_build_map_device_safety_r2_regression.sh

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

T085 US2 Round 2 remediation regression (**B-R2-3, DEVICE-SAFETY CRITICAL**, 2026-09-30) for
`scripts/fastcycle/gates/lib/io_trace_build_map.py`.

The suite proves three independent fixes landed for the Round 2 NO-GO finding:

1. A script matching a device-mutating pattern (`adb`, `reboot`, `settings put`, flash tooling, `rm -rf`
   outside a scratch tree) is **SKIPped by default**; it is traced only with `--allow-device-scripts`.
2. A timed-out trace kills the **whole process group**, not merely the direct child — a backgrounded
   grandchild does not survive.
3. A script whose last recorded `trace_status` was `error` or `timeout` is **always re-attempted** on the
   next run, even with an unchanged content hash — never silently served as a stale permanent cache hit.

## Prerequisites

- `sh`, `python3`.
- The real `scripts/fastcycle/gates/io_trace.sh` and `lib/io_trace_build_map.py`.
- `adb` is **optional**. When absent, the final device-untouched check is honestly SKIPped, not fabricated.
- Boards may be attached: the suite is written so they are never touched.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_io_trace_build_map_device_safety_r2_regression.sh
```

```bash
# the safety invariant, checked independently at any time
adb devices
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held — `== Summary: ok N / NOT ok 0 ==` **and** `adb devices` byte-identical before/after. |
| `1` | Any check failed, **or** any of the earlier setup/assertion steps aborted (`exit 1` inside the setup blocks). |

Note the shape of the final verdict, which is unusual for this test family: it is
`if [ "$FAIL" -gt 0 ]; then exit 1; fi` followed by an explicit `exit 0`, rather than the file-final
`[ "$FAIL" -eq 0 ]`. The result is identical; the authoring style is not, so a reader grepping for the
usual trailing test will not find it.

When `adb` is absent the suite still exits `0` if every other check held — the device-untouched assertion
is a SKIP. Read the `NOTE:` line before treating exit `0` as "boards confirmed untouched".

## Internal behaviour

- **Isolation is structural, not conventional.** The header is explicit that this file NEVER points
  build-map at the real `device/rockchip/rk3588/tests/` tree. Every fixture lives in an isolated
  `mktemp -d` scratch directory that the file constructs itself and deletes on exit. This honours the same
  refusal the Round 2 reviewer made: they declined to run build-map against the real tree with boards
  attached, and the test's own construction refuses on the same grounds (§11.4.199 exact reproduction,
  §12 / §11.4.225 host safety).
- **The device-untouched check is captured around the ENTIRE run.** `adb devices` output is taken before
  and after the whole suite and asserted **byte-identical** as the final, independent safety check — the
  header calls it exactly that. It is the strongest assertion in the file: even a correct-looking verdict is
  discarded if any board state moved.
- The three fix halves are probed separately: the classify-and-skip path (including
  `--allow-device-scripts` as the opt-out), a backgrounded-grandchild survival probe against the killpg
  path, and a two-run cache probe where the recorded `trace_status` is `error`/`timeout` with an unchanged
  content hash.

## Edge cases

- **`adb` not on PATH.** `HAVE_ADB=0`, the before/after capture is empty, and the final check prints
  `NOTE: adb not on PATH -- device-untouched final check will be SKIPPED (honest, not fabricated)`. The
  suite does not pretend to have proven non-interference.
- **`rm -rf` inside a scratch tree.** The classifier's pattern is "outside a scratch tree", so a fixture
  that cleans its own `mktemp` directory must NOT be classified as device-mutating.
- **A grandchild that outlives the timeout.** Precisely the second fix; a killpg that only reaps the direct
  child leaves the grandchild running and the check fails.
- **Not covered.** The classifier is a **text-only deny-list** and by construction can never be complete.
  That limitation is why the sandbox fix in `test_io_trace_build_map_r3_regression.sh` exists — this file
  proves the deny-list plus killpg plus cache-invalidation fixes, not that the deny-list is sufficient.

## Related scripts

- `docs/scripts/io_trace_build_map.md` — the tool under test.
- `docs/scripts/test_io_trace_build_map_r3_regression.md` — R3-B1/R3-I1, where the text-only classifier is
  admitted insufficient and replaced by a stub sandbox.
- `docs/scripts/test_io_trace_build_map_r5_regression.md` — R4-B1, where the PATH/env sandbox is itself
  shown bypassable.
- `docs/scripts/io_trace.md` / `docs/scripts/io_trace_parse.md` — the tracing entry point and parser.
