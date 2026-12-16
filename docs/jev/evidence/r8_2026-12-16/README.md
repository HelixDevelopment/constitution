# Round 8 evidence (fixer, review round 3 of a fresh 5-round budget; a STRUCTURAL round)

Code head under test: see `runs.tsv` (last column; the code commit). Local username redacted as `<U>`.

## What this round did

Round-2 review findings N1, N2, N3, N6, N7 (and optional S5, N4, N5) were closed, and, because this is a structural round, the whole class
"a safety-relevant step whose failure is ignored, or whose absence-of-claim is untested" was enumerated over
`scripts/jev/jev-calibrate.sh` and `scripts/jev/jev-calibrate-schedule.sh` (every `;`, `|| true`, `2>/dev/null`, `|| :` and unchecked
write, rename, kill, signal, trap step), with control needles: each fix has a RED run against the round-7 scripts (`RED_*`), and each
member that was fixed has a mutant that restores the old behaviour and must be killed.

## Class enumeration (member, status)

| # | Member | Status |
|---|--------|--------|
| 1 | call leader `printf > pg.tmp && mv pg.tmp pg; exec` (rename fails) | FIXED: `{ ...; } \|\| exit 126; exec`; case N1; mutants rv8-leader-no-fail-closed, rv8-leader-fails-with-0 |
| 2 | same step, the WRITE fails (not the rename) | FIXED by the same line; case N1b (a directory at pg.tmp); mutant rv8-leader-write-unchecked |
| 3 | `commit_staged` failure branch restored the INT/TERM handler before the line was printed | FIXED (handlers stay deferring; every caller exits 3 next); case N3 pins the observable result; the one-statement window itself is a residual, below |
| 4 | `_jev_on_exit` ignored INT/TERM only after two other statements | FIXED (first action after `local rc=$?`); case N6 is a STRUCTURAL (grep-class) pin, not behavioural |
| 5 | probe test kills `kill -0 "$rp"` had no pid > 1 guard | FIXED (`_pr_alive`); an equivalent mutant (rp is never <= 1), no test |
| 6 | the commit's `mv -fT` was only discovered at the commit, after every call was paid for | FIXED: startup probe (rc 2 before any call), refuses an mv without -T, one that ignores -T, one that "succeeds" onto a directory, one that eats the source; cases MT1, MT1b-d; 3 mutants |
| 7 | EXIT trap `rm -rf "$TMPD"` failure ignored | FIXED (warning, verdict unchanged); case N8a; mutant rv8-scratch-rm-silent |
| 8 | EXIT trap `rm -f` of staged copies failure ignored | FIXED (warning); case N8b; mutant rv8-staged-rm-silent |
| 9 | schedule `--uninstall --apply`: `sctl disable --now \|\| true` then "removed:" | FIXED (warning naming the command; exit status unchanged on purpose: disable fails harmlessly for a never-loaded unit); test T4b with a local mutant |
| 10 | `jq -Rr ... \|\| true` over the samples (a row jq cannot process) | SCOPED, PINNED: measured, jq reports the row and continues; the row lands in SKIPPED, the rest are calibrated; case N9. A jq that DIES mid-stream is a residual (rows land in SKIPPED, no separate message) |
| 11 | `reap_group`: `rm -f "$pgf"` result, `kill -TERM ... \|\| return 0`, `kill -KILL \|\| true` | SCOPED OUT: ESRCH means the group is already empty; the pid file lives in the run's own mktemp dir (cannot fail short of a filesystem error); a failed rm would at worst signal an id twice |
| 12 | `chmod 600` of the run lock `\|\| true` | SCOPED OUT: the lock file holds nothing; the state dir's permissions govern who can open it |
| 13 | `stat -c %a` for `keep` mode `\|\| true` | SCOPED OUT: the staged copy comes from mktemp (0600), so a failed stat can only leave the file tighter, never looser |
| 14 | `kill -KILL` of in-flight workers in the exit trap `2>/dev/null`; `kill -TERM "$dp" \|\| true` | SCOPED OUT: ESRCH (already gone); every one is by single pid > 1 (never a group) and bounded by its own deadline |
| 15 | `... \|\| true` fallbacks that only choose a default (`prev_p90`, `LABELLER_JSON`, `MY_PGID` via ps, `_envfile_alias`, latency percentiles, `grep -c`) | SCOPED OUT: each is followed by its own validation or by a declared honest default; MY_PGID is validated on the next statement |
| 16 | schedule `host_busy` / hard-memory check: an UNREADABLE PSI or loadavg file counts as "not busy" (fails open) | OWED DECISION, NOT CHANGED: a host without PSI would otherwise never calibrate; §11.4.201(4) points the other way for the hard memory ceiling. Not pinned by a test in either direction. Left for the operator |
| 17 | schedule `skips_get` falls back to 0 on an unreadable state file | SCOPED OUT: a corrupt counter self-heals at the next write; the starvation bound restarts, it does not become unbounded |
| 18 | `rmw_pause` (test seam) | SCOPED OUT: JEV_TEST only |

