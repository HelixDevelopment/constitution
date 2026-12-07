# git-env census drift — CON-653 (2026-12-06)

| Field | Value |
| --- | --- |
| Item | CON-653 (`Bug`, `Queued`) — the census drift, NOT CON-402 |
| Measured on | head `549451ce962ef8ceb549de2330d68f487d58cc96` (and again on `481f95f0`) |
| Verdict | REPRODUCED LIVE — the census of this tree FAILs: 171 unscrubbed members |
| Evidence class | host-only / gate-logic (§11.4.289) — the instrument runs on the host |

## The measurement

`census_run.txt` — `python3 scripts/validation/git_env_class_census.py` → exit 1,
`members=979 hermetic=615 exempt=193 unscrubbed=171` (universe=2572, tracked=accounted,
unclassified=0). `universe` was 1694 and `members` 551 at the CON-402 landing
(`docs/qa/gitenv_class_r4_2026_11_15/README.md`: `unscrubbed=0`).

`class_test_only_census.txt` — the class test the census is bound to,
`bash tests/test_git_env_class.sh --only-census` → case **C1 FAIL**, `universe '2572' members '979'`
(want exit 0, PASS). Every needle case around it is GREEN (`C1b` 942 files the independent
`git grep` finds are census members, `C1c` spot members HERMETIC/EXEMPT as expected, `C1d` all 334
tracked writers are members), so the instrument is not blind — the tree is genuinely unscrubbed.

`census_tsv.tsv` — the per-member rows. `unscrubbed_paths.txt` — the 171 paths.

## Composition of the 171

| Kind | Count |
| --- | --- |
| mentions git, no file-level scrub and no exemption row | 113 |
| real git writer, no file-level scrub | 46 |
| python scrub in the ineffective (not top-level `_ge_os.environ.pop`) form | 4 |
| scrub line whose list differs from `CL_GIT_SCRUB_VARS` | 3 |
| refused on a U+001B control character (fail-closed, CON-450 r4) | 2 |
| writer reached through a wrapper (`pr_git`) that does not scrub | 1 |
| TypeScript, for which the census defines no canonical scrub form | 2 |
| **total** | **171** |

By language: 117 shell, 50 python, 2 js, 2 ts.

## Root cause (measured, not inferred)

`present_at_landing.txt` and the `git cat-file -e e90d4aea:<path>` walk over the 171:

- **160 of the 171 did not exist at the CON-402 landing** — they were added by later commits;
- the remaining **11 existed at the landing and were each edited since** (1 to 17 commits each:
  `scripts/full_suite/run_full_suite.py` 17, `tests/release/channel_census.py` 13,
  `tests/release/env_census.py` 8, and 8 more).

Nothing re-checked them because **the census is invoked only by `tests/test_git_env_class.sh`**, a
full-suite manifest entry. No pre-build gate, no pull-seam step and no commit seam runs it, so a file
enters the class by being committed and only a full-suite run notices. That is the §11.4.205 failure
("a check that runs only when asked") one level up from the bug the census guards.

## CON-402's own fix is NOT what fails here

`sentinel_green_scrubbed_gate.txt` — the item's own RED instrument
(`docs/qa/gitenv_class_2026_11_14/tools/sentinel_run.sh.txt`) run against a scrubbed gate on this
head: `SENTINEL=UNCHANGED`, sentinel fingerprint identical before and after, under
`GIT_DIR=<sentinel>/.git`, gate exit 0. The pre-fix signature ("sentinel repository CHANGED under
GIT_DIR while the gate exits 0") no longer reproduces: the scrub mechanism works. What is open is
whole-tree completeness — the census's own verdict — not the mechanism.

## Acceptance for CON-653

1. `git_env_class_census.py` exits 0 on main with its control needles green.
2. Each of the 171 is either scrubbed or carries a justified exemption row from the closed reason set.
3. A seam runs the census (post_update_hook step + the pre-build gate list) so the count cannot grow
   again; its paired mutation proves the seam FAILs on a newly unscrubbed file.

## Limits (§11.4.6)

- No device or live-target surface: the census reads tracked files on the host.
- The exemption rows a fix adds must be justified one by one; a blanket row would move the count to
  zero while re-opening the class (§11.4.261).
