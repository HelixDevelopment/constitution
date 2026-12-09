# Pi live matrix evidence

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09 |
| Status | no live evidence (owed to an operator-approved live window) |

## What lives here

A run of `tests/agents/pi/pi_live_matrix.py --out docs/qa/pi_live/<UTC stamp>` needs a fresh `--out` (absent or an
empty directory; a non-empty one is refused, so an old result is never re-used). Only the outer process writes it,
through a directory descriptor it opened before the run, with exclusive no-follow creates.

An accepted run writes `iter_<k>/<test id>.json`, `summary.json` and `outer_final.json`, each with a `.sha256`.
Every record and the summary carry an identity block: pi version, pi package digest, harness commit and code digests,
argv, the node binary and version, and the NAMES (never the values) of auth and `NODE_*` environment variables. Of the
`PI_*` variables, only the path and mode variables on the harness's allowlist (`PI_ENV_VALUE_ALLOWLIST`) are recorded
with their value; every other `PI_*` variable is recorded by name only.
The summary also carries the inner sandbox proof and the outer sandbox block (layout, bwrap identity, safety problems,
the agent config state as booleans only, and the list of files written inside the sandbox).

A refused run writes only `outer_refusal.json` (with its `.sha256`), naming why the inner result was not accepted.
It also carries the run's process lifecycle: the sandboxed process's pid as bwrap reported it, whether that process
was verified, what was killed, whether its death was proven, and whether the sandbox base was removed (a base is
removed only after the death is proven).

## Removed evidence (2026-12-08)

Four earlier runs are not in this branch. Their records contained a sha256 of the operator's pi configuration files,
including `auth.json`. A hash of a credential file is credential-derived data and must not be published (§11.4.10).

| Run directory | Added by commit |
| --- | --- |
| `20261207T192547Z` | `3acaa71f` |
| `20261207T195201Z` | `9701002d` |
| `20261207T201815Z` | `843803d3` |
| `20261207T205059Z` | `b684e53c` |

The harness no longer hashes those files and publishes nothing about them except two booleans per file (`present`,
`unchanged`), compared by file metadata, never by content.

This branch (`vehicle/pi-live-matrix3`) was rebuilt from `main` at `bdc162a4` with fresh commits, so none of its
commits carries those files. The hermetic suite's case `H_no_auth_hash_evidence_in_branch` checks this on every run:
for each of the four directories it checks that no commit of the branch touches it and that the commit that added it
is not an ancestor, and it searches the index and the branch history for the key name and for the shape of a digest
keyed by `auth.json` (never for a digest value). A throw-away repository with a planted copy proves each of those
checks can see what it looks for. The four runs remain in the history of the two older vehicle branches,
`vehicle/pi-live-matrix` and `vehicle/pi-live-matrix2`, which were never pushed and are left untouched. Whether to
delete them is an operator decision; they must not be merged or pushed.

No replacement evidence is committed yet. A new run needs the real pi and is owed to an operator-approved live
window. The hermetic logic suite (`tests/agents/pi/test_pi_live_matrix_logic.py`) is unit-class: it proves the
harness's decision logic, its sandbox self-proof and its write boundary with test doubles, and is never evidence
about pi (§11.4.289). The pi startup helper (`helpers/pi_startup.mjs`) has not been run against the real pi, so the
closures that rest on it are PROVISIONAL (§11.4.290).
