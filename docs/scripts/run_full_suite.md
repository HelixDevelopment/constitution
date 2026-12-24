# run_full_suite.sh

| Field | Value |
| --- | --- |
| Revision | 8 |
| Created | 2026-12-04 |
| Last modified | 2026-12-24T19:00:00Z (revision 8: merged main, `--jobs` and exit 13 both documented); 2026-12-24T17:00:00Z (revision 7: `--jobs auto|N` documented); 2026-12-23T19:02:31Z (revision 6: a word that is not a known option is never echoed); 2026-12-23T18:09:00Z; 2026-12-24T11:05:00Z (revision 7: exit 13 and --topology-map); 2026-12-23T19:02:31Z (revision 6: a word that is not a known option is never echoed); 2026-12-23T18:09:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Flags (from the script's own `USAGE` block)](#flags-from-the-scripts-own-usage-block)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The §11.4.40 **full-suite retest** runner. Every test entry point of this repository, outside submodule paths, that
the manifest `config/full_suite_manifest.tsv` declares.

Run it when: you need the authoritative, complete retest that §11.4.40 requires **before a release tag** — not for a
quick smoke check (use the affected tests), and not as a per-edit loop.

The shim is ~130 lines of documentation plus one `exec`: the implementation is
`scripts/full_suite/run_full_suite.py`, run as `python3 -I -B`. **Full documentation lives in
`docs/guides/full_suite_runner_guide.md`** — this guide covers the contract you need to invoke it correctly and read
its verdict, and points at the guide for the rest.

## Prerequisites

- `bash`, `python3`, `git`.
- A **clean** tree if you want a `PASS-FULL`: any non-empty `git status` (root or any submodule, untracked included)
  ends the run `PARTIAL-DIRTY-TREE` (exit `10`), never `PASS-FULL`.
- Submodules **initialised and un-drifted**, or `--allow-topology-gaps`. An uninitialised, conflicted, `+`-drifted or
  missing-commit submodule, an unknown flag or an unparseable status line is a **gap**: exit `9 REFUSED-TOPOLOGY`
  with nothing run.
- `config/full_suite_manifest.tsv`, `config/full_suite_excluded.lock`, `config/full_suite_operators.roster`,
  `config/full_suite_known_failures.tsv`, optional `config/full_suite_unit_timeouts.tsv` — every census file needs exactly one manifest row.
- Tools for the units you expect to run (`node`, `bats`, `go`, …). A unit whose runner is absent is
  `SKIP runner_not_installed`, and its absence does not fail the run.
- Env vars (NAMES only): `FULL_SUITE_TMPDIR` (scratch for per-unit homes; else `TMPDIR`, else `/tmp`),
  `XDG_CACHE_HOME` (default output root).
- Permissions: nothing privileged. Units run `nice -n 15 ionice -c3` in their own session.

## Usage examples

```bash
# The default set (heavy units excluded)
bash scripts/run_full_suite.sh

# A §11.4.40 retest: heavy units INCLUDED — only this shape can exit 0 PASS-FULL
bash scripts/run_full_suite.sh --include-heavy

# List what would run, without running it
bash scripts/run_full_suite.sh --list

# Focused runs
bash scripts/run_full_suite.sh --only 'tests/release/'
bash scripts/run_full_suite.sh --rerun-nonpass

# Integrity / preparation commands
bash scripts/run_full_suite.sh --verify-manifest
bash scripts/run_full_suite.sh --generate-manifest          # print
bash scripts/run_full_suite.sh --generate-manifest --write  # write
bash scripts/run_full_suite.sh --check-known-open [--db FILE]
bash scripts/run_full_suite.sh --sync-guide

# Accept a changed excluded set (WHO must be on config/full_suite_operators.roster)
bash scripts/run_full_suite.sh --verify-manifest --accept-excluded-change <roster-id>

# Longer per-unit timeout, extra env var passed through, explicit output dir
bash scripts/run_full_suite.sh --timeout 1800 --env-extra CC --out /var/tmp/fsrun
```

What you should see: one record per unit with a verdict from `PASS | FAIL | SKIP(reason) | TIMEOUT | ERROR |
SKIPPED-heavy | NOT-RUN`, a `summary.txt`, and a final `RESULT` line carrying the identity
`head=<sha12> subs=<hash> dirty=<clean|hash|unknown>` and the verdict name. Exit `0` of a run with `--include-heavy`
is the only shape that constitutes a §11.4.40 retest.

### Preflight (CON-PENDING-CYCLE-TIME)

`run_full_suite.sh --preflight [--root DIR] [--include-heavy]` runs only the two cheap refusals of a multi-hour retest and
runs no unit: the section 11.4.46 recent-work artefact (exit 12 when missing or stale) and the manifest classification
(`--verify-manifest` of the engine, exit 3). Exit 0 prints `PREFLIGHT-OK` and means only that those two refusals will
not fire now. It cannot be combined with `--snapshot`, `--list`, `--verify-manifest`, `--sync-guide`, `--generate-manifest`, `--check-known-open` or `--help` (exit 2: the last six skip the recent-work check, so an OK would be false; the snapshot validates its own freeze). With `--allow-unvalidated-recent-work` the recent-work check is skipped and the line is `PREFLIGHT-OVERRIDDEN`, never `PREFLIGHT-OK`. `release.sh
--with-retest` runs it first in the VALIDATE phase. The real run repeats both checks unchanged.

## Exit codes

| Code | RESULT | Meaning |
| --- | --- | --- |
| `0` | `PASS-FULL` | Every unit run, none skipped, nothing unexplained, no KNOWN row used |
| `1` | `FAIL` | Unexplained `FAIL`/`TIMEOUT`/`ERROR`/`NONDETERMINISTIC`, or the tree/identity changed mid-run |
| `2` | — | Usage, configuration, results-integrity or lock error |
| `3` | `MANIFEST-MISMATCH` | Census/manifest/rule/excluded-lock problem, blind census, failed needle; **nothing runs** |
| `4` | `PARTIAL-NOT-RUN` | Some units not run (`--only`, interrupted) |
| `5` | `PARTIAL-DEFAULT-SET` | Default set clean, heavy units **not** run |
| `6` | `PARTIAL-SKIPS` | Nothing failed but ≥1 unit `SKIPPED` (listed in `summary.txt`) |
| `7` | `PASS-FULL-WITH-KNOWN` | Every unit run, none skipped, every failure matched a `KNOWN` row |
| `8` | `PARTIAL-TOPOLOGY` | Run with submodule gaps (`--allow-topology-gaps`) |
| `9` | `REFUSED-TOPOLOGY` | Submodule gaps without `--allow-topology-gaps`; **nothing run** |
| `10` | `PARTIAL-DIRTY-TREE` | The tree differs from `HEAD` / the recorded submodule commits |
| `11` | `PARTIAL-EXCLUSIONS-UNACCEPTED` | The excluded set was not accepted by a rostered operator |
| `13` | `PASS-FULL-WITH-TOPOLOGY-GAPS` | Every unit run; every SKIP is a member of the reviewed `config/full_suite_topology_skips.tsv` with its reported reason (`--topology-map FILE` selects another); gaps printed as `TOPOLOGY-SKIP` lines. Any unmapped SKIP stays `6` |

Exits `4`–`8`, `10` and `11` all end with `-- not a section 11.4.40 full retest` in the summary.

## Edge cases

- **Absent topology is a SKIP, never a FAIL.** A unit whose required topology is missing (device, mount, network path,
  prepared index/DB, credential, optional external tool) reports `SKIP reason=<code>` as its **last non-empty line**
  and exits `77`. The code must come from the closed §11.4.69 set — `geo_restricted`, `operator_attended`,
  `hardware_not_present`, `topology_unsupported`, `network_unreachable_external`, `feature_disabled_by_config`,
  `artifact_not_yet_built`. Any other non-zero status is `FAIL`. Availability-following, not silence.
- **A `go test` unit ALWAYS runs**, with `GOPROXY=off` and `GOFLAGS=-mod=readonly`. A `FAIL` whose every output line is
  in the closed "needs network" grammar becomes `SKIP network_unreachable_external`; any other line keeps it `FAIL`.
- **A dirty tree is not a pass.** Identity (`head= subs= dirty=`) is re-checked **before every unit and at the end**;
  any change stops the run with `FAIL`.
- **`rc 77` is the only skip signal.** A timeout comes only from the runner's own timer; `124`/`137`/signal deaths are
  `ERROR`, not `TIMEOUT`.
- **Output over `--log-cap-mb`** (default 64) is `ERROR log_overflow`; the stream is cut and a 1 MiB tail kept.
- **A results break** (`results.jsonl` hash chain) is exit `2`; a torn **last** line is dropped with a `WARN`.
- **Resume never upgrades.** Records with the same reuse key (unit + HEAD + tree hash + runner hash + context hash)
  that disagree produce `NONDETERMINISTIC`, worst verdict counting.
- **The chain has no external anchor**, so a forged record with a recomputed chain is **not** detected (§11.4.268(C)).
  Stated plainly rather than implied.
- **An `--out` inside the repository is refused.**
- **`--quick` and heavy units.** Under `runall-quick`, members dropped by `--quick` are listed as
  `SKIPPED-heavy "dropped by --quick of X"` — visible, never silent.

## Flags (from the script's own `USAGE` block)

`--root DIR`, `--out DIR`, `--timeout SEC`, `--include-heavy`, `--known FILE`, `--manifest FILE`,
`--rerun-nonpass`, `--only REGEX`, `--jobs auto|N` (units of the `parallel` lane run in a derived pool of forked workers, everything else alone; results are committed in manifest order; see the guide, "Parallel pool"), `--log-cap-mb N`, `--env-extra NAME` (repeatable), `--env-passthrough FILE` (operator-declared variables and tool directories; default `config/full_suite_env_passthrough.tsv`; an out-of-tree file replaces the default for that run; see the runner guide), `--list`,
`--allow-topology-gaps`, `--verify-manifest [--accept-excluded-change WHO]`, `--sync-guide`,
`--generate-manifest [--write]`, `--check-known-open [--known FILE] [--db FILE]`.

`--timeout` is seconds **per unit** (default 900; `run_all` and Go units get 2×). A unit named in `config/full_suite_unit_timeouts.tsv` gets `max(default, row)` (cap 14400 s); see the guide, "Unit timeouts".

## Internal behaviour

1. `set -u`, unset the inherited repository-locating `GIT_*` variables (`git-env-hermetic`).
2. Resolve `HERE`.
3. `exec python3 -I -B "$HERE/full_suite/run_full_suite.py" "$@"` — `-I` isolates the interpreter from the
   environment and user site-packages, `-B` writes no bytecode. The shim itself does nothing else, deliberately: all
   logic lives in the one Python file.

## Related scripts

- `scripts/full_suite/run_full_suite.py` — the engine (one file).
- `tests/test_run_full_suite.sh` — the selftest. `bash tests/test_run_full_suite.sh`.
- `tests/test_run_full_suite_mutations.sh` — paired §1.1 mutations.
  `bash tests/test_run_full_suite_mutations.sh [ID ...]`.
- `config/full_suite_manifest.tsv`, `config/full_suite_excluded.lock`, `config/full_suite_operators.roster`,
  `config/full_suite_known_failures.tsv`, `config/full_suite_unit_timeouts.tsv` (declared per-unit timers; only raises the `--timeout` default).
- `docs/guides/full_suite_runner_guide.md` — **the full guide** (`--sync-guide` keeps it in step).
- `scripts/release.sh` — `--with-retest` runs this as the release validation gate. `docs/scripts/release.md`.

## Last verified

2026-12-04 — `bash -n` clean, header contract read in full, exit-code table transcribed from the script's own
`EXIT / RESULT line` block:

```bash
$ bash -n scripts/run_full_suite.sh && echo PARSE-OK
PARSE-OK

$ grep -c 'PASS-FULL\|PARTIAL-\|REFUSED-TOPOLOGY\|MANIFEST-MISMATCH' scripts/run_full_suite.sh
```

**Not executed** in this pass: a full suite is a long, heavy run. `--list` is the safe read-only way to see what
would be covered:

```bash
bash scripts/run_full_suite.sh --list
```

and `--verify-manifest` is the safe integrity check (it runs nothing).
