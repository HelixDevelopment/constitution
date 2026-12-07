# test_io_trace_build_map_r5_regression.sh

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

T085 US2 Round 5 remediation regression (**R4-B1 BLOCKING**, 2026-10-02) against the real
`io_trace.sh build-map` CLI entry point.

Round 4's independent review took the Round 3 PATH/env device sandbox and **bypassed it two ways, against
the committed code, printing real device serials from the review host's real adb server**:

1. **Absolute path with a split command name** — `"$ANDROID_HOME/platform-tools/a""db"`. The name is split
   across two adjacent strings, so neither `adb` nor the full command appears as a contiguous substring
   anywhere the classifier or the old "env key contains `adb`" denylist could see. `ANDROID_HOME` is not
   itself named `adb`, so it survived the denylist untouched.
2. **Raw socket** — a `python3` TCP connection straight to `127.0.0.1:5037`, the adb server's own protocol
   port, sending `host:devices`. No adb binary is involved at all, so **no PATH or env manipulation can ever
   see or stop it**.

## Prerequisites

- `sh`, `python3`.
- `scripts/fastcycle/gates/io_trace.sh`, `lib/io_trace_build_map.py`, and `fc_common.py` (the namespace
  sandbox lives there).
- Unprivileged Linux user+network+mount **namespaces** available on the host — the sandbox depends on them.
- Optionally the real attached boards, whose `adb devices` output the suite asserts byte-identical.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_io_trace_build_map_r5_regression.sh
```

Exit status is documented in the script's own `Usage:` line: **`Exit: 0 all checks held; 1 any FAIL.`**

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All checks held — including the `--allow-device-scripts` opt-out and the fail-closed refusal path. |
| `1` | Any FAIL. |
| `4` | **The tool's**, asserted here: `io_trace_build_map.main()` refuses to run at all in default mode — fail-closed, `EXIT_BLIND` — when the namespace-isolation precondition cannot be proven on this host. `EXIT_BLIND = 4` in the module, matching C-001 row 4 and `docs/scripts/io_trace_build_map.md`. |

The `4` row is a **deliberate contradiction of "just run it unsandboxed"**: when isolation cannot be
proven, the tool produces no map rather than a map built under an unreproducible safety posture. A caller
that treats `4` as a generic failure and retries will loop forever on a host that lacks namespaces.

## Internal behaviour

- The fix is the **§11.4.227 shared primitive**, adopted on the Round 4 reviewer's explicit "before
  Round 5" recommendation: `fc_common.py` now ships
  `wrap_device_sandbox_argv` / `device_sandbox_env` / `device_sandbox_namespace_available`.
- It isolates the underlying **ACTION**, not the command name: a fresh, unprivileged Linux
  user+network+mount namespace gives the sandboxed process its own loopback interface, **down by default**,
  so connecting to `127.0.0.1:ANY-PORT` fails with `ENETUNREACH` — regardless of which binary or socket
  attempts it, real absolute-path adb included. That is what closes bypass 2, which no PATH trick could.
- `retrace()` wraps every traced script's argv through this primitive in default (non-
  `--allow-device-scripts`) mode. `main()` REFUSES to run at all if the namespace precondition cannot be
  proven — fail-closed, `EXIT_BLIND`.
- The suite drives the **real `build-map` invocation**, not a unit-level function call, because the Round 4
  reviewer's own repro was against the real CLI. It also points at the **real adb server already running on
  the host** rather than a mock — deliberately the same environment the reviewer used.
- `adb devices` is captured before and after every section and asserted byte-identical.

## Edge cases

- **Host without user namespaces** (hardened kernel, container without `CAP_SYS_ADMIN`). The precondition
  cannot be proven, so default-mode `build-map` exits `4` and produces no map. That is the designed
  behaviour, not a bug — and it means this suite cannot fully pass on such a host.
- **`--allow-device-scripts`.** Asserts the opt-out still works exactly as before: sandboxing is skipped
  entirely when the flag is given, so the flag is both the escape hatch and the residual risk.
- **`unshare` present but denied.** `device_sandbox_namespace_available` reports availability rather than
  assuming kernel support; a binary that exists while the syscall is refused must not be read as available.
- **Cumulative chain.** This is round 5 of a documented sequence; the namespace primitive supersedes the
  round-3 PATH/env sandbox, and the round-2 deny-list is not a safety mechanism.

## Related scripts

- `docs/scripts/io_trace_build_map.md` — the tool; records `EXIT_BLIND = 4` and the `2`-vs-`4` history.
- `docs/scripts/test_io_trace_build_map_r3_regression.md` — round 3 (R3-B1), the PATH/env sandbox this
  round replaces.
- `docs/scripts/test_io_trace_build_map_device_safety_r2_regression.md` — round 2 (B-R2-3), the deny-list
  origin of the chain.
- `docs/scripts/fc_common.md` — home of the `device_sandbox_*` helpers.
