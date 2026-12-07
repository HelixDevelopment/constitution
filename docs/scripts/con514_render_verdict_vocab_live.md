# con514_render_verdict_vocab_live.sh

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

The LIVE regression guard for CON-514. `render_release_entry.py` accepted only
four retest verdict words (`PASS-FULL`, `PARTIAL-TOPOLOGY`, `FAIL`, `NOT RUN`)
while the full-suite runner ends a run with eleven (rehearsal B-M1 of the v73.4 dry
run), so a true result could only be written as a word the entry never used. The
defect is a property of a REAL interpreter's decision against the REAL runner's
table, so this guard observes both live: it reads the runner's `RETEST_RESULTS`
with a `python3` process — the same `ast` table the fix reads, never an import and
never a copy — and then feeds EVERY word of that table to the artifact through its
real CLI, reading the process's own exit status and output.

The guard carries no word list of its own. A guard with a copied list would keep
passing after the runner gained a twelfth word, which is the same drift this item
is about (§11.4.251: one source, never a copy).

The guard judges only the bytes it is handed (`--artifact`), never a revision it
chose itself — the custody harness points it at the artifact the live deployment
target installed, so the DEPLOYED bytes are what run. It resolves the runner at
`../full_suite/run_full_suite.py` relative to the artifact, which is the path the
artifact itself resolves, so a deployment that carries the script without its table
is a refusal, never a PASS.

## Prerequisites

- `bash`, `python3` (3.9+), `sha256sum`, `mktemp`, `grep`.
- `scripts/lib/safe_rm.sh` (the sanctioned delete helper, §11.4.287).
- The runner beside the artifact: for a deployed artifact the custody row's
  `mirrors` column must carry `scripts/full_suite`, otherwise the runner is absent
  and the guard exits 2.

## Usage examples

```bash
# the artifact the live target installed (what the custody harness invokes)
bash scripts/custody/guards/con514_render_verdict_vocab_live.sh \
     --artifact /tmp/constitution-custody-live/CON-514/scripts/release/render_release_entry.py

# the working-tree artifact, for a manual look
bash scripts/custody/guards/con514_render_verdict_vocab_live.sh

# a deployment that mirrors the runner elsewhere
#   (the artifact always resolves ../full_suite, so the runner must sit there)

# through the custody harness (--check observes only; without it the pair is written)
bash scripts/custody/record_custody_pairs.sh --check --item CON-514 \
     --evidence-class runtime \
     --runtime-probe "env CUSTODY_LIVE_ITEM=CON-514 bash $PWD/scripts/custody/probes/live_artifact_probe.sh"
```

## Edge cases

- **The artifact is absent or unreadable** — exit 2 before any observation.
- **The runner is absent beside the artifact, or unreadable** — exit 2. The table is
  the one source; without it no word can be derived and nothing may be guessed.
- **`RETEST_RESULTS` is missing, duplicated, not a literal table, or holds a
  mistyped row** — exit 2 with the reason the reader found. A malformed table is a
  config error, not a verdict.
- **The runner declares no gap-class word** — `N3` FAILs, because the observation
  then has no subject; a guard that cannot see its own subject is blind
  (§11.4.201(6)).
- **The renderer refuses even `PASS-FULL` (`N1`)** — the accept direction is blind,
  so the later verdicts would mean nothing.
- **A word list that grows later** — the guard follows it automatically; that is
  the point of reading the table instead of copying it.
- **Determinism** — `N6` compares two runs of the SAME artifact (exit status and
  full output), so a renderer that emitted a timestamp would be caught here.

## Internal behaviour

1. Read the runner's `RETEST_RESULTS` with `ast.literal_eval` in a `python3`
   process and print `word<TAB>class` per row; refuse (exit 2) on any malformed
   shape.
2. `N0`/`N0b` — control needles on the table itself: the known-present word
   `PASS-FULL` must be found and a fabricated word must not be.
3. `N1` — accept-direction needle: `PASS-FULL` must render (exit 0).
4. `N2` — every word the table declares must render (exit 0); the count and the
   refused words are reported.
5. `N3` — every word of class `gap` or `gap-not-run` must render with an explicit
   `[gap:` note, so a gap can never read as a section 11.4.40 retest.
6. `N4` — longest-word-first: `PASS-FULL-WITH-KNOWN` must not render as `PASS-FULL`.
7. `N5` — refuse direction: a word no runner declares must be refused.
8. `N6` — determinism: two runs of the same word must agree in exit status and
   output.
9. One `PASS`/`FAIL` line per assertion, then a `VERDICT:` line. Every
   verdict-bearing line carries its case id, so the harness can compare verdict
   signatures across iterations (§11.4.50).

`ARTIFACT_SHA256:` and `RUNNER_SHA256:` are printed as evidence for the record; the
verdict never reads them.

## Related scripts

- `tests/release/test_render_release_entry.sh` — the battery that owns this
  property's mutation coverage and builds its own RED and GREEN from git history.
  This guard is the live-artifact observation the custody chain invokes; the two
  serve different seams and neither replaces the other.
- `scripts/full_suite/run_full_suite.py` — the one source of the verdict words
  (`RETEST_RESULTS`).
- `scripts/release/render_release_entry.py` — the artifact under test.
- `scripts/custody/probes/live_artifact_probe.sh` and
  `scripts/custody/probes/live_items.tsv` — the probe and the row whose `mirrors`
  column carries `scripts/full_suite` into the deployment.
- `docs/scripts/record_custody_pairs.md` — the custody harness guide.

## Last verified

2026-12-06 — RED on the pre-fix artifact (`87d61ba4^`, sha256 `db18f6c2…`): `N2`
refused 8 of the runner's 11 words, `N3` found no gap note, `N4` FAIL, `N0`, `N0b`,
`N1`, `N5`, `N6` PASS as needles, guard exit 1. GREEN on the current artifact
(sha256 `3ad49314…`): all 8 assertions PASS against the runner's own 11-word table,
guard exit 0. Recorded in `docs/qa/custody/CON-514/{red.txt,green.txt}` at `runtime`
class, fingerprints `db18f6c2…` → `3ad49314…`.