## Residuals recorded honestly (mutants NOT adopted)

- Reviewer mutant rv2 (`_JEV_COMMITTED=1` at the top of `commit_staged`) and the own mutant "restore the handler and set the flag before the COMMIT INCOMPLETE line": both differ from the code only for a signal that lands inside a window of one or two builtin statements (before the deferring trap is installed, or between the line and `exit 3`). No test hook can place a signal there deterministically (a signal from another process races the exit), so they stay unkilled by design and are NOT in the mutant table. The observable result of the path is pinned by case N3.
- N6 is a structural pin: the window it closes (a signal between the EXIT trap's entry and its first statement) cannot be hit by a test.
- N7: the `-gt 1` guard in `_pr_alive` has no behavioural test (rp is always a real pid > 1), so a mutant that weakens it is equivalent.
- The "test-seam notice" and "cap_reader_probe signal wait" comment nits of round 1 were taken from the task text only (I did not have the round-1 review text); the probe comment now states the signal behaviour; no test-seam notice was added.
- P1 (the pre-existing §11.4.285 promotion violation) stays recorded as OWED and was not touched.

## Mistakes and deviations, stated honestly

- The round-7 live log (`docs/jev/evidence/r7_2026-12-16/run1_test_jev_calibrate_live.log`) shows the live suite attempted a REAL `claude` alias call (it answered "Failed to authenticate"). That was a mistake of round 7 and is recorded here. This round the live suite was run with `JEV_LIVE_ALIAS=r8-nonexistent-alias`, which skips on the recorded precondition `alias_config_dir_absent` before any call (see `run*_test_jev_calibrate_live.log`).
- First mutant run of this round (a development run, not evidence) had 4 survivors that were defects of MY mutants: `rv8-leader-write-unchecked` (equivalent for the rename-failure shim; fixed by adding case N1b), two overlapping mv-probe mutants (fixed by adding the shims MT1c and MT1d, so each guard is needed alone), and `rv8-incomplete-restores-handler` (unreachable deterministically, removed from the table, recorded above).
- N5 trailers: the Roadmap-Item trailer stays `UNFILED - owed` (no hand-minted ids until the allocator lands). No `Out-of-scope:` trailer was used: no path in this change is outside the issue's context (docs are in scope), so none of the closed-list reasons truly fits.

## Results (pasted from the run records)

First full run, 2 rounds x 13 files at 3347c05f: `runs_first_at_3347c05f.tsv`. All files rc 0 except adaptive shard 1 (pass=183 fail=2) and shard 3 (pass=197 fail=1), identically in both rounds. Cause: test-side mutant targets (mv-no-T hit my new probe line first; stage-no-cleanup and probe-no-stop-check named text my edits rewrote). Fixed in 556dc9a0 (test-only).

Final run, adaptive suite in 3 shards, twice, at 556dc9a0 (`runs_final.tsv`): every row rc 0, fail=0, no SURVIVED line in any `final_run*.log`:
- adaptive shard1: pass=185 (both rounds); shard2: pass=246; shard3: pass=198.
The other 10 test files were run twice at 3347c05f only (all rc 0, fail=0; live suite skip=1 with the nonexistent alias); 556dc9a0 changes only the adaptive test file.

## Correction added in round 9 (review round 3, finding 6.6)

The sentence above that each fix "has a RED run against the round-7 scripts (`RED_*`)" pointed at files that do not exist in this directory (no `RED_*` file was committed in round 8). The RED runs were produced in round 9, reproducibly, by `../r9_2026-12-16/red_driver.sh` and are in `../r9_2026-12-16/RED_r8_cases_vs_round7_scripts.log` (round-8 cases against the round-7 scripts, `28a9408c`): N1, N1b, MT1, MT1b-MT1d, N8a, N8b and N6 are RED; N3 and N9 are NOT RED (their assertions pass on the round-7 scripts: N3 pins an observable result of a path whose window cannot be hit, and N9 pins a behaviour that was already right). Round-2 finding N2 has no case of its own. Also: the N9 row says jq "reports the row and continues"; measured with jq 1.8.1, the exit status reflects only the LAST input row, so the `|| true` is exercised only by a bad row LAST (round 9, case N9b); with the bad row in the middle jq exits 0.

## Sanitisation note (round 10, review F6)

This README said the local username was redacted as `<U>`, but literal `/home/<username>/` paths remained in some committed logs (r8: 4 files, r9: 7 files). Round 10 replaced every occurrence of the username by `<U>` in them with `sed`, then regenerated this directory's `SHA256SUMS` (the recorded hashes of the changed files therefore differ from the ones committed earlier; every listed hash matches the file now: `sha256sum -c SHA256SUMS`). The content of the logs is otherwise unchanged. Whole-tree scan with control needles: see `docs/jev/evidence/r10_2026-12-16/README.md`.
