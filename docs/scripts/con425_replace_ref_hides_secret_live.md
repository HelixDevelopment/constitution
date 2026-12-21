# con425_replace_ref_hides_secret_live.sh — user guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-21T13:13:14Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Assertions](#assertions)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Structural replacement (2026-12-21)](#structural-replacement-2026-12-21)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)


## Overview

The LIVE regression guard for **CON-425**: `scripts/security/history_secret_scan.sh`
honoured `refs/replace/*`, so a repository carrying
`refs/replace/<secret-blob> -> <clean-blob>` was scanned *through* the
replacement. The exact-match pass counted the planted value 0 times and the scan
reported a clean verdict (exit 0) about a blob that really holds the secret.
`git clone --mirror` copies replace refs, so a scanned remote can supply them
itself.

The guard builds two hermetic repositories that differ in exactly one thing — a
replace ref hiding the secret blob, or its absence — runs the **deployed** script
over each with `--exact-only`, and reads the row the deployed script itself
wrote. `--exact-only` needs no gitleaks binary, so no scanner double is involved
(§11.4.289): the only program under observation is the deployed script and the
real git it drives.

## Prerequisites

- `bash`, `git`, `python3` (3.9+), `timeout`, `mktemp`, `sha256sum`.
- The artifact under test, given by `--artifact`. The custody row
  (`scripts/custody/probes/live_items.tsv`) points it at the file the live
  deployment target installed, and declares `scripts/lib` as a support tree so
  the deployed script resolves its own `safe_rm.sh` exactly as it does in place.

## Usage examples

```bash
# against this repository's copy
bash scripts/custody/guards/con425_replace_ref_hides_secret_live.sh

# against the bytes a live target installed (what the custody harness does)
bash scripts/custody/guards/con425_replace_ref_hides_secret_live.sh \
     --artifact /tmp/constitution-custody-live/CON-425/scripts/security/history_secret_scan.sh
```

## Assertions

| id | kind | what it observes |
| --- | --- | --- |
| L0 | control needle | the deployed script completes a scan of the plain fixture at all |
| L3 | positive control | the same secret in a repository **without** a replace ref **is** counted 1 time |
| L4 | negative control | a random value planted nowhere is counted 0 times (not blanket-true) |
| L1 | **the defect** | with a replace ref the secret is **still** counted 1 time |
| L2 | **the defect** | the replace ref is reported in `<out>.replace.tsv` and the exit is 1 |
| L5 | determinism | the same observation twice gives an identical result (§11.4.50) |

The controlled pair is the point: L3/L4 pass under **both** polarities, so a
pre-fix L1/L2 failure cannot be explained away as a blind or blanket-true
matcher.

## Edge cases

- The planted value is random per run and never printed; the guard reads only the
  **count** the deployed script reports for the variable **name**.
- Both fixtures are built with the caller's repository-locating git variables
  cleared (`git-env-hermetic`), so they are never created in, or read from, the
  caller's repository.
- An artifact that cannot resolve `scripts/lib/safe_rm.sh` exits 5 and the guard
  reports a refusal (exit 2 or a failed L0), never a PASS.
- Exit codes: `0` all observations passed, `1` an observation failed, `2`
  environment/usage error. Never `0` on a failure.

## Internal behaviour

`build_repo` writes one commit with `app.conf` (holding the secret), `clean.conf`
and `notes.txt`; the defect fixture adds `git replace <secret-blob> <clean-blob>`
and asserts exactly one `refs/replace` entry exists (the plain fixture asserts
zero). `scan` runs the deployed script under `timeout 300` with `SCRATCH` and
`OUT` inside the station; `count_of` reads `<out>.keys.tsv` and `replace_rows`
reads `<out>.replace.tsv`.

## Structural replacement (2026-12-21)

After the structural replacement the deployed scanners no longer read through the source's own refs and objects: the engine fetches only its own namespaces into a fresh scanner-owned mirror, so a `refs/replace/*` pointer cannot hide a blob. The guard still PASSES (evidence `docs/qa/scanner_structural_2026_12_21/green/T24/`): a planted secret behind a replace ref is still found and the scan exits 1. See `docs/scripts/scan_engine.md`.

## Related scripts

- `scripts/security/history_secret_scan.sh` — the artifact under test.
- `tests/security/test_history_secret_scan_replace.sh` — the scan's own suite.
- `scripts/custody/probes/live_artifact_probe.sh` — the live target driver.
- `scripts/custody/record_custody_pairs.sh` — writes the RED/CTL/GREEN pair.
- `scripts/lib/safe_rm.sh` — the sanctioned delete helper.

## Last verified date

2026-12-06 — GREEN (all 6 assertions) on the current artifact; RED (L1, L2 fail,
L0/L3/L4/L5 pass) on `778debdb^`, sha256 `d6bd918e…`.
