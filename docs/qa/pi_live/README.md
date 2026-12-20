# Pi live matrix evidence

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-08 |
| Last modified | 2026-12-18 |
| Status | no live evidence (owed to an operator-approved live window) |

## What lives here

A run of `tests/agents/pi/fixtures/pi_live_matrix.py --out docs/qa/pi_live/<UTC stamp>` needs a fresh `--out` (absent or an
empty directory; a non-empty one is refused, so an old result is never re-used). Only the outer process writes it,
through a directory descriptor it opened before the run, with exclusive no-follow creates.

An accepted run writes `iter_<k>/<test id>.json`, `summary.json` and `outer_final.json`, each with a `.sha256`.
Every record and the summary carry an identity block: pi version, pi package digest, harness commit and code digests,
argv, the node binary and version, and the NAMES (never the values) of auth and `NODE_*` environment variables.
The summary also carries the inner sandbox proof and the outer sandbox block (layout, bwrap identity, safety problems,
the agent config state as booleans only, and the list of files written inside the sandbox).

A refused run writes only `outer_refusal.json` (with its `.sha256`), naming why the inner result was not accepted.

## Removed evidence (2026-12-08)

The earlier run `20261207T205059Z` (86 files, commits `3acaa71f`..`78c15b1f`) is not in this branch: its records
contained a sha256 of the operator's pi configuration files, including `auth.json`. A hash of a credential file is
credential-derived data and must not be published (§11.4.10, review finding H). The harness no longer hashes or
reads those files.

This branch (`vehicle/pi-live-matrix3`) was rebuilt from `main` at `bdc162a4` with fresh commits, so none of its
commits carries those files. They remain in the history of the two older vehicle branches, `vehicle/pi-live-matrix`
and `vehicle/pi-live-matrix2`, which were never pushed and are left untouched. Whether to delete them is an
operator decision; they must not be merged or pushed.

No replacement evidence is committed yet. A new run needs the real pi and is owed to an operator-approved live
window. The hermetic logic suite (`tests/agents/pi/test_pi_live_matrix_logic.py`) is unit-class: it proves the
harness's decision logic, its sandbox self-proof and its write boundary with test doubles, and is never evidence
about pi (§11.4.289). The pi startup helper (`helpers/pi_startup.mjs`) has not been run against the real pi, so the
closures that rest on it are PROVISIONAL (§11.4.290).
