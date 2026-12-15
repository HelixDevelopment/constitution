# Round 5 landing evidence — the merged tree passes every release suite (CON-2021)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15T13:45:43Z |
| Status | active |

## Table of contents

- [What this is](#what-this-is)
- [The merge of main](#the-merge-of-main)
- [What was run](#what-was-run)
- [Files](#files)
- [Honest boundary](#honest-boundary)

## What this is

Independent review round 5 of the `-pre-N` grammar item (tip `895eb35d`, report held outside the repository)
returned GO-with-follow-ups at `R_max` (§11.4.276(G)): no critical or important finding, twelve minor findings
F1-F12. To prepare the branch `task/release-accept-pre-n` for landing:

1. `github/main` (`a420d8c7`, with PRs #67 and #68) was merged into the branch by a merge commit, `6f68c56e`.
2. Documentation and comment-only follow-ups were committed as `1fb87408` (F6, F8, F9 documentation part, F10).
   Every finding, and the items found while preparing the landing, are recorded as UNFILED - owed in
   `docs/findings/release_tag_readers_unfiled_2026-12-15.md`.
3. The six release suites were run twice each on `1fb87408`, the merged tree. That is this directory.

No code or test behaviour changed after the review. The two test-file changes in `1fb87408` touch `#` comment
lines only (checked with `git diff` and `bash -n`).

## The merge of main

Four files changed on both sides: `CHANGELOG.md`, `docs/scripts/release_all.md`, `scripts/release/release_all.sh`
and `tests/release/test_release_all.sh`.

- **One textual conflict**, in the metadata header of `docs/scripts/release_all.md`: revision 26 on the branch
  against revision 23 on main. It was resolved to revision 27, keeping the later time.
- **`scripts/release/release_all.sh` merged without conflict.** The branch's hunks (tag derivation, about lines
  174-341 and 626) and main's hunks (`--record-retest-evidence`, about lines 381 and 480-535) do not overlap.
- **`tests/release/test_release_all.sh` merged without conflict.** The branch changed its section 6. Main added
  sections P and Q.
- **Cross-check.** For `CHANGELOG.md`, `release_all.sh` and `test_release_all.sh`, `git merge-file -p ours base
  theirs` gave output identical to the merged file. For `release_all.md` it differed only in the resolved header.
- **Nothing lost.** The merged tree has zero conflict markers. Every file of main is present and equal to its
  `github/main` blob unless the branch also changed it. Neither side deleted a file.
- **Messages kept.** The tag-derivation error messages ("no version tag", "no tag matches prefix", "no release
  targets") are unchanged.

The `CHANGELOG.md` entry of CON-2021 had been placed under the `## helixconstitution-v74-pre-2` heading by an earlier
merge of main (`5278a8fd`). `1fb87408` moves it back to the unreleased area, above that heading, with its lines
otherwise kept.

## What was run

Every run is hermetic and lowered in priority:
`nice -n 10 bwrap --dev-bind / / --unshare-net env -i PATH="$PATH" TMPDIR=<SCRATCH>/tmp.XXXXXX bash <suite>`.
That means no network, no HOME and no ambient credentials. One suite ran at a time, and each run waited until the
1-minute load was below 12 on the 16-core host. The exact runner is `run_suites.sh`, and the start, end, exit code
and load of every run are in `runs.tsv`. The worktree was clean at `1fb87408` throughout. The only other file
present was the untracked `mask_and_hash.sh` of this directory, which no suite reads.

| Suite | Command | Run 1 | Run 2 | Round-5 reviewer |
| --- | --- | --- | --- | --- |
| Release grammar | `bash tests/release/test_release_pre_grammar.sh` | 185/0 (`pre_grammar_1.txt`) | 185/0 (`pre_grammar_2.txt`) | 185/0 |
| Shared table and corpus | `bash tests/release/test_version_grammar_vectors.sh` | 78/0, V3b agrees on all 3106 ids (`vectors_1.txt`) | 78/0 (`vectors_2.txt`) | 78/0 |
| Carry gate meta-test | `bash scripts/gates/cm_release_tag_carry_mutation_test.sh` | 75 cases, all pass; gate mutants every-group-r3, owned-group-dropped and v-marker-kept killed (`carry_gate_1.txt`) | the same (`carry_gate_2.txt`) | 75/75 |
| Changelog | `bash tests/release/test_release_changelog.sh` | 66/0 (`changelog_1.txt`) | 66/0 (`changelog_2.txt`) | 66/0 |
| `constitution_version()` | `bash tests/release/test_constitution_version_tags.sh` | 9/0 (`constitution_version_1.txt`) | 9/0 (`constitution_version_2.txt`) | 9/0 |
| Release engine regression | `bash tests/release/test_release_all.sh` | 172/0 (`release_all_regression_1.txt`) | 172/0 (`release_all_regression_2.txt`) | 138/0 on the branch before the merge |

The release-engine count rose from 138 to 172 because of the merge. Main's own evidence for PR #68
(`docs/qa/con2022_retest_head_review_r4_2026_12_15/`) records 172/0 on main. The branch changed one existing case
in section 6 and added none, so the merged suite has main's 172 cases. The branch's version of the section-6 case
is the one that ran: its log line reads "without the carry the engine refuses its own next id v9.9.10 (exit 2, not
a version id)".

Every exit code was 0.

## Files

- **Run logs.** The `.txt` files are the raw outputs. Each ends with the `rc=` line the runner appended.
- **`runs.tsv`.** The run table: suite, run, start and end time (UTC), exit code and load at start.
- **`run_suites.sh`.** The runner that produced them.
- **How they got here.** `mask_and_hash.sh` copied every one of these files here. It masks the scratch root as
  `<SCRATCH>` and the login name as `<U>`. In this round nothing needed masking: no log contained either value.
- **`SHA256SUMS`.** Covers all of the files above, `mask_and_hash.sh` and this README.

## Honest boundary

- **What the review GO covers.** It covers the code of `895eb35d`. The merged tree also contains main's code, but
  this round did not review it. The merge of the engine and test files was checked mechanically
  (`git merge-file`), and the suites pass on the result. That shows the two sides work together on these suites,
  not that the merge is correct in every respect.
- **Mutant runner not re-run.** The reviewer mutants RM1, RM2 and RM3 survive the suites (findings F1-F3). They are
  recorded as owed, not fixed. The 39-mutant runner `tests/release/test_release_pre_grammar_mutants.sh` was not
  re-run in this round. Its only change since round 4 is a comment.
- **The carry gate is not on the host's real tags.** The meta-test's real-repository cases use fixture
  repositories. The gate run on the repository's real tags (18 `helixconstitution-` tags, PASS) is recorded in
  `docs/scripts/cm_release_tag_carry.md`, Last verified.
- **Id collision (X1 in the findings file).** On the merged tree, `CON-2022` names this branch's tracker row
  ("narrow the ambiguity refusals") and main's untracked `--record-retest-evidence` work. Which item keeps the id
  is not decided here.
- **Headers corrected afterwards.** After these runs, the evidence commit corrected the `Last modified` times of
  three documents. They had been written ahead of `1fb87408`'s real commit time. No suite reads those documents.
