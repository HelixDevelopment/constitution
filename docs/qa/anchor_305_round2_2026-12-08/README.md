# §11.4.305 second structural round — review findings F1-F14 fixed: fork-pin justification, revert commits, a machine-read transition table, review-bound digests and whole-sentence excerpts

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09T00:50:00Z |
| Status | active — producer evidence, not an independent review |

## Table of contents

- [Context](#context)
- [Findings and how each was closed](#findings-and-how-each-was-closed)
- [RED and GREEN](#red-and-green)
- [Reviewer mutants adopted](#reviewer-mutants-adopted)
- [Gate runs](#gate-runs)
- [Pre-existing failures, not fixed here](#pre-existing-failures-not-fixed-here)
- [Post-commit runs](#post-commit-runs)
- [Honest boundary](#honest-boundary)

## Context

The independent review of the structural vehicle (`wt-anchor2`, branch `vehicle/anchor-upstream-fork-structural`,
tip `45550003`) returned NO-GO with findings F1 to F14 and the mutants M1-M10 and RM1-RM4. This folder is the
fixer's evidence for the second round on the same vehicle. It does not claim a GO (§11.4.240): the digests in
`scripts/gates/covenant_reviewed_digests.tsv` are recorded `producer:` only, and an independent review must
re-record them with a bound review file. The GREEN and gate runs were made on the worktree at `45550003` plus the
uncommitted round-2 changes; the RED runs and the base gate runs used copies, as stated where each is listed. All
runs had `TMPDIR` in the session scratch area and no network access.

## Findings and how each was closed

| Finding | Severity | Change | Evidence |
| --- | --- | --- | --- |
| F1 all-terminal pin stays on the fork | important | a fork pin is JUSTIFIED only while its pin set holds an open row or an `operator-retained-fork` row; an UNJUSTIFIED pin returns at once under clause (D)(6) | transition rules J1, P1 and the NO-SILENT invariant of the checker; mutant O16 |
| F2 carried `operator-replaced-dependency` row without exit | important | the old contradiction refusal is replaced by an integrity defect with a resolution (move the pin to a fork commit holding the revert); decision (3) is per dependency | rules in `upstream_fork_transitions.tsv`, invariant CARRIED-OUT; mutant O3 |
| F3 fix commits never leave the fork's `main` | important | a REVERT COMMIT is recorded on the row; carriage is computed from fix and revert commits; decision (4) needs a GREEN re-run | invariant CARRIED-OUT; mutants O2, O15 |
| F4 path model not faithful, RED hand-encoded | important | 59-rule table, each rule quoting the canonical words; the checker builds the machine only from the rules whose quotation is in the text | RED from the checker on the `45550003` text, GREEN here; RM1-RM4 and 22 own mutants killed |
| F5 digest role is a self-declared label | important | `independent-review:` must name a tracked review file and its sha256 holding `REVIEWED-DIGEST … GO`; `release_all.sh` step VALIDATE runs digest-locked gates with `CPE_REQUIRE_INDEPENDENT_DIGESTS=1`; static digest floor in the engine | digest test M9b, M9c, F1-F12, H1-H5 |
| F6 excerpt check overclaims | important | the compact line is rebuilt from the canonical sentences by one program and compared byte for byte; static excerpt floor in the engine | excerpt test M1-M8, M10, O1-O21 |
| F7 excerpt selection misleads | important | 18 selection rows: clause (B) in order, the (C)(1) exception, (C)(6), (I) and the Canonical-authority pointer | the printer rebuilds the carrier line; gate run `excerpt_print` |
| F8 row machine entry and exit rules | minor | clause (F) lists every legal state change, with entry and exit rules for `upstream-pr-open`, `upstream-merged` and `blocked-cla` | invariant PROGRESS; mutants O5, O6 |
| F9 deferral contracts | minor | OWED-GATE-209 to 212 rewritten to match the canonical gate paragraph and the TSV | `docs/owed_gate_implementations.md` |
| F10 §11.4.288 note fallback sentence | minor | the sentence states what a too-old base really does | Constitution.md note, digest row `note-288` |
| F11 trailer key | minor | the commit uses `Roadmap-Item: UNFILED - owed` | the commit message |
| F12 commit claims incomplete | minor | the CHANGELOG entry and this file list the pre-existing failures | [Pre-existing failures](#pre-existing-failures-not-fixed-here) |
| F13 CHANGELOG twin | minor | `CHANGELOG.html`/`.pdf` and `README.html`/`.pdf` regenerated with the sanctioned exporter (pandoc 3.11) | the commit diff |
| F14 `security-private` and `blocked-cla` edges | minor | a `security-private` row is written in that state, its exclusions row at the disclosure point; `blocked-cla` leaves when the operator signs | invariant PROGRESS; mutant O6 |

## RED and GREEN

| Instrument | RED (on `45550003`) | GREEN (here, three runs) |
| --- | --- | --- |
| `upstream_fork_transitions_check.py` | exit 1, 65 failures, 31 of 59 rules in force (`red_transitions_45550003.txt`) | exit 0 (`green_transitions_check.txt`) |
| `upstream_fork_transitions_mutation_test.sh` | — (T1 inside the test replays the RED above) | 29 passed, 0 failed, 0 skipped, exit 0 (`green_transitions_test_run_{1,2,3}.txt`) |
| `covenant_compact_excerpts_mutation_test.sh` | 7 pass, 23 fail, 2 skip on the `45550003` engine (`red_excerpt_test_on_45550003_engine.txt`) | 32 pass, 0 fail, 0 skip, exit 0 (`green_excerpt_test_run_{1,2,3}.txt`) |
| `covenant_reviewed_digests_mutation_test.sh` | 40 pass, 13 fail on the `45550003` engine (`red_digest_test_on_45550003_engine.txt`) | 57 pass, 0 fail, exit 0 (`green_digest_test_run_{1,2,3}.txt`) |
| `covenant_clause_assertions_mutation_test.sh` | the round-2 pack on the `45550003` text: C0 baseline FAILs with 64 pinned-literal violations; 24 cases as expected, 101 not (`red_clause_test_on_45550003_text.txt`) | 220 gate cases as expected, 67 of 67 rows covered, exit 0 (`green_clause_test_run_{1,2,3}.txt`) |

How the RED files were made. The transitions RED is the round-2 checker and table run against the canonical block
of `45550003`. The excerpt and digest REDs are the round-2 tests run against the `45550003` engine. The clause
RED is the round-2 clause pack and test run in a `git archive` copy of `45550003` with only the pack, the test,
the engine and `compact_excerpts.awk` replaced.

## Reviewer mutants adopted

- M1-M8 and M10 (excerpt step): `covenant_compact_excerpts_mutation_test.sh`, each FAILs the gate.
- M9b and M9c (forged role under the strict switch): `covenant_reviewed_digests_mutation_test.sh`, each BLIND (exit 2).
- RM1-RM4 (path model): `upstream_fork_transitions_mutation_test.sh`, each exit 1 with the named invariant.
- RM1-RM4 were written against the round-1 `pinset_model.py`, which is superseded; they are adopted in meaning
  (the same rule dropped from the new table), not byte for byte.

## Gate runs

`gate_runs.txt` holds the full output of every gate below, run once on the worktree after the test runs.

| Gate | Exit | Note |
| --- | --- | --- |
| `cm_covenant_114_305_propagation.sh` | 0 | 4 carriers; 67 pinned literals, 226 checks; 4 locked bodies, digests `producer:`-recorded; 4 carriers equal the line rebuilt from 18 runs |
| `cm_covenant_114_305_propagation_mutation_test.sh` | 0 | META PASS |
| `cm_covenant_114_288_propagation.sh`, `_302_`, `_304_` | 0 | carriers of the two notes and the neighbouring anchor |
| `cm_anchor_block_integrity.sh` | 0 | |
| `cm_gemini_md_lockstep.sh` | 0 | |
| `cm_pr_delivery_account_name_free.sh` | 0 | |
| `cm_constitution_index_fresh.sh` | 0 | |
| `covenant_propagation_wrappers_generate.sh --check` | 0 | |
| `progressive/generate_split.py --check` | 0 | |
| `upstream_fork_transitions_check.py` | 0 | 59 table rows, every invariant holds |
| `print_compact_excerpts.sh 11.4.305` compared with the four carriers | 0 | each carrier line equals the printed line (22371 characters) |
| `cm_canonical_mirror_body_lockstep.sh` | 1 | pre-existing, see below |
| `cm_gate_ledger_ratchet.sh` | 1 | pre-existing, see below |
| `cm_readme_doc_entrypoint_complete.sh` | 1 | pre-existing, see below |
| `cm_script_docs_ratchet.sh` | 1 | pre-existing, see below |
| `gen_scripts_docs_index.py --check` | 1 | pre-existing, see below |
| `run_full_suite.sh --verify-manifest` | 3 | pre-existing, see below |

## Pre-existing failures, not fixed here

`base_gate_runs_bdc162a4.txt` holds the same six gates run on a `git archive` copy of the merge-base `bdc162a4`
(files staged in a scratch git index; submodule gitlinks are absent from an archive). Each failure has the same
figures at the base and here, so none of them comes from this round (§11.4.302: each stays owed as its own item).

| Gate | `bdc162a4` | Here |
| --- | --- | --- |
| `cm_canonical_mirror_body_lockstep.sh` | §11.4.230 in `CLAUDE.md` diverged (canonical `dccf09b60c3e`, mirror `868eb8c84c4d`) | the same two hashes; the §11.4.230 blocks of `CLAUDE.md` and `Constitution.md` and `config/canonical_mirror_lockstep.tsv` are unchanged against the base |
| `cm_gate_ledger_ratchet.sh` | unimplemented 2 (`CM-AF-RELIABILITY-CHECK`, `CM-UNIVERSAL-MARKDOWN-EXPORT`), 11 names reported vanished, 12 fails | identical |
| `cm_readme_doc_entrypoint_complete.sh` | 59 orphans, baseline 18 | 59 orphans, none of them a file of this round |
| `cm_script_docs_ratchet.sh` | current 158, baseline 19 | current 158 |
| `gen_scripts_docs_index.py --check` | 212 unlinked of 1569 | 212 unlinked of 1579 (the new guides are linked) |
| `run_full_suite.sh --verify-manifest` | 5 problems: 4 census files without a manifest row, stale guide census block | the same 5 |

The governance twins of `Constitution`, `CLAUDE`, `AGENTS`, `GEMINI` and `QWEN` were stale before this round and
are not regenerated here.

All the runs above were made before the commit, with the new files of this round still untracked. The ledger
reads tracked files only; whether the readme entry-point check and the manifest census do is UNCONFIRMED, so they
were run again after the commit (next section).

## Post-commit runs

`post_commit_runs_e256d47c.txt`: one run of each step on commit `e256d47c`, with every file of this round tracked.
The header counts 1 changed path because the output file itself exists before `git status` runs; nothing else was
changed.

| Step | Exit | Result |
| --- | --- | --- |
| `compute_badges.sh --check` | 0 | the README badge row matches the computed row |
| `cm_covenant_114_305_propagation.sh` | 0 | as in the gate runs above |
| clause, excerpt, digest, transitions tests | 0 each | 220 cases (67 of 67 rows covered), 32, 57 and 29 cases |
| `cm_readme_doc_entrypoint_complete.sh` | 1 | 59 orphans, baseline 18; none of them a file of this round |
| `gen_scripts_docs_index.py --check` | 1 | 212 unlinked of 1579; none of them a guide of this round |
| `cm_script_docs_ratchet.sh` | 1 | current 158 |
| `run_full_suite.sh --verify-manifest` | 3 | the same 5 problems as at `bdc162a4` |
| `cm_gate_ledger_ratchet.sh` | 1 | unimplemented 2, 12 fails, as at `bdc162a4` |
| `require_independent_digests.sh` | 1 | refused: 4 of 4 §11.4.305 digests are `producer:`-recorded (intended until an independent review binds them) |

## Honest boundary

- The transitions RED has 28 TEXT failures (round-2 rules whose quotation is absent from the old text) and 37
  behavioural failures computed from the 31 rules that are in force there. It shows the old text lacks rules
  the new table needs; it does not encode rules that only the old text had.
- Not every RED failure is behavioural. In the excerpt RED, O6-O9, O13 and O20 fail because the old engine has
  no hook for the plant or pack edit; the decisive cases are M1-M8 and M10, which exit 0 on the old step (X0
  fails only because the old step prints no `COMPACT-EXCERPTS-MATCH-SELECTION` line).
  In the digest RED, F12 and H1-H5 fail because the seam script and the floor did not exist; the decisive cases
  are M9b, M9c, F1-F7 and F11, which exit 0 on the old engine.
- The table quotes the text, but which sentences count as a rule and how each is encoded is still the fixer's
  reading; the review must check the encoding.
- The excerpt check proves the compact line is a byte-exact rebuild of whole canonical sentences in canonical
  order; it does not prove the selection is a fair summary. Clause (G) and some (D)/(E) sentences are not in the
  compact line; they are pinned in the canonical text only. The compact block grew from about 12 KB to about 22 KB.
- The digest and excerpt floors are engine code; a producer who edits the engine can remove them (O13, O14, F12
  and P6 show that the floors are what kills the row-deletion mutants, not that the floors cannot be removed).
- A bound review file proves a review file names the digest; it proves nothing about who wrote it. On a single-uid
  host the separation achieved is `instance` at best (§11.4.240(F)).
- The release seam refuses while the §11.4.305 digests are `producer:`-recorded. This is intended.
- Landing still waits for the operator's id-allocator decision (DS-6).
