# tests/context/test_carrier_generate_interrupt.sh (WP5b structural fix)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-27 |
| Last modified | 2026-12-27T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Interrupt, full-disk and editor-race fuzz of `scripts/context/carrier_generate.py`. Each scenario builds a scratch tree in form full (from the full text of the carriers), copies it with `cp -a` (never hardlinks) per case, runs the generator through `carrier_fuzz_runner.py`, which delivers a signal right after the K-th file operation (K from 1 to the number of operations), then checks two invariants: (1) the original full text of all four carriers is still on disk (in a root file, in the real full-text file, or in the journal or a backup directory), and (2) the next ordinary `--write` restores the original bytes, links and declaration and leaves no temp file and no journal. Scenarios: SIGKILL after every operation of `--write` full to cards and cards to full, SIGKILL in the middle of large writes, SIGTERM / SIGINT / SIGHUP (every `CGI_STRIDE`-th point), the same for the recovery run itself, `--abandon-journal` killed and terminated, a full disk that stays full (ten byte budgets, two directions), and an editor race: a carrier is appended to at 14 different delays while the tool runs; the run must refuse or finish, and the edit must be intact.

## Prerequisites

`bash`, `python3`, `cp`, `cmp`, `sha256sum`, `git`; `scripts/gates/lib/carrier_body.sh`, `progressive/`, `config/` of the checkout (copied into the scratch trees).

## Usage examples

```bash
bash tests/context/test_carrier_generate_interrupt.sh                       # every SIGKILL point (about 3 h on one core)
CGI_KSTRIDE=3 CGI_STRIDE=3 bash tests/context/test_carrier_generate_interrupt.sh   # every third point
CGI_ONLY='^ENOSPC' bash tests/context/test_carrier_generate_interrupt.sh    # one scenario family
```

## Exit codes

`0` every point passed; `1` a point failed (the line `FAIL ...` names scenario and point); `2` setup failed.

## Edge cases

Scratch trees live under `${TMPDIR:-/tmp}` and are removed on exit. Run it with a fake HOME and a TMPDIR on a large disk. `CGI_*` variables must reach the script (they do not pass through `env -i`). Never run it on a checkout you care about: it only touches its own scratch trees, but a signal at an arbitrary point is the point of the test.

## Related scripts

`tests/context/carrier_fuzz_runner.py`, `tests/context/test_carrier_generate.sh`, `docs/scripts/carrier_generate.md`.

## Last verified

2026-12-27: see `docs/qa/ctx_wp5b/` for the recorded run.
