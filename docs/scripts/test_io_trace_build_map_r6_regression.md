# test_io_trace_build_map_r6_regression.sh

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

T085 US2 Round 6 remediation regression (**R5-B1 BLOCKING**, device-safety critical, 2026-10-02) against
the real `io_trace_build_map.py build-map` CLI entry point in its default sandboxed mode.

Round 5's review reproduced **two** ways a traced script could still reach the real host from inside the
committed raw-`unshare` device sandbox — and both reproduced against the real D-Bus session bus / USB
subsystem on a development host:

1. **The D-Bus escape.** The mount namespace hid only `/dev/bus/usb`, so `/run/user/<uid>/bus` stayed fully
   reachable. A traced script could run `systemd-run --user -- <any command>` (reached through a **split
   binary-name construction** the classifier never saw) and ask the **real host-side systemd --user
   manager** — a process entirely outside every sandbox namespace — to run that command with full host
   network and adb access. Reproduced live: trace status `ok`, both real board serials returned, and a probe
   read the host's real `/proc/net/dev` (`eno1`, `wlp70s0` with live traffic counters).
2. **`umount` reversibility.** The sandboxed process is root inside its own user namespace, so it could
   `umount /dev/bus/usb` and open the real USB device node underneath — demonstrated by reading the USB
   descriptor back.

## Prerequisites

- `sh`, `python3`, **`bwrap` (bubblewrap)** — the sandbox mechanism changed to bwrap in this round.
- A host whose root-mapped user namespace is usable; Section D is skipped when it is not.
- `scripts/fastcycle/gates/io_trace.sh` and `lib/io_trace_build_map.py`; the `wrap_device_sandbox_argv`
  primitive in `fc_common.py`.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_io_trace_build_map_r6_regression.sh
```

## Exit codes

The script documents its own contract in the header (`Usage:` / `Exit:` lines 98–100):

| Code | Meaning |
| --- | --- |
| `0` | All checks held, every section ran. |
| `1` | Any FAIL. |
| `77` | **Every other check held, but Section D was SKIPPED** — the root-mapped user namespace needed for the consumer-data/topology section was unavailable. The script prints `not a full PASS` and `reason=topology_unsupported` with it. |

Exit `77` is the important reading hazard, and this guide states it plainly: **`77` is not a pass.** The
suite deliberately refuses to exit `0` when a section could not run, so a caller that only treats `1` as
failure — or that checks `!= 0 && != 1` — will silently accept an incomplete run. `77` is also **not a
C-001 code**; C-001's closed set is `0..4`, and `77` sits outside it as an explicit third outcome class.

## Internal behaviour

- The mechanism changed from raw `unshare` to **bwrap**, with the primary fix for bypass 1 being to **hide
  the capability, not extend the pattern list**: `/run/user/<uid>/bus`, `$XDG_RUNTIME_DIR/bus` and
  `/run/dbus/system_bus_socket` joined the set of hidden paths. The round-5 reviewer explicitly warned
  that expanding classifier patterns is trivially defeated by binary-name splitting, so this round does not
  try.
- The primary fix for bypass 2 is `--disable-userns`, bwrap's kernel-level primitive that makes **any**
  further user-namespace creation inside the sandbox fail outright. The module's own research for this fix
  found — and this file's **Section C mutation reproduces** — that a capability-bounding-set-only
  mitigation is **insufficient**: a sandboxed process can simply re-`unshare` a fresh nested user+mount
  namespace and regain a full capability set regardless of the outer process's own bounding set.
- Section A drives the real `build-map` CLI; Sections B/C/D drive
  `fc_common.wrap_device_sandbox_argv()` directly, because that is the exact granularity needed to
  demonstrate the `umount`-reversibility bypass **without ever touching a real USB device node** — per the
  task's explicit instruction to use read-only probes only when demonstrating a pre-fix vulnerability.

## Edge cases

- **Root-mapped user namespace unavailable** (hardened kernel / restricted container). Section D is
  SKIPped and the run exits `77`. Every other section still ran; the suite says so rather than claiming a
  pass.
- **`bwrap` absent.** The sandbox precondition cannot be met; in default mode the tool fail-closes rather
  than tracing unsandboxed.
- **Read-only demonstration only.** No real USB node is opened by this suite, so a *successful* run proves
  the bypasses are closed for the probes used — not that no other host-reach exists.
- **Round chain.** Round 6 supersedes round 5 (namespace isolation) which superseded round 3 (PATH/env)
  which superseded round 2 (deny-list). Later rounds exist to close later findings.

## Related scripts

- `docs/scripts/io_trace_build_map.md` — the tool under test.
- `docs/scripts/test_io_trace_build_map_r5_regression.md` — round 5 (R4-B1), the namespace sandbox this
  round hardens with bwrap.
- `docs/scripts/test_io_trace_build_map_r3_regression.md` — round 3 (R3-B1).
- `docs/scripts/fc_common.md` — `wrap_device_sandbox_argv` and the sandbox availability probe.
