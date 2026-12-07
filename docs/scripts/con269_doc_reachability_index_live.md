# con269_doc_reachability_index_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T01:15:49Z |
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

The LIVE regression guard for CON-269. 164 tracked `docs/*.md` documents were
unreachable from `README.md` while the README's R18 status cell claimed
"link-reachability check: no orphan under docs/" (§11.4.212). The fix added the
missing index lines to `docs/scripts/README.md`, so the artifact this guard
grades is that index.

The defect is a property of the DEPLOYED INDEX BYTES: the link table a reader
follows is the same table a reachability walk follows. The guard therefore
installs the artifact as `docs/scripts/README.md` in a station holding the
repository's real start document and its real `docs/scripts/*.md` corpus, runs
`scripts/testing/doc_reachability_report.py --check --json` over that station, and
reports the walk's own `orphans` count. Nothing is grepped out of prose and no
count is computed by the guard itself.

Layer (§11.4.226(1)): a Task whose acceptance criterion is the reachability of
documents, so `source` is the floor; the recorded custody pair raises it to
`runtime` because the artifact is deployed by a live target and fingerprinted
there (§11.4.289(D)).

## Prerequisites

- `bash`, `python3` (3.9+), `mktemp`, `sha256sum`, `cp`/`grep`.
- The repository it belongs to: `README.md`, `docs/scripts/*.md`, and
  `scripts/testing/doc_reachability_report.py` must all be present. The guard
  resolves the repository through `scripts/custody/guards/lib/guard_paths.sh`
  (`$CUSTODY_GUARD_REPO` wins, then `git rev-parse --show-toplevel`, then the
  guard's own relative fallback).
- `scripts/lib/safe_rm.sh`, used for the station cleanup (§11.4.287).

## Usage examples

```bash
# grade this repository's own index (the GREEN direction)
bash scripts/custody/guards/con269_doc_reachability_index_live.sh

# grade the artifact a custody pair materialised (the RED direction)
git show 94770bb6^:docs/scripts/README.md > /tmp/pre_index.md
bash scripts/custody/guards/con269_doc_reachability_index_live.sh --artifact /tmp/pre_index.md

# the recorded pair: the live target deploys the pre-fix blob, then the current file
bash scripts/custody/record_custody_pairs.sh --item CON-269 --evidence-class runtime \
  --runtime-probe "env CUSTODY_LIVE_ITEM=CON-269 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

Measured polarity (2026-12-07): the pre-fix blob leaves **1320 of 1556**
documents unreached (exit 1); the current table leaves **0** (exit 0).

## Edge cases

- The artifact is not a Markdown document with at least one `.md` link → `E0`
  fails and nothing is graded as an index.
- The walk measures fewer than 100 documents in scope or reaches fewer than 100
  → `N0` fails: a zero-orphan verdict from a walk that never entered the corpus
  is the §11.4.201(6) false null.
- The start document no longer links `docs/scripts/README.md` → `N1` fails; the
  artifact would not be part of the walked graph.
- The instrument exits with a status above 1, or emits output that is not JSON →
  the guard exits 2 (refusal), never 0. Exit status 1 from the instrument is a
  MEASURED result (orphans over the permitted count), not a refusal.
- Two consecutive walks disagree → `N2` fails (§11.4.50).

## Internal behaviour

1. Resolve the repository, the instrument, the start document and the corpus.
2. Build a station: the real `README.md`, the real `docs/scripts/*.md`, and the
   artifact installed as `docs/scripts/README.md` (the one name the start
   document links).
3. Run the instrument with `--check --json --root <station>` and read
   `documents_in_scope`, `documents_reached`, `orphans` and `orphan_paths` from
   its JSON — never from prose.
4. Assert `E0` (identity), `N0` (instrument needle), `N1` (the artifact is
   reached), `A0` (zero orphans — the defect surface) and `N2` (a second walk
   agrees).
5. Remove the station through `safe_rm_rf`; print `VERDICT: PASS` only when every
   assertion passed, and `VERDICT: FAIL` with the orphan count otherwise.

Output carries one `ARTIFACT_SHA256` line (evidence) and per-case verdict lines
with counts; no temporary path is printed, so repeated runs of the same artifact
are byte-identical.

## Related scripts

- `scripts/testing/doc_reachability_report.py` — the instrument this guard drives.
- `scripts/gates/cm_doc_reachability.sh` — the §11.4.212 enforcement seam built on
  the same instrument.
- `scripts/custody/probes/live_artifact_probe.sh` and
  `scripts/custody/probes/live_items.tsv` — the live target driver and the
  per-item DATA row that deploys the artifact.
- `scripts/custody/record_custody_pairs.sh` — writes the RED/GREEN verdict pair
  this guard is observed under.
- `docs/scripts/con272_readme_fixed_cell_revisions_live.md` — the sibling
  README-document guard.

## Last verified

2026-12-07 — current artifact `VERDICT: PASS (5 assertions)`, pre-fix blob
`94770bb6^` `VERDICT: FAIL` with 1320 of 1556 documents unreached; the recorded
pair was observed through the live target at class `runtime` with distinct
fingerprints (`5faa462a` RED, `764e121e` GREEN).
