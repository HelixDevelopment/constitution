# multitrack_config.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Caller contract](#caller-contract)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.167 / §11.4.111 / §11.4.10 / §11.4.133
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/multitrack_config.sh`

## Overview

This is a **sourced library, not a CLI**. `source` it and call its functions; it
is read-only by design — every destructive drive operation lives in a different
script, behind `--apply` + root + confirmation.

It owns four jobs:

1. resolve which host this is and which per-host YAML applies,
2. load that YAML into `MT_*` shell variables,
3. detect the *live* drives and match them to tracks **by stable serial**
   (§11.4.111 — never by `/dev/nvmeXn1` enumeration index),
4. compute the track→drive→mount plan (1 drive = system only; 2 = system + 1
   track; N = system + N−1 tracks, in `tracks` order).

## Prerequisites

- `awk`; `lsblk` only in real (non-fixture) detection mode.
- An explicit config at `config/multitrack/<hostname>.yaml` (schema_version: 1)
  or via `MT_CONFIG` / `MT_CONFIG_DIR`.
- For deterministic tests: `MT_FIXTURE_DRIVES` — a newline list of
  `SERIAL|DEV|MOUNTS|HASCHILD` lines that replaces live `lsblk` entirely. No
  root, no hardware.

## Caller contract

```text
. scripts/multitrack/multitrack_config.sh
MT_HOST=$(mt_resolve_host)
cfg=$(mt_config_file "$MT_HOST") || exit 1
mt_load_config "$cfg"            # sets MT_TRACK_COUNT, MT_TRACK_<i>_*
mt_detect_drives                 # prints SERIAL|DEV|MOUNTS|HASCHILD rows
mt_plan                          # prints TRACK ... lines + TRACKS_READY=<n>
mt_protect_guard "$dev" "$serial" "$mounts"   # 0 = SAFE, 1 = PROTECTED
```

Other exported helpers: `mt_repo_root`, `mt_config_dir`, `mt_load_default_config`,
`mt_default_mode_notice`, `mt_resolve_and_load`, `mt_load_pool`,
`mt_config_conductor`, `mt_config_excluded_aliases`, `mt_config_worktree_subdir`,
`mt_config_fallback_signatures`, `mt_read_disk_mounts`, `mt_live_serial`,
`mt_serial_protected`, `mt_mounts_protected`, `mt_confirm_serial`,
`mt_verify_live_serial`.

Variables set for the caller: `MT_HOSTNAME`, `MT_MACHINE_ID`,
`MT_PROTECTED_SERIALS`, `MT_TRACK_COUNT`, and per track
`MT_TRACK_<i>_{ID,SERIAL,MOUNT,ROLE,FS}` for `i = 1..MT_TRACK_COUNT`.

## Edge cases and failure modes

- **Empty/absent config is not defaulted quietly in production paths.** There is
  a default single-track fallback (`mt_default_mode_notice` announces it); a
  consumer that requires a real host config sets `MT_REQUIRE_HOST_CONFIG=1` and
  then absence is a hard failure rather than a plausible-looking default.
- **`mt_protect_guard` is the belt-and-suspenders**: it refuses a drive whose
  serial is protected *or* whose parent disk carries `/`, `/boot` or `/home`
  mounts. Skipping it makes a drive-formatting caller dangerous.
- **`mt_config_excluded_aliases` matches WHOLE aliases** — `claude10` listed
  does not exclude `claude1` (§11.4.201(7)(a), the carrier trap).
- The library prints **nothing** on a normal load; anything on stdout other than
  the documented `mt_detect_drives`/`mt_plan` shapes means a drift-bearing config.

## Related scripts

- [`multitrack.sh`](multitrack.md) — consumes the config for its report.
- [`multitrack_resolve_worktree.sh`](multitrack_resolve_worktree.md) — maps
  aliases positionally onto the configured tracks.
- [`multitrack_device_lock.sh`](multitrack_device_lock.md) — uses `mt_load_pool`
  for the device pool + lease policy.
- [`multitrack_fallback_monitor.sh`](multitrack_fallback_monitor.md) — uses
  `mt_config_fallback_signatures` to override the rate-limit signature set.

## Last verified

2026-12-04 — function list and variable names re-read from the working tree.
