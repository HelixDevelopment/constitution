# con497_selfconsumer_root_config_live.sh — user guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Assertions](#assertions)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)


## Overview

The LIVE regression guard for **CON-497**: `scripts/gates/cm_pr_delivery_account_name_free.sh`
could not serve a repository that is its **own** consumer. Measured on the
pre-fix gate (sha256 `59f14813…`):

1. without `--consumer-config` it looked only at `<root>/../config/delivery.conf`
   (the submodule layout), so in a repository whose declaration is
   `<root>/config/delivery.conf` the account scan never ran and the gate printed
   `SKIP — no consumer reviewer list was found or given` (exit 3) — a SKIP is not
   a PASS, so the gate enforced nothing there;
2. with `--changed-since` every changed file entered the corpus, including the
   configuration it had just read, and a changed binary tracker database made the
   gate **BLIND** (exit 2).

The defect is the gate's own **decision** on a real repository layout, so the
guard builds real delivery stations (a real git repository, a real SQLite
database) and reads the verdict the deployed gate prints. No part of the verdict
is inferred from the gate's source text.

## Prerequisites

- `bash`, `git`, `python3` (3.9+), `mktemp`, `sha256sum`.
- The artifact under test, given by `--artifact`. The custody row
  (`scripts/custody/probes/live_items.tsv`) points it at the file the live
  deployment target installed.

## Usage examples

```bash
# against this repository's copy
bash scripts/custody/guards/con497_selfconsumer_root_config_live.sh

# against the bytes a live target installed (what the custody harness does)
bash scripts/custody/guards/con497_selfconsumer_root_config_live.sh \
     --artifact /tmp/constitution-custody-live/CON-497/scripts/gates/cm_pr_delivery_account_name_free.sh
```

## Assertions

| id | kind | what it observes |
| --- | --- | --- |
| N0 | control needle | told the configuration explicitly, the gate **does** flag the account name in the corpus |
| N4 | negative control | a clean corpus with the same declaration **passes** (not blanket-FAIL) |
| N1 | **the defect** | the gate reads `<root>/config/delivery.conf` **by default** and flags the account name (pre-fix: exit 3 SKIP) |
| N2 | **the defect** | `--changed-since` over a changed binary SQLite tracker reaches a verdict instead of going BLIND (pre-fix: exit 2) |
| N3 | **the defect** | `--changed-since` with only the declaration changed passes (pre-fix: exit 3) |
| N5 | determinism | the same observation twice gives an identical result (§11.4.50) |

N0 and N4 pass under **both** polarities, so a pre-fix N1/N2/N3 failure cannot be
explained away as a blind scanner or a gate that fails everything.

## Edge cases

- Each station carries a minimal but structurally valid delivery root: a
  §11.4.297 canon block in `Constitution.md`, the four carriers (`CLAUDE.md`,
  `AGENTS.md`, `QWEN.md`, `GEMINI.md`), `README.md`, `CHANGELOG.md`, and the
  declaration at `config/delivery.conf`. Without the structure the gate's own
  structure checks fail and the exit code would stop meaning anything.
- The account name is fabricated per run (`zzreviewer-<hex>`); it is never a real
  login.
- The `changed` station leaves its changes **unstaged** so `--changed-since HEAD`
  sees them.
- Both stations are built with the caller's repository-locating git variables
  cleared (`git-env-hermetic`).
- Exit codes: `0` all observations passed, `1` an observation failed, `2`
  environment/usage error. Never `0` on a failure.

## Internal behaviour

`station <dir> <mention>` writes the delivery root and optionally plants
`@<login>` in `README.md`; `git_station <dir>` makes it a committed repository.
`run_gate <label> <args…>` runs the deployed gate under `timeout 600` with the
output captured to `<label>.out`; `out_has` greps that file. The SQLite fixture
is created through python3's `sqlite3`, so the file really starts with the SQLite
header the gate special-cases.

## Related scripts

- `scripts/gates/cm_pr_delivery_account_name_free.sh` — the artifact under test.
- `config/delivery.conf` — the declaration format the stations copy.
- `scripts/custody/probes/live_artifact_probe.sh` — the live target driver.
- `scripts/custody/record_custody_pairs.sh` — writes the RED/CTL/GREEN pair.
- `scripts/lib/safe_rm.sh` — the sanctioned delete helper.

## Last verified date

2026-12-06 — GREEN (all 6 assertions) on the current artifact; RED (N1, N2, N3
fail; N0/N4/N5 pass) on `78e3d9fd^`, sha256 `59f14813…`.
