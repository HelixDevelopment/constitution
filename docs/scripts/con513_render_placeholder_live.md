# con513_render_placeholder_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:00:00Z |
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

The LIVE regression guard for CON-513. `render_release_entry.py` accepted DRAFT
and lander placeholder text in MANUAL keys — and a `cut_date` that is not a
calendar date — and exited 0 (rehearsal B-M4 of the v73.4 dry run), so a release
entry could ship with `<CON-NNN>` or `2026-13-45` where a real date belongs. The
defect is a property of a REAL interpreter's decision on a REAL input, so this
guard observes exactly that: it runs the artifact as a `python3` process against a
minimal template/facts/manual fixture and reads the process's own exit status and
rendered output.

No part of the verdict is inferred from the source text. The pre-fix file has no
placeholder check at all, which reads as "no bug" to a grep; only a live run
distinguishes the two revisions, which is why the item is recorded at `runtime`
class (§11.4.226(1)).

The guard judges only the bytes it is handed (`--artifact`), never a revision it
chose itself — the custody harness points it at the artifact the live deployment
target installed, so the DEPLOYED bytes are what run.

## Prerequisites

- `bash`, `python3` (3.9+), `sha256sum`, `mktemp`.
- `scripts/lib/safe_rm.sh` (the sanctioned delete helper, §11.4.287).
- Nothing else: the artifact is self-contained, and the fixture this guard writes
  is a one-line template, an empty FACTS file and a one-line MANUAL block.

## Usage examples

```bash
# the artifact the live target installed (what the custody harness invokes)
bash scripts/custody/guards/con513_render_placeholder_live.sh \
     --artifact /tmp/constitution-custody-live/CON-513/scripts/release/render_release_entry.py

# the working-tree artifact, for a manual look
bash scripts/custody/guards/con513_render_placeholder_live.sh

# through the custody harness (--check observes only; without it the pair is written)
bash scripts/custody/record_custody_pairs.sh --check --item CON-513 \
     --evidence-class runtime \
     --runtime-probe "env CUSTODY_LIVE_ITEM=CON-513 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

## Edge cases

- **The artifact is absent or unreadable** — exit 2 before any observation.
- **`python3` is missing** — exit 2. The artifact cannot be observed without its
  interpreter.
- **The artifact refuses even a real calendar date (`N0`)** — the instrument is
  blind in the accept direction, so the later refusals would mean nothing; the
  guard reports `N0` FAIL rather than passing.
- **A refusal that is a crash rather than the placeholder check** — `N1`–`N3`
  require the renderer's own placeholder diagnostic, not merely a non-zero exit,
  because a traceback would otherwise satisfy "refused" while proving nothing
  (§11.4.1 FAIL-bluff).
- **`--draft` behaves differently later** — `N4` requires both halves of the fix's
  contract: the draft render succeeds AND its output carries the `DRAFT RENDER`
  marker that `tag_and_release.sh` refuses to cut a release from.
- **A different template shape** — the guard writes its own fixture, so it does not
  depend on any release template in the tree; it observes the placeholder path and
  nothing else.

## Internal behaviour

1. `N0` — control needle: a real calendar date (`2026-11-16`) must be ACCEPTED and
   rendered verbatim (exit 0, output `cut: 2026-11-16`).
2. `N1` — `2026-13-45` matches `YYYY-MM-DD` and is not a calendar date: the
   renderer must refuse it through the placeholder diagnostic.
3. `N2` — `<CON-NNN>`, a lander placeholder token, must be refused the same way.
4. `N3` — the bare word `DRAFT` must be refused the same way.
5. `N4` — `--draft` with the placeholder value must exit 0 AND mark the output as a
   draft render.
6. `N5` — determinism: the same observation twice must give the same exit status.
7. One `PASS`/`FAIL` line per assertion, then a `VERDICT:` line. Every
   verdict-bearing line carries its case id, so the harness can compare verdict
   signatures across iterations (§11.4.50).

The artifact's own sha256 is printed on an `ARTIFACT_SHA256:` line as evidence for
the record; the verdict never reads it (it necessarily differs between the RED and
the GREEN).

## Related scripts

- `tests/release/test_render_release_entry.sh` — the battery that owns this
  property's mutation coverage and builds its own RED and GREEN from git history.
  This guard is the live-artifact observation the custody chain invokes; the two
  serve different seams and neither replaces the other.
- `scripts/custody/probes/live_artifact_probe.sh` — the probe whose live target
  supplies `--artifact` here, and `scripts/custody/probes/live_items.tsv` — the
  row that names this item's subject, guard, pre-fix revision and support trees.
- `scripts/release/render_release_entry.py` — the artifact under test.
- `docs/scripts/record_custody_pairs.md` — the custody harness guide.

## Last verified

2026-12-06 — RED on the pre-fix artifact (`87923dc6^`, sha256 `94424a8e…`):
`N1`, `N2`, `N3`, `N4` FAIL (`2026-13-45`, `<CON-NNN>` and `DRAFT` all rendered and
exited 0; `--draft` was a usage error), `N0` PASS as the needle, guard exit 1.
GREEN on the current artifact (sha256 `3ad49314…`): every assertion PASS, guard
exit 0. Recorded in `docs/qa/custody/CON-513/{red.txt,green.txt}` at `runtime`
class, fingerprints `94424a8e…` → `3ad49314…`.
