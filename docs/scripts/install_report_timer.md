# install_report_timer — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T08:36:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Sharp edges](#sharp-edges)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/jev/hooks/install_report_timer.sh` (32 lines).
Tests: `tests/jev/`; installs the timer that runs [`jev-report`](jev-report.md).

## Overview

Installs the daily `jev-report` `systemd --user` timer. **Dry-run by default**, like every other
installer in this tree.

```sh
install_report_timer.sh            # print what would be written/run; change nothing
install_report_timer.sh --apply    # write ~/.config/systemd/user/jev-report.{service,timer},
                                   # daemon-reload, enable --now the timer
```

`JEV_INSTALL_NO_SYSTEMCTL=1` writes the unit files but skips **every** `systemctl` call — the seam
that makes the installer testable on a host without a user session.

## Prerequisites

- `bash`, `systemd --user` for the `--apply` path.
- `jev-report.sh` as a sibling.

## Usage

```sh
install_report_timer.sh [--apply] [--help]
```

`--help` prints the header block itself (`sed -n '2,/^set -uo/p' "$0"`), so the usage text and the
in-file documentation can never disagree.

## Exit codes / failure contract

| Code | Meaning |
| --- | --- |
| `0` | ok (dry run printed, or apply succeeded) |
| `1` | a step failed |
| `2` | usage — an unknown argument |

An unknown argument is `2`, not silently ignored: an installer that accepts `--aply` and then does
nothing is the defect that makes operators believe a timer is installed when it is not.

## Sharp edges

- **Never touches system-level units.** A `--user` timer is the only thing written; a system unit
  would need root and would run outside the operator's session.
- **The hook wiring is a template only and is never auto-installed.** `settings-hooks.json.tmpl`
  ships beside the units; wiring a session hook is the operator's edit. This is the same discipline
  as the guard hooks: shipping a hook is not registering it, and pretending otherwise produces a
  green "installed" message for a hook that never fires.
- The default is dry-run. A first run that silently wrote units and enabled timers would change the
  host's scheduled work without a request.

## Edge cases

- `JEV_INSTALL_NO_SYSTEMCTL=1` writes the units and skips `daemon-reload`/`enable` — the files exist
  but nothing runs. Use it for tests and for hosts where systemd is managed elsewhere.
- A timer enabled while the service path is wrong fails at the first fire, not at install time; the
  `--apply` step therefore prints the resolved paths so a wrong path is visible before the first
  silent failure.

## Internal behaviour

Parse arguments → render the `.service` and `.timer` units → print (dry run) or write them →
`daemon-reload` → `enable --now` the timer, unless `JEV_INSTALL_NO_SYSTEMCTL=1`.

## Related scripts

- [`jev-report`](jev-report.md) — what the timer runs.
- [`jev-calibrate-schedule`](jev-calibrate-schedule.md) — the sibling timer installer for calibration.
- `settings-hooks.json.tmpl` — the hook template that is never auto-installed.

## Last verified date

2026-12-05 — the whole file (32 lines) read at this revision. Not executed.
