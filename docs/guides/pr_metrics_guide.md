# PR Metrics Guide — measurement events and the frozen speed baseline (WP-S0)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-28 |
| Last modified | 2026-12-29T09:00:00Z |
| Status | active |
| Status summary | Task-oriented guide for `scripts/speed/pr_metrics.py`: record events, report metrics, compare with the frozen baseline `config/speed_baseline_2026_12.json`. |
| Authority | Work package S0 of the review and delivery speed plan; trend metric only, never a gate (§11.4.230(E.6)). |
| Scope | Universal (§11.4.17); the baseline numbers are this repository's own history (PRs #120 to #161). |
| Issues | none |
| Issues summary | — |
| Fixed | initial creation |
| Fixed summary | — |
| Continuation | — |

## Table of contents

- [What it is for](#what-it-is-for)
- [Definitions (fixed once)](#definitions-fixed-once)
- [Record an event](#record-an-event)
- [Report](#report)
- [Compare with the baseline](#compare-with-the-baseline)
- [The frozen baseline](#the-frozen-baseline)
- [Honest limits](#honest-limits)

## What it is for

The speed study could not split a PR's wall time into fix, harness and queue time, because nothing
recorded it. This tool records the events and computes the numbers from one fixed set of definitions,
so a later speed-up claim can be compared with a baseline that cannot drift.

## Definitions (fixed once)

| Term | Definition |
| --- | --- |
| Merged PR | A first-parent merge commit on the chosen ref whose subject starts `Merge pull request #N `. |
| Non-merge commit | A commit of the PR with one parent, in the range `base-parent..pr-head`. |
| Base merge | A commit with two or more parents inside that range (main merged into the branch). |
| Twin-only commit | A commit whose files are **all** generated twins (`.html`, `.pdf`, `.docx`). A commit with a twin and a source file is not twin-only. |
| Wall | Author time of the first non-merge commit to commit time of the merge commit. |
| Review round | One report file `pr<N>/report*.md`. Its verdict is the first `GO`, `GO-with-follow-ups` or `NO-GO` after the word "verdict". |
| `UNKNOWN` | No data. Never printed as 0. |

## Record an event

```
python3 scripts/speed/pr_metrics.py record --journal ~/.local/state/helix/speed_events.jsonl \
  --pr 164 --item CON-PENDING-X --round 1 --event harness_start --head <sha>
```

The event is one of a closed set: `first_commit`, `precheck_start`, `precheck_end`, `review_dispatch`,
`review_start`, `review_end`, `fix_start`, `fix_end`, `harness_start`, `harness_end`, `queue_wait`
(needs `--seconds`), `base_merge`, `merged`, `parity_done`, `reopened`. The journal is append-only and
must be outside any git work tree; the tool refuses a path inside one.

## Report

```
python3 scripts/speed/pr_metrics.py report --repo . --ref origin/main --pr-min 162 [--journal J] [--reviews-dir D] [--json]
```

An empty PR range is BLIND (exit 2), not "zero PRs". Events of one round are walked in time order and an end pairs with the
latest open start; a start without an end, or an end without a start, is not counted as time and shows up as
`<kind>_unpaired` per PR and `unpaired_events` in the summary (a kind with no complete pair is `UNKNOWN`). With `--reviews-dir`,
`review_unparsed` counts reports without a recognisable verdict and `review_prs_without_folder` counts PRs with no report folder.

## Compare with the baseline

```
python3 scripts/speed/pr_metrics.py report --json ... > current.json
python3 scripts/speed/pr_metrics.py compare --baseline config/speed_baseline_2026_12.json --current current.json
```

Exit 0 no regression, 1 a lower-is-better value rose or the baseline (values, metadata or quoted block) no longer matches its recorded
sha256, 2 unreadable input, or a lower-is-better key is missing or `UNKNOWN` in the current report (nothing was compared), or a
`--lower-better` name is not a numeric baseline value. Compare within the same tier and size band; a week of small PRs would
otherwise look like a speed-up.

## The frozen baseline

`config/speed_baseline_2026_12.json` holds `values` (git-reproducible, on `source_ref`) and `quoted`
(figures quoted from the study, kept as context), each with a sha256. Re-running the report on
`source_ref` for #120 to #161 gives 33 merged PRs, 206 non-merge commits, 18 twin-only commits and
48 base merges. Editing a value, the metadata (`source_ref`, `pr_range`, `source_hashes`, name, frozen) or the quoted block without its hash, or deleting the quoted block, makes `compare` exit 1. The round-definition result on the reports of #120 to #161 (84 reports, 55 NO-GO) is frozen in `quoted`. The reopen/escape rate was not computed in S0 and stays `UNKNOWN`. Harness, fix and queue time
have no baseline (`UNKNOWN`); they exist only from the first recorded events onward.

## Honest limits

- Trend metric only. Nothing reads these numbers as a gate and none should.
- The journal is voluntary today: no step writes events by itself yet.
- Review rounds come from report files outside the repository; their verdict parse is a heuristic.
- The baseline wall median (3.54 h) differs from the study's 3.8 h because the sets differ (the study
  included PRs counted by `gh`; this baseline counts merge commits found on `source_ref`).
