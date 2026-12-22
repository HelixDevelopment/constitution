# testing / recent_work_validate.sh

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-05 |
| Last modified | 2026-12-22T18:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [What counts as "recent"](#what-counts-as-recent)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
  - [Exit codes](#exit-codes)
- [Where the artefact lives](#where-the-artefact-lives)
- [Freshness is content, not mtime](#freshness-is-content-not-mtime)
- [Command safety](#command-safety)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/testing/recent_work_validate.sh` (engine: `scripts/testing/recent_work_validate.py`) is the
**section 11.4.46** entry point. The anchor says one thing plainly: before a post-flash or full-suite
run, the RECENT work is re-validated first, and the full suite **refuses to start** without the
artefact that proves it.

Before this landed, the mandated path did not exist. `docs/qa/mandated_artefact_audit_2026-12-05/
AUDIT.md` (section F1, row `§11.4.46`) recorded it as a **silent gap**: the anchor named the script,
no file existed, and no `scripts/gates/gate_ledger_deferrals.tsv` row registered the debt. Section
11.4.227 forbids exactly that state — a rule the corpus reports in force while nothing enforces or
records it.

| Stage | Owner | Note |
| --- | --- | --- |
| decide what "recent" means | engine | the anchor's own three sources, never a taste-based window |
| map an item to a test | engine | declared evidence command first, then the item's file-scope manifest against `config/full_suite_manifest.tsv` |
| run the test | engine | argv list, never a shell; only a repository file run by `bash`/`sh`/`python3` |
| bind the result to a tree | engine | HEAD sha + a hash of `git status --porcelain` |
| refuse the full suite | `scripts/run_full_suite.sh` | exit 12 `REFUSED-RECENT-WORK`, before any unit runs |

## What counts as "recent"

The definition is the anchor's, not the tool's:

1. **`docs/Issues.md`** — items whose `**Status:**` is `In progress`, `Ready for testing` or
   `Reopened`, read with the section 11.4.15 "within 8 non-blank lines of the heading" window.
   `Queued`, `In testing`, `Operator-blocked` and the terminal values are outside the anchor's list;
   the artefact records the full status census so the exclusion is auditable.
2. **`docs/Fixed.md`** — items closed inside `--window-days` (default **7**, the anchor's "last 7
   days"). A closure date is taken from an explicit field (`**Fixed-On:**`, `**Closed:**`),
   else the newest inline ISO token in the item (`**Reproduction:** … updated 2026-11-05T18:46:04Z`),
   else one `git blame --line-porcelain` pass over the document. An item with **no** date is
   INCLUDED and labelled `date-unknown` — the safe direction: validating one extra fix is cheap, and
   skipping a just-landed one is the failure this rule exists to prevent.
3. **`docs/CONTINUATION.md`** — the ACTIVE-WORK section (a heading `## 3. …` / `## 3 …`, or the
   names this repository uses: CURRENT STATE / CURRENT WORK / ACTIVE WORK / ACTIVE ITEMS / IN FLIGHT)
   and every `ATM-NNN`-shaped id it names. Ids that appear only in the document's HISTORY sections
   are deliberately not picked up.

## Prerequisites

- `bash` >= 4 and `python3` >= 3.9 (the engine imports its sibling `generate_summaries.py` by
  absolute path for the ONE section 11.4.44 header rule, so `python3 -I` works).
- `git` — for HEAD, the working-tree status hash, and the `Fixed.md` closure dates.
- `config/full_suite_manifest.tsv` (optional). Without it, only commands an item *declares* can be
  mapped; the artefact then records `no-test-mapped` rather than inventing a target.

## Usage

```bash
# the gate a full-suite run performs (read-only; exit 0 iff a FRESH artefact covers this tree)
scripts/testing/recent_work_validate.sh --check

# produce the artefact: select the recent items, run their mapped tests, write it
scripts/testing/recent_work_validate.sh --write

# what would be validated, without running anything
scripts/testing/recent_work_validate.sh --list

# bound a first campaign on a large backlog
scripts/testing/recent_work_validate.sh --write --max-items 10 --max-tests 2 --timeout 120

# a root other than this checkout, and an explicit artefact path
scripts/testing/recent_work_validate.sh --write --root /path/to/project --artifact /tmp/rw.json
```

Every mode prints one `RECENT-WORK: <VERDICT> …` line, so a caller never parses prose.

### Exit codes

| Code | Meaning |
| --- | --- |
| 0 | `--check`: a fresh artefact covers this tree. `--write`: validation ran and PASSed |
| 1 | `--check`: missing / stale / expired / unreadable / verdict FAIL. `--write`: verdict FAIL or `--strict` |
| 2 | usage or environment error |
| 4 | internal error (a required sibling module is missing) |
| 5 | `--write`: BLIND — a tracker has item headings and the parser matched none |

### Sibling shards count as one test

A mapped test whose file name is `<stem>_shard_<i>of<n>.<sh|py>` is one quarter of a runner that was split to fit
the time budget, not an alternative to its siblings. When the engine selects one such wrapper it selects every
regular-file sibling of the same stem, count and extension in the same directory (`mapped_by:
shard-sibling-of:<path>`), and the whole group uses ONE slot of `--max-tests`; the other cap rules are
unchanged. Proof: `tests/testing/test_recent_work_validate_shards.sh` (all four
`created_at_r2_mutation_shard_<i>of4.sh` selected at the default cap of 4, none dropped).

## Where the artefact lives

The anchor's own path is `/data/local/tmp/.recent_work_validated` on a device. The repo-local
equivalent is **out of tree**:

```text
${XDG_CACHE_HOME:-$HOME/.cache}/helix/recent_work/<repo>-<head12>/recent_work_validated.json
```

Putting it inside the repository would dirty the working tree, and the section 11.4.40 runner refuses
a dirty tree (`PARTIAL-DIRTY-TREE`) — a marker that invalidates itself. `--artifact` and the entry
point's `--artifact` override the path.

## Freshness is content, not mtime

The artefact carries `fingerprint.head` and `fingerprint.tree_state`. `--check` re-computes both and
refuses when either moved, then applies the age budget (`ttl_hours`, default 24, `0` disables). A
commit, or any edit that shows up in `git status`, therefore invalidates the artefact — which is the
point: it certifies one exact tree.

## Aggregators (`runall-members`)

A test that the manifest declares as `kind=runall`, `class=entry`, runner `runall-members` (for example `scripts/fastcycle/tests/run_all.sh`, 186 serial members, hours long) cannot fit any per-item budget. It is therefore NOT executed by this validator: it is recorded with verdict `COVERED-BY-MEMBERS`: it is not counted in `tests_run` or `pass`, it has its own `covered=N` column (in the totals, the `--write` line and the `--check` line, with a NOTE), and a run with covered > 0 and no failure has the overall verdict `PARTIAL-COVERED` (accepted by `--check` like `PARTIAL-SKIPS`; any FAIL still wins). The artefact records `covered_by_members` and an explanatory tail. Coverage is claimed only while at least one `member` row names the aggregator in `covered_by` AND every such member file exists on disk; otherwise (no members, a missing member file, runner `runall-whole`) the aggregator is run with the normal budget and a failure or timeout is recorded as such. The global `--timeout` is unchanged. The members themselves are validated by the full-suite stage (section 11.4.40) and by any tracker item that cites them directly; this validator does not claim to have run them.

## Command safety

A declared command (for example the `green-command` of a section 11.4.292 `**Reproduction:**` line)
is NOT executed as shell text. It is parsed into an argv list of the shape
`bash|sh|python3 <regular-file-inside-the-root> [≤4 literal args]`; anything else — a redirect, a
pipe, an absolute path, a `..` component, a symlink, an unknown word — is **refused** and recorded
with its refusal reason. `--write` therefore cannot become a general-purpose command runner driven by
tracker prose (section 11.4.287: a destructive-path guard exists because tracker and report text is
attacker-adjacent input).

## Edge cases

- **All items excluded by status** → `items=0` with every source `ok`: a legitimate zero, exit 0.
- **A tracker with headings and no parsable item heading** → `state=unparsed` on that source,
  `--write` exits **5 BLIND** and writes nothing. A blind parser and an empty selection return the
  same zero, so the zero alone is never evidence (sections 11.4.201(6)-(7), 11.4.273).
- **A missing tracker** → the source is recorded `absent`; the artefact is still written and honest.
- **`CONTINUATION.md` with no active-work heading** → `no-active-work-section`, recorded, never
  silently treated as "no active work".
- **A failing mapped test** → `verdict=FAIL`, `--write` exits 1, and `--check` refuses until the fix
  lands or `--allow-failures` records the decision.
- **Item cap** → `--max-items` (default 60) caps the campaign; the truncation count is reported in
  `--list` and stored as `truncated_items`.

## Internal behaviour

1. Parse the three documents into ordered fields. A field value is **multiline** (the lines under its
   label until the next `**Name:**`), because the trackers put file scopes and evidence commands
   below their labels — a same-line-only reader reported an empty scope for 33 of 60 items when
   measured on 2026-12-05, an empty value indistinguishable from an absent one.
2. Order the campaign `Fixed.md` → `Issues.md` → `CONTINUATION.md`, so the cap can never hide a
   just-closed fix behind a 500-item open backlog.
3. Map tests: declared commands (trimmed to their runnable prefix, with the declared text kept as
   `declared_command`), then the item's file-scope tokens against the manifest. A trimmed record
   still carries its **subject**: `path` is the trimmed prefix's target, so `path == argv[1]` for
   every runnable record and a `FAIL` can always be traced back to the file that failed. (Measured
   2026-12-06: records with `runnable=true`, `trimmed=true` and `path=""` — a verdict naming no test
   file; 8 were reported from one artefact and 11 reproduced on a later tree.)
4. Run each runnable test with `subprocess.run(argv, cwd=root, timeout=…)` and record `rc`/verdict.
5. Write the artefact temp-then-rename with an fsync of the file and its directory.

Every field except the measured `duration_s` is deterministic: two `--write` runs on one tree with one
`SOURCE_DATE_EPOCH` produce identical JSON.

## Related scripts

- `scripts/testing/recent_work_validate.py` — the engine (every decision lives here).
- `scripts/run_full_suite.sh` — the consumer: exit 12 `REFUSED-RECENT-WORK` before any unit runs, and
  `--allow-unvalidated-recent-work` for a recorded, announced override.
- `scripts/testing/generate_summaries.py` — the imported sibling (the ONE section 11.4.44 header rule).
- `tests/testing/test_recent_work_validate.sh` — the paired test, including the section 1.1 mutations.

## Last verified

2026-12-07 — `bash tests/testing/test_recent_work_validate.sh` → `total: PASS=56 FAIL=0`, with the
four in-file mutations (freshness dropped, Fixed window dropped, BLIND needle dropped, trimmed
record's target dropped) each CAUGHT. Before this run the same suite was `PASS=51 FAIL=0`; cases
13a-13d (the record names its subject) are the addition that made 4 new assertions and mutation M4
necessary.

### Aggregator coverage limits

Coverage is keyed on the aggregator's script path only: a declared command that passes extra arguments (a narrowed directory, for example) is also treated as that aggregator. Whether the member rows are truly invoked by the aggregator is NOT checked here; that truth comes from the manifest gate `bash scripts/run_full_suite.sh --verify-manifest` (`MANIFEST-OK`), which this validator depends on and does not run. The run_all.sh budget change itself needs its own tracker item (CON-PENDING-RUNALL-BUDGET); it is not CON-262's acceptance.
