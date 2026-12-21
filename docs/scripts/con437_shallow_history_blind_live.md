# con437_shallow_history_blind_live.sh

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
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Structural replacement (2026-12-21)](#structural-replacement-2026-12-21)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The LIVE regression guard for CON-437. `history_secret_scan.sh` clones a MIRROR
of every remote and scans it. When a remote is itself a shallow clone, the mirror
is shallow too and `git log --all` stops at the shallow commits, so everything
before the graft is never scanned. The pre-fix scanner then reported a CLEAN
verdict — exit 0, "0 found in a blob" — about history it could not see at all.
That silent clean verdict is the one outcome a history secret scan must never
produce.

The pre-fix source reads as completely ordinary, so the guard does not inspect it:
it BUILDS the situation with real git — `git init`, real commits, a real
`git clone --depth 1` whose `.git/shallow` graft git writes itself — and reads the
DEPLOYED scanner's own exit status.

## Prerequisites

- `bash`, `git`, `python3`, `sha256sum`, `sha1sum`, `od`, `head`, `tr`, `mktemp`.
- `scripts/lib/safe_rm.sh` — a dependency of the scanner, passed to it as
  `$SAFE_RM` (the scanner resolves it as `$SELF_DIR/../lib/safe_rm.sh` and honours
  the override), so no support tree has to travel with the deployed artifact.
- `git` runs with `GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1` so a
  caller's config cannot shape the fixture.
- The scanner needs `--exact-only` and `--keys-file`: that path skips the external
  `gitleaks` binary while still cloning the mirror, planting the needles and
  running the exact-match pass — which is where the shallow refusal lives.

## Usage examples

```bash
# the artifact the live target installed (what the custody harness invokes)
bash scripts/custody/guards/con437_shallow_history_blind_live.sh \
     --artifact /tmp/constitution-custody-live/CON-437/scripts/security/history_secret_scan.sh

# the working-tree scanner, for a manual look
bash scripts/custody/guards/con437_shallow_history_blind_live.sh
```

## Edge cases

- **The artifact or the support helper is absent** — exit 2 before any observation.
- **`git` is absent** — exit 2; no shallow mirror can be made.
- **The fixture is not genuinely shallow** (`git clone --depth 1` refused, or the
  graft is missing) — `E0` FAILs and the verdict is a refusal, never a PASS.
- **The positive needle finds nothing** — `E1` FAILs: either the token is not
  really in history or the instrument cannot see findings, and in both cases `L1`
  would prove nothing.
- **The token is in the FULL history but not in the shallow view** — this is the
  fixture's design, not an accident: the token is added in one commit and removed
  in the next, so only history holds it.
- **`--exact-only` is unavailable on the artifact** — the scanner exits 2; the
  guard reports the outcome it got rather than inventing one.

## Internal behaviour

1. Builds the fixture in a `mktemp` station: an upstream with the token in its
   first commits and a clean tip, a `git clone --depth 1` of it, and a
   mode-600 keys file naming the token.
2. `E0` — control needle, measured by git itself: `.git/shallow` exists **and**
   the shallow source reaches fewer commits than the upstream.
3. `E1` — positive needle: the same scan over the FULL history must exit 1
   (findings).
4. `L1` — the defect: the same scan over the SHALLOW source must refuse as BLIND
   (exit 3) three times; a clean exit 0 on any iteration is the CON-437 failure.
5. One `PASS`/`FAIL` line per assertion, then a `VERDICT:` line; every
   verdict-bearing line carries its case id (§11.4.50 comparability).
6. The station is removed on exit through `safe_rm_rf`; the scanner is read-only
   against every remote and never pushes.

## Structural replacement (2026-12-21)

After the structural replacement a shallow remote is refused as `INCONCLUSIVE` (reason `shallow-source`, exit 3 on S and H) instead of being scanned blind; the guard still PASSES because a clean verdict is never produced for history that cannot be seen. See `docs/scripts/scan_engine.md`. Evidence: `docs/qa/scanner_structural_2026_12_21/green/T24/`.

## Related scripts

- `scripts/custody/probes/live_artifact_probe.sh` — the probe whose live target
  supplies `--artifact` here.
- `scripts/custody/probes/live_items.tsv` — the per-item DATA row for CON-437.
- `scripts/security/history_secret_scan.sh` — the artifact.
- `scripts/lib/safe_rm.sh` — the scanner's sanctioned delete helper.
- `docs/scripts/record_custody_pairs.md` — the custody harness guide.

## Last verified

2026-12-06 — RED on the pre-fix scanner (`4989c322^`, sha256 `a992798f…`): `L1`
FAIL, reported CLEAN 3/3 while the token sat in the history it could not reach.
GREEN on the current artifact (sha256 `1a46b500…`): BLIND 3/3, all three
assertions PASS. Recorded in `docs/qa/custody/CON-437/{red.txt,green.txt}`.
