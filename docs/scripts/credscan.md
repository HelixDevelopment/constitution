# credscan.md — guide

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
- [Outputs](#outputs)
- [Exit codes](#exit-codes)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Side effects](#side-effects)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/credscan/credscan.py` (a CLI; Python 3, stdlib only).

## Overview

A COUNTS-ONLY credential-shape scanner with a baseline ratchet. It finds credential-shaped values persisted in
local transcripts, history files, scratch trees and repositories and reports **counts per class per file** — never
a value, a prefix or a hash of a value — so the report itself cannot leak what it found. Seven classes are
counted in priority order: `github`, `gitlab`, `sk`, `aws`, `pem`, `jev_gateway`, `bearer`. Spans are consumed in
that order so a token is counted once, and low-entropy or placeholder-shaped candidates are rejected.

`check` compares the current counts against a baseline and fails when any `(file, class)` pair grew. Counts that
SHRANK are reported but do not fail; the operator re-baselines to lock the improvement in.

## Prerequisites

- `python3` (stdlib only).
- Roots to scan: `--root P` (repeatable), or `--default-roots` (`~/.claude-shared/projects`,
  `~/.claude-shared/history.jsonl`, `~/.cache/claude-tmp/secrets`, only the ones that exist). With no `--root` and
  no flag the default roots are used, and if none of them exists the run is a usage ERROR (exit 2).
- For `baseline`/`check`: a `--baseline FILE` (counts-only JSON).
- Optional `--cache FILE`: a counts-only per-file cache keyed on `(mtime, size, ino, dev, ctime)` plus a hash of
  this source, checkpointed every 60 s and on SIGTERM.

## Usage examples

```sh
python3 credscan.py selftest
python3 credscan.py scan --root /path/a --root /path/b
python3 credscan.py scan --default-roots --json
python3 credscan.py baseline --default-roots --baseline ~/.local/state/credscan/baseline.json
python3 credscan.py check --default-roots --baseline ~/.local/state/credscan/baseline.json --status-file /tmp/st.json
python3 credscan.py check --default-roots --baseline B --cache ~/.local/state/credscan/cache.json
```

| Flag | Meaning |
| --- | --- |
| `cmd` (positional) | `scan` \| `baseline` \| `check` \| `selftest` |
| `--root P` | a file or directory to scan; repeatable. A missing root is a usage error, never a zero |
| `--default-roots` | add the three default roots |
| `--baseline F` | counts-only baseline (required by `baseline` and `check`) |
| `--json` | machine-readable scan output |
| `--status-file F` | write a counts-only status record (`state`, `exit`, `violations`, `time`, counts) |
| `--cache F` | incremental counts-only cache |

Measured:

```text
$ python3 credscan.py selftest
PASS golden-good github
PASS golden-good sk
PASS golden-bad placeholder
PASS negative-control clean
PASS control needle (all classes + file path)
→ exit 0
```

## Outputs

- `scan` (text): `<path>\t<class>=<n>,…` per file with findings, an optional
  `SKIPPED\tbinary=… oversize=… special=… unreadable=… dangling=…` line, and a final `TOTAL\t<n>`.
- `scan --json`: one object with `control`, `total`, `skipped`, `roots_unreadable` and `files` (sorted by path).
- `baseline`: a JSON file `{"schema":1,"counts_only":true,"files":{path:{class:count}}}` written 0600 into a 0700
  parent directory.
- `check`: `RATCHET-VIOLATION\t<path>\t<class>\tbaseline=…\tnow=…` lines, then one summary line with the violation
  count, the number of entries now BELOW baseline, and the skip counters.
- `--status-file`: an atomic 0600 JSON record — the only artefact an unattended run leaves behind.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | ok (for `check`: nothing grew) |
| 1 | ratchet violated (a `(file, class)` count is above baseline) |
| 2 | usage/config error: no roots, a missing root, no `--baseline` for `baseline`/`check`, a missing or invalid baseline |
| 3 | BLIND — the control needle was not seen, so a zero is not evidence |
| 4 | internal error (never reported as 1, so a crash cannot look like a violation or a clean run) |
| 5 | PARTIAL — unreadable/oversize entries meant the scan could not look everywhere; the zero is not evidence |

## Edge cases — what a reader gets wrong

- **Exit 3 and 5 are "not evidence", not "clean".** A pipeline that only checks `!= 1` reads a blind or partial
  scan as success. This is the single most important contract here.
- **`check` never creates a baseline.** A missing baseline is exit 2 with "refusing to create one unattended" —
  accepting the current exposure is a deliberate operator act (`baseline`).
- **A zero over a missing root is refused (exit 2)**, and an unreadable subdirectory makes the run PARTIAL (5)
  rather than clean — the counted `roots_unreadable` is what turns a zero into a non-answer.
- **Binary files, FIFOs and oversize files are SKIPPED and COUNTED, never silently dropped.** A zero means
  "looked and found nothing", which is only true when the skip counters are zero too.
- **Files larger than `CREDSCAN_MAX_BYTES` (default 4 GiB) are `oversize`-skipped**, but files under that ceiling
  are STREAMED in 8 MiB chunks, so a 1 GB log is scanned rather than skipped. A run with no newline for 32 MiB is
  cut at that point, and a token spanning the cut is missed.
- **Symlinked directories ARE followed** (`~/.claude-*/projects` are symlinks), with a realpath `seen` set that
  prevents loops.
- **The entropy and placeholder filters are heuristics**: a `ghp_…` token containing the substring `test`,
  `example`, `dummy`, `fake`, `sample`, `redacted` or matching `x{6,}`/`*{4,}` is NOT counted (golden-bad), and
  a real token with fewer than 10 distinct characters in its body or entropy < 3.0 bits/char is missed.
- **`--cache` entries are invalidated when THIS SOURCE changes** (a hash of the whole file is part of the cache
  key), so editing the scanner forces a full rescan — intentional, and the reason a logic change does not produce
  stale counts.
- **The cache is counts-only and atomic** (`O_NOFOLLOW`, 0600, tmp+replace); a malformed entry is treated as a
  cache miss, never as an error.
- **`control()` runs on every scan** — including `baseline` — so a blind instrument cannot write a baseline.
- **`CREDSCAN_FAULT_BLIND*` / `CREDSCAN_FAULT_CRASH` env vars inject faults** for tests; leaving them set in a
  real environment makes the scanner report BLIND or exit 4 on purpose.

## Side effects

Reads every file under the roots (following symlinks), writes only the baseline / status / cache files you name.
It builds one temporary file for the control needle and removes it. Never prints or stores a credential value.

## Internal behaviour

`guarded()` wraps `main()` so any unexpected exception exits 4 and, when `--status-file` was given, rewrites that
status to `error` (so a crash cannot leave a stale `ok`). `run_scan` walks each root, calls `scan_cached` (or
`scan_file`), counts skips by reason, checkpoints the cache every 60 s and on SIGTERM (exit 143), and returns the
result including `control()`. `main` then applies the command: print, write the baseline (warn when partial), or
diff against the baseline and choose 0/1/5.

## Related scripts

| File | Relation |
| --- | --- |
| [credscan_hook](credscan_hook.md) | The Claude Code hook that counts before a prompt is sent |
| [credscan_check_timer](credscan_check_timer.md) | The systemd-timer wrapper that runs `check` unattended |
| [install_timer](install_timer.md) | Installs that timer (never enables it, never creates a baseline) |
| [test_credscan](test_credscan.md) | The 80-case real-CLI suite for this scanner, the hook, the wrapper and the units |
| [gitleaks_run_scan](gitleaks_run_scan.md) | History scanning with real findings (values included, redacted by gitleaks) — a different scope |

## Last verified

2026-12-04 (source read in full; `selftest` executed — the 5 PASS lines above are real, exit 0). A full
`scan`/`check` run against the default roots was NOT executed in this pass: it walks tens of thousands of local
transcript files.
