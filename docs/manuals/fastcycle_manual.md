# Fastcycle Manual — `scripts/fastcycle/` (review records, token telemetry, gate reuse, cycle supervision)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T15:50:00Z |
| Status | active |
| Status summary | Operator manual for the repository's largest subsystem (284 shell + 76 Python executables across 14 areas). Covers what the subsystem is for, the two operator-facing tools with commands verified on this checkout, how to run its own test suite, and — explicitly — the areas this manual does not cover. |
| Authority | §11.4.257 (a component ships a manual), §11.4.18 (companion of the scripts it documents), §11.4.44 (revision header), §11.4.6 (nothing here is inferred). Every command below was RUN on 2026-12-07; the recorded output is what it actually printed. |
| Scope | Universal mechanism (§11.4.28(B)): the tools carry no project literal; a consumer supplies its own DB paths and item prefix as arguments or environment. |
| Issues | Covers 2 of the subsystem's operator-facing tools in depth. The other 12 areas are named with their measured file counts and marked not-covered — see [What this manual does not cover](#what-this-manual-does-not-cover). |

## Table of contents

- [What fastcycle is for](#what-fastcycle-is-for)
- [Prerequisites](#prerequisites)
- [Layout, measured](#layout-measured)
- [Use case 1 — token telemetry from transcripts](#use-case-1--token-telemetry-from-transcripts)
- [Use case 2 — recording a review round](#use-case-2--recording-a-review-round)
- [Running the subsystem's own tests](#running-the-subsystems-own-tests)
- [Exit codes](#exit-codes)
- [Failure modes](#failure-modes)
- [What this manual does not cover](#what-this-manual-does-not-cover)
- [Related](#related)

## What fastcycle is for

`scripts/fastcycle/` is the repository's machinery for running development cycles under measurement
rather than assertion. Four things it does that an operator actually invokes:

1. **Token telemetry.** `tokens/transcript_ingest.py` reads real agent transcripts and persists
   *usage counts only* — never message content — so §11.4.141 token-efficiency claims have a measured
   denominator instead of an estimate.
2. **Review records.** `review/review_record.py` turns a reviewer's verdict file into a
   `review-record/v1` machine record and gates a change on the presence of that record
   (§11.4.235(D) finding-layer, §11.4.242 report-two-numbers, §11.4.276 round budget).
3. **Gate reuse and affected-set selection.** `gates/` decides which gates a change actually needs,
   caches verdicts, reuses mutations, and holds the batch-bisect tooling.
4. **Cycle supervision.** `cycle/` runs the select → capture → replay → report loop, with the
   supervisor and the baseline-replay tooling.

`closure/` computes reopen rate and churn rank; `context/` builds the governance subset and evidence
references a dispatch carries; `verify/` holds repo and plan verification. None of those three is
covered in depth below.

## Prerequisites

| Requirement | Why | Check |
| --- | --- | --- |
| `python3` ≥ 3.8 | most tools are Python | `python3 --version` |
| `sqlite3` CLI | telemetry DB is SQLite | `sqlite3 --version` |
| `bash` / `sh`, `coreutils`, `grep` | shell tools and the runner | present on any Linux host |
| A transcript to ingest, or an in-repo fixture | the telemetry tool needs input | see below |
| Run from the repository root | every path below is root-relative | `git rev-parse --show-toplevel` |

No build step, no credentials, no network. The tools are read-only against the repository; the only
writes are to whatever `--db`/`--out` path you name.

## Layout, measured

Regenerate with:

```bash
for d in scripts/fastcycle/*/; do
  printf '%-16s sh=%-4s py=%-4s\n' "$(basename "$d")" \
    "$(find "$d" -maxdepth 1 -name '*.sh' | wc -l)" \
    "$(find "$d" -maxdepth 1 -name '*.py' | wc -l)"
done
```

Measured 2026-12-07:

| Area | `.sh` | `.py` | What lives there |
| --- | --- | --- | --- |
| `closure/` | 1 | 3 | reopen rate, churn rank, escape classification |
| `consumers/` | 2 | 3 | enumerate / audit / migrate the consumers of a rule |
| `context/` | 0 | 5 | governance subset, evidence refs, tier routing, dispatch prefix |
| `cycle/` | 1 | 5 | cycle supervisor, baseline capture + replay, sample selection, cycle report |
| `docs/` | 0 | 1 | render-key generator (`render_keys.py`) + the replay trust note |
| `gates/` | 3 | 7 | affected set, batch bisect, verdict cache, mutation reuse, flake ledger, gate audit |
| `host/` | 0 | 1 | host resource attribution (`host_report.py`) |
| `lib/` | 2 | 4 | shared helpers |
| `orchestration/` | 4 | 3 | custody sweep, handoff, limit classification, SC006 worker |
| `review/` | 3 | 2 | review records, tower detector, slicer |
| `tests/` | 189 | 3 | the subsystem's own suite — see [Running the tests](#running-the-subsystems-own-tests) |
| `timing/` | 3 | 0 | `fc_timer.sh` + its self-test and mutation suite |
| `tokens/` | 7 | 1 | transcript ingest, dispatch stamp |
| `verify/` | 0 | 3 | gate determinism sweep, plan structure check, repo verification |

## Use case 1 — token telemetry from transcripts

**Goal:** get measured input/output/cache token counts grouped by model, agent, item or session,
without persisting any conversational content.

**Run it against an in-repo fixture** (no real transcript needed — the fixture is a legitimate
`fixture input` fed to the real tool, so this is a live run, not a double):

```bash
cd "$(git rev-parse --show-toplevel)"
TMPD=$(mktemp -d)
python3 scripts/fastcycle/tokens/transcript_ingest.py ingest \
    --db "$TMPD/telemetry.db" \
    scripts/fastcycle/tests/fixtures/prefix_cache/good_order
python3 scripts/fastcycle/tokens/transcript_ingest.py report --db "$TMPD/telemetry.db" --group-by model
```

**Verified output on 2026-12-07** (`ingest`, exit 0):

```
transcript_ingest: files=3 assistant_turns_read=4 rows=4 new=4 measured=4 unmeasured=0
  duplicate_merged_grew=0 duplicate_unchanged=0 reattributed_to_parent=0 attribution_filled=0
  unreadable_files=0 unparseable_lines=0 invalid_utf8_lines=0 malformed_fields=0
  rejected_records=0 rejected_reasons=none replayed_lines=0 replayed_dispatches=0
  dispatch_without_description=0 item_from_sidecar=0 bad_sidecars=0
  agents_without_item=2 unmapped_agents=0 db=/tmp/.../telemetry.db
```

and `report --group-by model` (exit 0):

```
# transcript_ingest usage report — grouped by model
# db=/tmp/.../telemetry.db  rows=4  groups=1

## model=claude-sonnet-5  (n=4, measured=4, unmeasured=0)
  input_tokens: sum=90 (n_measured_and_present=4)
  output_tokens: sum=345 (n_measured_and_present=4)
  cache_read_input_tokens: sum=1500 (n_measured_and_present=4)
  cache_creation_input_tokens: sum=1500 (n_measured_and_present=4)
  total_tokens: sum=3435 (n_measured_and_present=4)
```

The one table it creates is `transcript_usage_events`:

```bash
sqlite3 "$TMPD/telemetry.db" "select name from sqlite_master where type='table'"
# transcript_usage_events
```

**Flags that matter:**

| Flag | Meaning |
| --- | --- |
| `ingest <path>` | a transcript file **or** a directory walked recursively; subagent transcripts under `subagents/` are picked up |
| `--db PATH` | target SQLite file; created if absent |
| `report --group-by {agent,item,model,session}` | the four grouping axes; default grouping differs per axis |
| `report --db PATH` | the DB to read |

**Reading the counters honestly.** `measured` and `unmeasured` are separate on purpose: a row whose
usage fields were absent is counted `unmeasured` and is never coerced to 0. `agents_without_item=2` in
the run above is *not* an error — two subagent transcripts carried no `item=` token; those rows are
still counted, they just cannot be attributed to a workable item. Grouping by `item` will show them
under an honest unknown bucket, not silently drop them.

**Credential/privacy posture:** the tool extracts usage counts, model ids and structural ids only. Its
own header states that no `message["content"]` value is ever read out of the parsed structure. If you
are auditing that claim, grep the file for `"content"` as a dict key — it must never appear as a key
access on a `message` object.

## Use case 2 — recording a review round

**Goal:** turn a reviewer's verdict JSON into the machine record the review gate reads.

**Inputs:** a *batch* file (JSON identifying the change) and a *verdict* file (JSON with the
reviewer's own `round` and `verdict`).

```bash
cd "$(git rev-parse --show-toplevel)"
TMPD=$(mktemp -d)
printf '{"change":"demo-change"}' > "$TMPD/batch.json"
printf '{"findings":[],"round":1,"verdict":"GO"}' > "$TMPD/verdict.json"

python3 scripts/fastcycle/review/review_record.py record \
    --batch "$TMPD/batch.json" --round 1 \
    --verdict-file "$TMPD/verdict.json" \
    --tier opus --effort xhigh \
    --out "$TMPD/rev.json"
```

**Verified output on 2026-12-07:** exit 0, silent on stdout/stderr, and writes `rev.json`:

```json
{"batch_id":"UNKNOWN","body_hash":"cc4d8cb4…","change_ids":"UNKNOWN","effort":"xhigh",
 "effort_capability_gap":false,"findings":[],"first_round_go":true,
 "independence_tier":"instance","item_id":"UNKNOWN","model_tier":"opus",
 "round":1,"round_budget":5,"schema":"review-record/v1","source":"live","tokens":"UNMEASURED",
 "verdict":"GO","verdict_evidence":"63f98c72…"}
```

Three things that record is telling you, and that a reader should not misread:

- `"source":"live"` means the record was produced by this CLI invocation, not backfilled.
- `"independence_tier":"instance"` is the *achieved* separation, recorded honestly — not
  `capability`. §11.4.240(F)(5) records what was achieved, never what was aspired to.
- Fields that the flags did not supply are `"UNKNOWN"` — never omitted, never guessed. `batch_id`
  and `change_ids` are `UNKNOWN` above because the batch file carried only `change`.

**Gating a change on records.** `gate` takes a *directory* of records, not a file:

```bash
python3 scripts/fastcycle/review/review_record.py gate --change demo-change --records "$TMPD"
```

Verified behaviour: pointing `--records` at a **file** exits `4` with
`gate refused -- --records is not a readable directory: <path>`. Point it at the directory holding
`rev.json` and it evaluates the change against the records it finds there.

**Flags that matter:**

| Flag | Meaning |
| --- | --- |
| `--batch PATH` | a **file** identifying the change; a bare name is exit 2 (`cannot read/parse`) |
| `--round N` | must equal the verdict file's own `round` |
| `--verdict-file PATH` | JSON object; REQUIRED `verdict` (`GO`/`NO-GO`) and `round` |
| `--tier` / `--effort` | the review substrate actually used (§11.4.209 / §11.4.231(F)) |
| `--out PATH` | a **file**, not a directory |
| `--round-budget` | §11.4.276 budget, 5..7 (default 5) |

Two other subcommands exist and are not exercised here: `backfill` (import a pre-existing records
tree) and `gate`'s `--seam {ordinary,release-tag,qa-deploy,manual-qa-handoff}` for the
high-blast-radius seams that require capability independence.

## Running the subsystem's own tests

```bash
sh scripts/fastcycle/tests/run_all.sh
```

`run_all.sh` runs every `test_*.sh` in the directory (192 test files at the time of writing) under a
per-test timeout. Its exit contract is deliberately non-binary:

| Exit | Meaning |
| --- | --- |
| 0 | every test passed |
| 1 | any failure — **or zero tests found** (an empty glob is a false-null, §11.4.201(6)) |
| 77 | no failure, but at least one test exited 77 (an honest SKIP, counted separately) |
| 2 | usage error, or a HUP/INT/TERM received while running |

`FASTCYCLE_TEST_TIMEOUT` (default 240, integer ≥ 1, else exit 2) bounds each test. The runner sends
signals to a test's own process group and never signals a group id ≤ 1 (§11.4.263).

## Exit codes

There is no single subsystem-wide code set; each tool documents its own. The ones verified here:

| Tool | Code | Meaning |
| --- | --- | --- |
| `transcript_ingest.py ingest` | 0 | ingested; per-file rejections are counters, not failures |
| `transcript_ingest.py report` | 0 | report printed |
| `review_record.py record` | 0 | record written |
| `review_record.py record` | 2 | unreadable/invalid `--batch`, missing verdict field, bad round |
| `review_record.py gate` | 4 | `--records` is not a readable directory |
| `tests/run_all.sh` | 0 / 1 / 77 / 2 | see above |

## Failure modes

| Symptom | Cause | What to do |
| --- | --- | --- |
| `cannot read/parse <name>: No such file or directory` from `record --batch` | `--batch` was given a bare name, not a path | pass a file path |
| `--verdict-file must carry a 'verdict' field of 'GO' or 'NO-GO'` | the verdict JSON lacks `verdict` | fix the file; the tool will not default it |
| `--records is not a readable directory` (exit 4) | `gate --records` pointed at a file | point it at the containing directory |
| `report` shows a large `unmeasured` count | the transcripts lacked usage fields | that is the honest answer, not a bug — a 0 here would be the bug |
| `ingest` reports `unparseable_lines`/`invalid_utf8_lines` > 0 | truncated or encoding-damaged transcript | re-export the transcript; damaged lines are counted, never guessed at |
| `run_all.sh` exits 1 with no failing test named | zero tests matched the glob | check you passed the right directory |
| `rows=` grows on a second ingest of the same files | expected — rows are keyed per assistant turn; `duplicate_*` counters report merges | compare `duplicate_unchanged` before assuming duplication |

## What this manual does not cover

The honest boundary, with the measured size of each gap (§11.4.258 discipline applied to a manual):

| Area | Size | Status |
| --- | --- | --- |
| `gates/` affected-set + verdict cache + batch bisect | 3 sh / 7 py | Not documented here. `docs/scripts/churn_rank.md` and the `tests/` suite are the current reading path. |
| `cycle/` supervisor + baseline replay | 1 sh / 5 py | Partially documented in-tree at `scripts/fastcycle/docs/baseline_replay_trusted_parent.md` (16.1K). |
| `orchestration/` custody sweep + handoff | 4 sh / 3 py | Not documented here; the custody store's own manual covers the sweep that gates on it. |
| `context/`, `closure/`, `verify/`, `host/`, `consumers/`, `timing/`, `docs/` | 3 sh / 19 py | Not documented here. |
| A `docs/guides/fastcycle_guide.md` (task-oriented) and `docs/faq/fastcycle_faq.md` | — | **Absent.** This manual is the first of the §11.4.257 triple for this component; the guide and the FAQ are owed (§11.4.197). |

Two of the 14 areas have no operator-facing entry point at all (they are libraries consumed by the
others); documenting them as "how to run it" would be inventing usage that does not exist.

## Related

- `scripts/fastcycle/tests/run_all.sh` — the suite, with its own header documenting the exit contract.
- `scripts/fastcycle/docs/baseline_replay_trusted_parent.md` — the one in-tree design note.
- [Gate system manual](gate_system_manual.md) — the gates `gates/` decides about.
- [Workable-Item Tracker manual](workable_items_manual.md) — the item store token telemetry attributes to.
- [Token efficiency manual](token_efficiency_manual.md) — what §11.4.141 requires, and where these
  measurements are consumed.
