# `scripts/lib/wizard_ui.sh` — the one output convention for the wizards

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The prefix table](#the-prefix-table)
- [Banner degradation matrix](#banner-degradation-matrix)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

One logging + banner convention shared by `scripts/setup.sh`, `scripts/update.sh`
and any other script that wants the same look. Before it, `setup.sh` had `hs_ok` /
`hs_warn` / `hs_err` next to a legacy `info` / `warn` / `error` trio that hardcoded
ANSI escapes (so it coloured output **even in a pipe** and polluted CI logs), and
`update.sh` had `say` / `warn` / `vsay` with no prefix at all. Neither printed a
summary of what it changed.

## The prefix table

| level | prefix | stream | meaning |
| --- | --- | --- | --- |
| step | `==> ` | stdout | a step of the plan (numbered when a total is set) |
| info | `  -> ` | stdout | progress / what is happening now |
| ok | `  ok ` | stdout | something was **changed** and verified |
| detail | `  .. ` | stdout | verbose detail |
| warn | `  !! ` | stderr | succeeded with a caveat |
| skip | `  ?? ` | stderr | deliberately not done, **with a reason** |
| error | `  xx ` | stderr | a step **failed** (counted in the summary) |

The five level prefixes are each exactly 5 characters, so a level's text always
starts in column 6 and the level is greppable with an anchored regex. `==>` is
4 characters because it is the step heading.

## Banner degradation matrix

| condition | banner |
| --- | --- |
| `WU_BANNER=never` / `--no-banner` | nothing |
| `WU_BANNER=always` | full art, one static frame, no animation |
| `auto` + TTY + `TERM!=dumb` + no `$CI` | full art with an animated reveal |
| `auto` + pipe / CI / `TERM=dumb` / `--quiet` | one title line, no art |
| art requested but unreadable | title + an honest reason, never a blank box |

The reveal **appends** rows instead of redrawing with cursor-up escapes, so the
animation itself can never leak terminal control sequences; only colour escapes
can appear, and only when the colour decision says yes.

## Prerequisites

`bash` >= 4.2. No external command is required.

## Usage examples

```bash
. scripts/lib/wizard_ui.sh
ui_init
ui_banner "install wizard"
ui_step "Install constitution"
ui_ok   "installed at submodules/constitution"
ui_skip "codegraph indexing" "codegraph not installed"
ui_err  "clone failed"
ui_summary "setup"          # returns 1 when anything failed
```

Machine-readable:

```bash
WU_JSON=1 ./script.sh | jq -c 'select(.event=="summary")'
```

## Edge cases

* **Not a TTY**: no escape bytes and no carriage returns are emitted at all
  (asserted by `tests/wizard_ui/test_banner.sh`).
* **Quiet**: `ui_info` / `ui_ok` / `ui_detail` are suppressed; `ui_warn` and
  `ui_err` are **not** — a failure is never hidden by `--quiet`.
* **Before `ui_init`**: `ui__state` establishes every variable `ui__emit` reads, so
  emitting a warning from an early flag-validation path under `set -u` cannot abort
  the script.
* **`ui_summary` returns a status**; it never exits, so the caller keeps control of
  its own exit code.

## Internal behaviour

Every level funnels through the single sink `ui__emit`, so the prefix table, the
JSON shape and the log file are defined once. `ui_init` makes the colour decision
once (`NO_COLOR`, `TERM=dumb`, TTY, `WU_COLOR`).

## Related scripts

* `scripts/lib/gen_logo_ascii.py` — generates the art the banner prints.
* `scripts/lib/sync_wizard_ui_block.sh` — keeps `setup.sh`'s embedded copy honest.
* `scripts/gates/cm_wizard_ui_block_consistent.sh` — the pre-build gate.
* `scripts/setup.sh`, `scripts/update.sh` — consumers.

## Last verified

2026-12-05 — `bash tests/wizard_ui/run_all.sh` (99 assertions, all passing).
