# install_timer.md — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T21:39:40Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Side effects](#side-effects)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/credscan/install_timer.sh` (a CLI in `scripts/credscan/`).

## Overview

Idempotent installer for the credscan `systemd --user` timer. It copies the engine and the wrapper into
`~/.local/lib/credscan` and the two unit files into `~/.config/systemd/user`, runs `systemctl --user daemon-reload`,
and stops there unless asked for more.

Three things it deliberately does NOT do, and each is a trap for a reader who assumes otherwise:

1. it does NOT install the `UserPromptSubmit` hook and does NOT touch any `settings.json`;
2. it does NOT enable the timer unless `--enable` is passed;
3. it NEVER creates a baseline by scanning — a baseline arrives only from `--seed-baseline FILE` (an existing
   counts-only file, shape-validated) or from an explicit `credscan.py baseline` run by the operator.

## Prerequisites

- `bash`, `install`, `systemctl` (with a user session for `daemon-reload`), `python3` (only for seed validation).
- `$HOME` set (all destinations are under it).

## Usage examples

```sh
bash install_timer.sh --dry-run                       # print the plan, change nothing
bash install_timer.sh                                 # install files + daemon-reload, timer NOT enabled
bash install_timer.sh --seed-baseline ~/baseline.json # install and place an existing baseline (0600)
bash install_timer.sh --enable                        # install and enable --now the timer
```

| Flag | Meaning |
| --- | --- |
| `--dry-run` | print every action with a `[dry-run]` prefix instead of performing it (including `daemon-reload`) |
| `--enable` | additionally `systemctl --user enable --now credscan-check.timer` |
| `--seed-baseline FILE` | copy an existing validated baseline to `$STATE/baseline.json` (0600) unless one is already there |
| *(anything else)* | `unknown argument: <a>`, exit 64 |

Measured with `--dry-run` (paths abbreviated):

```text
plan: engine+wrapper -> /home/<u>/.local/lib/credscan ; units credscan-check.service credscan-check.timer -> /home/<u>/.config/systemd/user ; state /home/<u>/.local/state/credscan
[dry-run] mkdir -p -- …
[dry-run] chmod 700 -- …/.local/state/credscan
[dry-run] install -m 0755 -- …/scripts/credscan/credscan.py …/.local/lib/credscan/credscan.py
[dry-run] install -m 0755 -- …/scripts/credscan/credscan_check_timer.sh …/.local/lib/credscan/credscan_check_timer.sh
[dry-run] install -m 0644 -- …/systemd/credscan-check.service …
[dry-run] install -m 0644 -- …/systemd/credscan-check.timer …
note: no baseline at …/.local/state/credscan/baseline.json - the timer will report baseline_missing until the operator creates one
[dry-run] systemctl --user daemon-reload
timer not enabled (pass --enable, or: systemctl --user enable --now credscan-check.timer)
→ exit 0
```

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | files installed (or the dry-run plan printed) |
| 2 | the seed file is missing, or is not a credscan counts-only baseline (`schema==1`, `counts_only==true`, `files` an object) |
| 64 | unknown argument (the `--seed-baseline` value is also required), a `systemctl` in the `--enable` path failing surfaces as a non-zero exit from `set -e` |
| other | any failing `install`/`mkdir` aborts under `set -eu` |

## Edge cases — what a reader gets wrong

- **Installing is not enabling.** After a plain run the units exist and the timer is inactive; the last line says
  so. A reader who assumes "installed" means "running" will have no scans at all.
- **Installing does not produce a working check.** Without a baseline every tick exits 2 with
  `baseline_missing` — the installer prints exactly that note.
- **`--seed-baseline` does not overwrite an existing baseline** ("baseline already present, not overwritten"), so a
  second run cannot silently accept new exposure.
- **The seed is shape-validated by an inline `python3 -I` assertion**, not by trusting the extension; a JSON file
  with the wrong schema is rejected with exit 2.
- **`--dry-run` still prints the `systemctl` line**, but does not run it; the `--enable` branch in dry-run mode also
  only prints.
- **`daemon-reload` failure is a warning**, not a failure (it needs a user D-Bus session; a bare cron context
  prints "warning: daemon-reload failed").
- **The hook is out of scope here.** Enabling the interactive protection is a separate, deliberate act — this
  installer touches no `settings.json`, which is what makes it safe to run in a loop.
- **The default state dir path is used in the note and the chmod**, so `CREDSCAN_STATE_DIR` moves the baseline
  location, and a timer unit that does not carry that variable will look in the default one.

## Side effects

Creates `~/.local/lib/credscan` and `~/.config/systemd/user`, copies four files (0755 for the two scripts, 0644 for
the two units), creates `~/.local/state/credscan` (0700), optionally installs a baseline (0600), and runs
`systemctl --user daemon-reload` (and `enable --now` with `--enable`).

## Internal behaviour

Parse the three flags (unknown → 64) → validate the seed file with `python3 -I` when given → compute `LIB`, `UNITS`,
`STATE` → print the plan → `run` each action (printing instead of executing under `--dry-run`) → seed the baseline
when absent → warn when no baseline exists → `daemon-reload` → `enable --now` only with `--enable`.

## Related scripts

| File | Relation |
| --- | --- |
| [credscan_check_timer](credscan_check_timer.md) | The wrapper the service unit runs |
| [credscan](credscan.md) | The engine it installs, and the tool that creates the baseline it needs |
| [credscan_hook](credscan_hook.md) | NOT installed here — the interactive half is a separate act |
| [test_credscan](test_credscan.md) | Its `Units` class asserts the dry-run plan and the unit contents |

## Last verified

2026-12-04 (source read in full; `--dry-run` executed — the plan above is the real output, exit 0, nothing was
installed).
