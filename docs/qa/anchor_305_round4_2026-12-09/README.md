# §11.4.305 fourth structural round — round-3 findings R3-1 to R3-6: sentence-level rule binding, the digest seam in both tag scripts, and complete excerpts

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09T12:00:00Z |
| Status | active |

Vehicle `anchor2` (`/mnt/DATA7TB/claude-tmp/wt-anchor2`), base `1674ec54`. Producer: the round-4 fixer subagent
(Claude Opus 5.5). This folder is producer evidence; it is not a review and carries no verdict.

## Findings and what was done

| Finding | Change | Proof |
| --- | --- | --- |
| R3-1 | `upstream_fork_transitions_check.py` gained SENTENCES, SENTENCE-CLASS and ANCHORED; the table gained 113 `sentence` rows (20 `modelled`), 174 rows in all | reviewer mutants N1, N2b, N3, N4, N5, N6b, N8 adopted verbatim, each exit 1 SENTENCES; O27 to O33 |
| R3-2 | `test_release_all.sh` installs a no-op seam in `mkfix`; FS1 (seam missing) and FS2 (seam exits 1) added, both: no tag | RED 115 pass / 15 fail before; see the runs |
| R3-3 | IC1 to IC4 run the two lines of `release_all.sh` that derive `IS_CONSTITUTION`; ICM1 is the reviewer's RN11 verbatim | RED with RN11 planted: IC1, IC2, IC4 fail |
| R3-4 | not re-minted (see below) | — |
| R3-5 | the clause (D) excerpt is one run from its heading through (6); run 11 now starts at "Every decision also records"; 16 runs instead of 18; compact digest re-recorded `producer:` | `covenant_compact_excerpts_mutation_test.sh` (M3, M5 renumbered, same meaning) |
| R3-6 | `tag_and_release.sh` and `release_tag.sh` run the seam before tagging; netgate pin regenerated after `pin-diff` (net +1 `git` through `rc_net`, +1 allow-listed `bash`); `channels.tsv` +2 rows; `channel_census.py` ALLOW_EXEC +1 | C60 to C64; `test_release_tag_digest_seam.sh` T1 to T5, M1, M2 |

## RED evidence

| File | What it shows |
| --- | --- |
| `red_transitions_round3_checker.txt` | the round-4 paired test against the round-3 checker and table: every N mutant exit 0; 35 passed, 14 failed, 1 skipped |
| `red_release_all_mkfix_round3.txt` | `test_release_all.sh` before the `mkfix` seam: 115 pass, 15 fail |
| `red_is_constitution_rn11.txt` | the digest test with RN11 planted in `release_all.sh` (restored after, sha256 checked): 68 pass, 4 fail (IC1, IC2, IC4; ICM1's plant cannot apply to an already-mutated file) |
| `red_release_tag_seam_round3.txt` | `test_release_tag_digest_seam.sh` against the round-3 `release_tag.sh`: 0 pass, 7 fail |
| `red_tag_and_release_seam_round3.txt` | `test_tag_and_release.sh` against the round-3 `tag_and_release.sh`: pass=473 fail=66, rc 1. The seam cases fail as expected (C60 1, C61 1, C62 3, C63 3, C64 2: the old script tags with no seam). The other 56 failures (C17 to C23, C32, C44, C46, C48, C50, C56) come from running a copy outside the repository tree, where its sibling helpers are not found (exit 2); they are an artefact of the RED method, not of the seam, and are not claimed as RED for this fix. The file's header line predicted a C53 failure; C53 did not fail (cause UNCONFIRMED) |
| `transitions_on_45550003_text.txt`, `transitions_on_48a65047_text.txt` | the round-4 checker on older texts |

## Three runs

`runs/summary.txt` lists every suite three times with rc and the sha256 of its output after replacing temp paths
with `<TMP>`. See it for the counts.

## R3-4: item-id collisions (not re-minted; operator decision owed, §11.4.66)

Measured on the remote-tracking ref `github/main` = `247e567b` as last fetched (no fetch in this round; the ref may be
stale). The vehicle base `1674ec54` is already an ancestor of `github/main`.

- At `247e567b`, CON-679, CON-680, CON-681 and CON-682 carry this vehicle's titles (they reached `main` through
  the merge of this vehicle). The highest CON id there is CON-2019.
- At `23bd2059` (the tp-register vehicle, 2026-12-08) the same numbers name other items: CON-679 (pi-multi-account
  Kimi base URL), CON-680 (pi-multi-account rejectDuplicateLogin), CON-681 (lumen stdio exits 1), CON-682
  (lumen-pi-extension spawns `lumen diff`), CON-691 (script-docs ratchet). Its round 3 (`63ee41f7`, "collision-free
  item ids") holds CON-2012 for its own landing item.
- The dispatch brief said CON-679, CON-680 and CON-682 are used on main, CON-681 is free and the highest seen is
  CON-691. That does not match `247e567b`; it may describe another ref. UNCONFIRMED which ref the brief measured, and
  UNCONFIRMED whether the tp-register items of `23bd2059` survive under new ids.

## Not claimed (§11.4.6)

- The canonical gate paragraph of §11.4.305 (outside the binding scope) still says the checker does not see a change
  to text no row quotes; since round 4 it sees every sentence of the scope. Constitution.md was not changed in this
  round; the wording is owed to the next text change.
- `unmodelled` is a recorded judgement that a sentence carries no rule, not a proof; a co-edit of text and table
  stays review territory.
- `test_release_all.sh` keeps one failure, "no prompt was shown even with a terminal", which the reviewer's base run
  shows too.
- The compact block grew from 23,217 to 27,060 bytes per carrier (CON-682 budget question).
- Every digest is `producer:` only; no independent review exists for this text.
- CHANGELOG `.html`/`.pdf` twins were not regenerated in this round.

## Three-run result (runs/summary.txt)

Every suite ran three times. Nine suites gave byte-identical normalised output in all three runs. Their counts were:

- checker: 174 rows, rc 0.
- transitions: 50/0.
- compact: 32/0.
- clause assertions: PASS.
- digests: 72/0.
- propagation 305: PASS.
- digest seam: 7/0.
- census: 100/0.
- release_all: PASS=135 FAIL=1, rc 1. The single failure is the pre-existing "no prompt was shown even with a terminal" case.

`test_tag_and_release.sh` gave pass=539 fail=0, rc 0, in all three runs. Its output sha256 differs between runs. The only differences are:

- the measured elapsed seconds of C35;
- stderr lines that name /proc paths of processes that had already exited.

Its PASS/FAIL lines are not otherwise compared here.
