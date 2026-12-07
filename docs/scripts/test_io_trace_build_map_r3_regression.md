# test_io_trace_build_map_r3_regression.sh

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

T085 US2 Round 3 remediation regression (**R3-B1 BLOCKING + R3-I1 IMPORTANT**, 2026-10-02) against the
real `io_trace.sh` and `lib/io_trace_build_map.py`.

**R3-B1 is the finding worth reading.** The B-R2-3 device-safety classifier is a **text-only deny-list
that, by construction, can never be complete**. The Round 3 reviewer measured it against this project's own
corpus: **675 of 1244** of the real `device/rockchip/rk3588/tests/*.sh` files classified as *not*
device-mutating by text alone — including a real, named file, `test_api_proxy_pinning_census.sh`, which
reaches `adb -s <real D1 serial>` only through a sourced library's `ADB="${ADB:-adb}"` variable. A
deny-list cannot see a command name assembled at runtime.

**R3-I1** is the sibling defect in the same file: `retrace()`'s process-group kill ran **only on the
timeout path**, so a gate that backgrounded a detached grandchild and returned *normally* left that
grandchild running.

## Prerequisites

- `sh`, `python3`.
- `scripts/fastcycle/gates/io_trace.sh`, `lib/io_trace_build_map.py`.
- The real corpus file `device/rockchip/rk3588/tests/test_api_proxy_pinning_census.sh` for Section A —
  classification only, the file is **never executed**.
- `adb` optional; when absent the device-untouched check is honestly SKIPped.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_io_trace_build_map_r3_regression.sh
```

```bash
# Section A alone: classify the real corpus file READ-ONLY
sh -c 'grep -c adb device/rockchip/rk3588/tests/test_api_proxy_pinning_census.sh'
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All checks held — the `Usage:` line states `Exit: 0 all checks held; 1 any FAIL.` |
| `1` | Any FAIL, or a setup/assertion abort. |

No `2`/`3`/`4` from the suite itself. The file does contain `sys.exit(0 if is_device is False else 1)` and
similar inside heredocs — those grade the *tool's* classification answers, not the suite's verdict.

## Internal behaviour

- **Two-layer fix, proven separately.** (a) PRIMARY, defence-in-depth: every script build-map hands to
  `retrace()` in default (no `--allow-device-scripts`) mode now runs inside a sandbox where `adb`,
  `fastboot`, `upgrade_tool`, `rkdeveloptool`, `uhubctl` and `tuya_control` are each replaced by a stub
  that never forwards to the real binary. (b) SECONDARY: the classifier's own patterns are widened to catch
  every real unflagged shape the review demonstrated.
- **The sandbox proof is deliberately adversarial.** The suite drives a script whose command name is built
  by **string concatenation**, so the literal substring `adb` appears **nowhere** in its source text. The
  classifier cannot possibly see through it, which is the point: the stub sandbox must hold anyway.
- **Section A classifies a real corpus file read-only**, never executing it — the reviewer's measured
  675/1244 figure rests on exactly such classification runs.
- Scratch corpora are built by the file itself under `mktemp -d`; the real
  `device/rockchip/rk3588/tests/` tree is never a target (§11.4.199 / §12 / §11.4.225).
- `adb devices` is captured before and after the file and asserted byte-identical.

## Edge cases

- **A deny-list can never be complete.** This is the finding, not a footnote: the primary defence is the
  stub sandbox, and the widened patterns are explicitly labelled **SECONDARY**. Reading the classifier as
  the safety mechanism inverts the design.
- **`--allow-device-scripts`.** The opt-out is a real, pre-existing escape and is asserted to still work —
  which also means a caller who passes it gets no sandbox at all.
- **Normal-return killpg.** A gate that backgrounds a grandchild and exits `0` must still have the group
  reaped; only the timeout path was covered before R3-I1.
- **Sequential rounds.** This is round 3 of a documented chain (see Related scripts). Round 4 then showed
  the PATH/env sandbox of round 3 was itself bypassable, so this file's guarantees are superseded, not
  final.

## Related scripts

- `docs/scripts/io_trace_build_map.md` — the tool under test.
- `docs/scripts/test_io_trace_build_map_device_safety_r2_regression.md` — round 2 (B-R2-3), the deny-list
  this round admits is insufficient.
- `docs/scripts/test_io_trace_build_map_r5_regression.md` — round 5 (R4-B1), where the PATH/env sandbox is
  replaced by namespace isolation.
- `docs/scripts/test_batch_bisect_r3_regression.md` — the `batch_bisect.py` half of R3-I1.
- `docs/scripts/fc_common.md` — the shared device-sandbox helpers this family converged on.
