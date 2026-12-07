# con020_pretrap_window_probe.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T17:41:34Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The `--runtime-probe` consumer DATA for the **CON-020** custody pair. It drives the
live deployment target (`con020_live_target.py`) and reports what that target says
about **itself**: its identity, the fingerprint of the artifact it currently has
installed, and the command that runs the guard against that installed artifact.

This is what makes CON-020's `runtime` evidence class **derived** rather than
asserted (§11.4.226(2), §11.4.289(D)): the harness
(`record_custody_pairs.sh`) executes this probe, receives the live target's own
report, and then runs the reported `guard_cmd` itself. A probe that reports no
`target=` cannot support the class and the pair is refused.

## Prerequisites

- `python3` ≥ 3.9, `git`, `sha256sum`.
- The live target `scripts/custody/probes/con020_live_target.py` (executable).
- The guard `scripts/label-sync/adapters/tests/test_pretrap_window_live.sh`
  (executable).
- A writable deployment root — default `/tmp/constitution-con020-live-target`,
  overridable with `CON020_TARGET_ROOT`.

## Usage examples

```bash
# the three phases the harness runs, in the harness's order
bash scripts/custody/probes/con020_pretrap_window_probe.sh red
bash scripts/custody/probes/con020_pretrap_window_probe.sh ctl
bash scripts/custody/probes/con020_pretrap_window_probe.sh green

# the real recording (this is the only supported way to write the CON-020 pair)
bash scripts/custody/record_custody_pairs.sh --item CON-020 \
     --evidence-class runtime \
     --runtime-probe "bash $PWD/scripts/custody/probes/con020_pretrap_window_probe.sh"

# shut the live target down when you are finished with it
bash scripts/custody/probes/con020_pretrap_window_probe.sh --stop
```

The target also self-exits after its idle timeout (`--idle-timeout`, 600 s as
started by the probe), so a forgotten target never lingers.

## Edge cases

- **`ctl` and `green` deploy identical bytes**, so the live target reports an
  identical `target=` and `fingerprint=` for both. The harness requires exactly
  that: a control needle that does not cover the GREEN's target is refused.
- **A target restart between phases changes the identity** (the pid is part of it)
  and the harness **refuses** rather than passing — the safe failure, not a silent
  downgrade.
- **`red` takes the pre-fix artifact from git** (`$CON020_PRE_FIX_REV` default
  `c2f6b3cb`, i.e. `c2f6b3cb^:<subject>`). A missing revision makes `git show`
  fail, the target answers `status=deploy-refused`, and the probe exits 2.
- **A stale socket with no listener** is removed before a fresh bind, so a crashed
  target never wedges the next run.
- **The probe never computes, adjusts or defaults the three fields** — it prints the
  target's answer verbatim (first occurrence of each key wins, as the harness
  expects).
- Never a recursive delete anywhere (§11.4.287); the probe writes only inside
  `$CON020_TARGET_ROOT` plus one detached target process.

## Internal behaviour

1. Validate `python3`/`git`/`sha256sum`, the target and the guard.
2. `ensure_target` — ask the target on `<root>/target.sock` for `identity`; if it
   does not answer, start it detached (`setsid`) and poll for up to 15 s.
3. Choose the deploy spec for the phase: `git:<pre-fix rev>^:<subject>` for `red`,
   `file:<repo>/<subject>` for `ctl`/`green`.
4. Send `deploy <spec>` to the target; the target installs the bytes, computes the
   sha256 of what it now holds, and answers `target=` / `fingerprint=` /
   `guard_cmd=`.
5. Persist the raw answer to `<root>/probe-<phase>.out`, print the three fields,
   exit 0. Any failure exits 2.

## Related scripts

- `scripts/custody/probes/con020_live_target.py` — the live target this probe drives.
- `scripts/custody/record_custody_pairs.sh` — consumes the three reported fields.
- `scripts/label-sync/adapters/tests/test_pretrap_window_live.sh` — the guard the
  target's `guard_cmd` runs.
- `scripts/custody/custody_sweep.py` — the sweep that then reports CON-020 complete.

## Last verified

2026-12-06 — `red` → `fingerprint=e4a6832f…` (pre-fix); `ctl` and `green` →
`fingerprint=64ad126a…` with an identical `target=` across all three phases; the
harness recorded `PAIR: CON-020 OK class=runtime red_rc=1 ctl_rc=0 green_rc=0x3`.
