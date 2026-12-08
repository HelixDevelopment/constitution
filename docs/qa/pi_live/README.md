# Pi live matrix evidence

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08 |
| Status | no live evidence (owed to an operator-approved live window) |

## What lives here

Each run of `tests/agents/pi/pi_live_matrix.py --out docs/qa/pi_live/<UTC stamp>` writes one directory:
`iter_<k>/<test id>.json` with its `.sha256`, and `summary.json` with its `.sha256`. Every record and the summary
carry an identity block (pi version, pi package digest, harness commit, argv). The summary also carries the
inner sandbox proof and the outer sandbox block.

## Removed evidence (2026-12-08)

The earlier run `20261207T205059Z` (86 files, recorded on the vehicle branch `vehicle/pi-live-matrix`,
commits `3acaa71f`..`78c15b1f`) is not carried into this branch's tree. Its records contained a sha256 of the
operator's pi configuration files, including `auth.json`. A hash of a credential file is credential-derived
data and must not be published (§11.4.10, review r5 finding H). The harness no longer hashes or reads those files.

The files still exist in the history of the old vehicle branch, which was never pushed. Whether that history
may be landed (a merge commit carries it) is an operator decision; this branch does not decide it.

No replacement evidence is committed yet. A new run needs the real pi and is owed to an operator-approved
live window; the hermetic logic suite (`tests/agents/pi/test_pi_live_matrix_logic.py`) is unit-class and is
never evidence about pi.
