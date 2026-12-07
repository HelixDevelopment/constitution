# con116_review_record_genuine_dash_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T19:20:00Z |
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

The LIVE regression guard for CON-116. `review_record_genuine.sh` used bash array
syntax while three of its consumers are POSIX `/bin/sh` (dash) suites, so sourcing
it there died with `Syntax error: "(" unexpected (expecting "}")` before a single
assertion could run (introduced by `ef82977b`, fixed by `64c338e3`).

The defect only exists when a real dash process PARSES and EXECUTES the library, so
the guard observes that: it sources the artifact under `/bin/sh` and then asks the
same shell whether the library's own functions are defined. "It exited 0" alone
would be weak — an empty file also exits 0 — so the load is proven by the functions
being DEFINED, and a control needle proves the instrument can distinguish a
loadable library from an unloadable one.

## Prerequisites

- `bash`, `/bin/sh` (dash on the reference host), `sha256sum`, `mktemp`.
- `scripts/lib/safe_rm.sh` (the sanctioned delete helper, §11.4.287).
- The function names the library is contracted to define are declared in the guard
  as DATA (`rr_ledger_row`, `rr_genuine`).

## Usage examples

```bash
# the artifact the live target installed (what the custody harness invokes)
bash scripts/custody/guards/con116_review_record_genuine_dash_live.sh \
     --artifact /tmp/constitution-custody-live/CON-116/scripts/fastcycle/tests/lib/review_record_genuine.sh

# the working-tree artifact, for a manual look
bash scripts/custody/guards/con116_review_record_genuine_dash_live.sh \
     --artifact scripts/fastcycle/tests/lib/review_record_genuine.sh
```

## Edge cases

- **The artifact is absent or unreadable** — exit 2 before any observation.
- **`/bin/sh` is absent** — exit 2; the defect's shell cannot be observed.
- **Even the POSIX control fixture fails to load** — `G1` FAILs, and every
  subsequent verdict about the artifact is void: the instrument itself is broken
  (§11.4.273, §11.4.201).
- **The library loads but defines nothing** — `G3` FAILs. A file that sources
  cleanly while defining no contracted function cannot be the library the `/bin/sh`
  suites source, so "rc 0" is not accepted on its own.
- **A library that intentionally defines extra helpers** — out of scope; the guard
  asserts the contracted names exist, never that they are the only ones.

## Internal behaviour

1. `G0` — the artifact is readable; its sha256 names the bytes observed.
2. `G1` — control needle: a three-line POSIX fixture defining the same names is
   sourced under `/bin/sh`; its functions must be visible.
3. `G2.<i>` — `/bin/sh -c '. <artifact>'` must exit 0 (dash parses and executes it).
4. `G3.<i>` — after the load, each contracted function must be defined.
5. One `PASS`/`FAIL` line per assertion, then a `VERDICT:` line; every
   verdict-bearing line carries its case id (§11.4.50 comparability).

## Related scripts

- `scripts/custody/probes/live_artifact_probe.sh` — the probe whose live target
  supplies `--artifact` here.
- `scripts/fastcycle/tests/lib/review_record_genuine.sh` — the artifact.
- `docs/scripts/record_custody_pairs.md` — the custody harness guide.

## Last verified

2026-12-06 — RED on the pre-fix artifact (`64c338e3^`, sha256 `62e5da1c…`): `G2.1`
FAIL with `Syntax error: "(" unexpected`. GREEN on the current artifact
(sha256 `f07f45cd…`): `G2.1` and `G3.1` PASS. Recorded in
`docs/qa/custody/CON-116/{red.txt,green.txt}`.
