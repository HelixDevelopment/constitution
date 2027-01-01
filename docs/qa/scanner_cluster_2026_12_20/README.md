# Secret-scanner false-PASS cluster (v74): reproduction, class inventory, results

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-20 |
| Last modified | 2026-12-20T20:00:00Z (round 2) |
| Status | active |
| Items | CON-585, CON-586, CON-589, CON-454, CON-455, CON-459 |
| Evidence class | gate-logic with the fake scanners (section 11.4.289); the real gitleaks binary was NOT available on this host and could not be obtained, so no live-class run exists (UNCONFIRMED) |

Scripts: `scripts/gitleaks/gitleaks_run_scan.sh` (S), `scripts/security/history_secret_scan.sh` (H).
Tests: `tests/security/test_scanner_cluster.sh` (183 cases, round 2), `tests/security/test_scanner_cluster_mutations.sh` (49 mutants M1-M28 and N1-N14 incl. reviewer survivors RM1=M23, RM6=M24, RM8b=N8, round 2).

## Reproduction records (section 11.4.292), on main 412aaf94 with the fake detect scanner (it runs the real `git log -p`)

| Item | Result | Evidence |
| --- | --- | --- |
| CON-585 | reproduced-host-fixture | a lightweight tag at a blob (and a tag at a tree) holding a canary: `git log -p --all` shows 0 hits, S printed `PASS ... 0 real leak(s)` (exit 0) |
| CON-586 | reproduced-host-fixture (for log options); NOT reproduced for white space and for scanner arguments | `--log-opts "--no-patch"` and `"--first-parent --max-count=1"` printed PASS with 0 leaks on a repository with a secret in history. White space: the fake splits like git, so the gitoleaks-vs-git split difference is UNCONFIRMED. `-- --exit-code 0` and `-- --baseline-path /dev/null` still gave FAIL because the fake ignores them; their effect on the real binary is UNCONFIRMED (documented gitleaks flags, not measured) |
| CON-454 | not-reproducible-with-evidence on main | evil-merge repository: `git log -p --all` 1 hit, with `-m` 3 hits; S on main: FAIL, 2 leaks. Control: S as of 55b225f1 (before CON-453, no `-m`): PASS, 0 leaks, the original false PASS. Already fixed by CON-453 (4989c322) |
| CON-455 | not-reproducible-with-evidence on main | repository with `.git/info/grafts` cutting the history: plain `git log` 0 hits; S on main: FAIL 1 leak; S as of 55b225f1: PASS 0 leaks. Already fixed by CON-453; `.git/shallow` likewise (test F3) |
| CON-589 | reproduced by reading | the self-check called gitleaks without `--config`, the real run with it; the fake now logs both calls (test D1-D6) |
| CON-459 | census, below | |

Command and output: `repro.sh` in the author scratch directory (not committed); the same shapes are cases A1-A5, C1, F1-F3 of the test.

## Class inventory: ways a scanner can report clean without covering all history

| # | Member | S before | H before | After | Test |
| --- | --- | --- | --- | --- | --- |
| 1 | refs/replace/* pointing at a commit | closed (CON-435) | closed (CON-425) | unchanged | existing, A8 |
| 2 | .git/info/grafts | closed (CON-453) | n/a (mirror has none; env scrubbed) | unchanged | F2, existing H6 |
| 3 | .git/shallow, real shallow clone | closed (CON-453) | closed (CON-437/453) | unchanged | F3, existing S15/H7 |
| 4 | diff attributes (-diff, binary) from any source | closed (CON-453) | closed | unchanged | existing S2-S9, H2-H4 |
| 5 | textconv drivers | closed (CON-453) | closed | unchanged | existing S4, H5 |
| 6 | merge-only secret (needs -m) | closed (CON-453) | closed | unchanged | F1, existing S12 |
| 7 | ref straight at a blob or a tree (lightweight, annotated, tag of tag, any namespace) | OPEN | OPEN | S: INCONCLUSIVE exit 3 listing ref names; H: wrapped in a commit, listed, counted, two control needles | A1-A5, B1-B5, B8-B9 |
| 8 | caller `--log-opts` that narrows revisions or suppresses the diff (`--no-patch`, `-s`, `--first-parent`, `--max-count`, `--since`, `--diff-filter`, `--author`, `--grep`, `-G`, `--skip`, ...) | OPEN | n/a (constant) | refused, exit 2 (single revision-selecting token only) | C1, C2, C3 |
| 9 | white space or control characters in `--log-opts` (git and gitleaks split differently) | OPEN | n/a | refused, exit 2 | C1.w |
| 10 | extra gitleaks arguments (`--exit-code`, `--baseline-path`, `--source`, `--config`, `--report-path`, `--max-target-megabytes`, `--gitleaks-ignore-path`, `--ignore-gitleaks-allow`, ...) | OPEN | n/a | allow-list: `--redact`, `--verbose`, `-v`, `--no-color`, `--no-git`; others exit 2 | C4, C5 |
| 11 | `GITLEAKS_CONFIG` / `GITLEAKS_CONFIG_TOML` inherited by the scanner; self-check with another configuration than the real run | OPEN | H passes no config, env not scrubbed (see UNCONFIRMED) | one explicit `--config` for every call, both variables removed from the environment, a missing GITLEAKS_CONFIG file exit 2 | D1-D6 |
| 12 | scanner exit code contradicting its report (exit 0 with findings), missing or unparseable report, exit 1 with no findings | OPEN (a missing report counted as 0) | closed (exit 6) | exit 1 / exit 2, never PASS | E1-E4 |
| 13 | stale `findings.json` from an earlier run in the same second (evidence directory named by the second) | OPEN | n/a | removed before the scan | K1 (deterministic: the fake pre-creates `findings.json` in the next ~20 evidence directories and writes none; expects exit 2), mutants of the stale-report guard |
| 14 | ref outside the scan (dangling or unreachable objects, `refs/stash` reflog, objects behind no ref) | not read | not read | out of scope, stated; the exact-match pass of H reads every blob | none |
| 15 | `.gitleaksignore`, `# gitleaks:allow` and config allowlists committed by the repository | tool semantics, not changed | same | accepted, documented | none |
| 16 | `--no-git` (history not read) | allowed, caller's choice | n/a | still allowed, but the PASS/FAIL line says `NO HISTORY READ`; whether it should be refused is an open operator decision (F10) | P3 |

## Results

| Run | Count |
| --- | --- |
| RED, test against main scripts (new fixtures) | 24 passed / 92 failed of 116 |
| GREEN, after the fix | 117 / 117 |
| Existing suites after the change | run_scan_replace 9/9, read_time_hiding 33/33, history_secret_scan 45/45, replace 17/17, shallow 7/7, ref_collision 9/9, caller_config 9/9, secret_scanner_fix_reverts 13/13 |
| 17 | `--log-opts` token that selects refs, a range or paths (`--`, branch names, `--branches`, `--tags`, `--remotes`, `--full-history`, `--glob=`, `HEAD`, `A..B`, `HEAD^!`, a tag) (F1, critical) | accepted: narrowed history, exit 0 | n/a | only `--all` is accepted (value ignored, default used); everything else exit 2; the PASS line states what was read | C1, C2, C2b, C2c, P1-P3, the log-opts mutants |
| 18 | ref (replace refs included) at a blob or a tree (F2) | replace refs skipped | replace refs skipped | S: INCONCLUSIVE exit 3; H: wrapped in a commit and scanned | A9, B10, R3 of test_gitleaks_run_scan_replace |
| 19 | secrets in commit messages and annotated-tag messages, tag chains (F3) | not read as such (real gitleaks behaviour UNCONFIRMED) | same | both scripts dump raw commit and tag objects (all headers) and scan them; needles `msgc`/`msgt`/header prove it; a miss is exit 3; tag chains over 1000 deep fail closed | G1-G9 |
| 20 | repo-local, user or system git config and environment that hides lines: `color.ui=always`, `color.diff`, `log.showRoot=false`, `i18n.logOutputEncoding`, `format.pretty`, `diff.noprefix`, `log.abbrevCommit`, `GIT_CONFIG_PARAMETERS`, `GIT_CONFIG_COUNT`, `GIT_DIFF_OPTS`, `GIT_EXTERNAL_DIFF`, `GIT_PAGER` (F4) | OPEN (measured: `log.showRoot=false` hides the root commit; `color.ui=always` hides every `+` line) | OPEN | round 3: S refuses (exit 3) any repository key outside the allow-list, H reads a config-free mirror; env scrubbed | H1-H9, L1-L2 |
| 21 | other `GITLEAKS_*` variables in S; `GITLEAKS_CONFIG` in H (F6) | `GITLEAKS_CONFIG*` only | not scrubbed | every `GITLEAKS_*` removed; explicit `--config` in both | D7, L1-L2 |

## Results (round 2)

| Run | Count |
| --- | --- |
| RED, round-2 test (183 cases) against the round-1 scripts (new fixtures) | 114 passed / 69 failed |
| GREEN, after the fix | 183 / 183 (scanner: fake) |
| Mutation suite | see the author report; every mutant must be killed, RM1/RM6/RM8b included |

Round 1 results (kept for history): RED 24/116, GREEN 117/117.

## UNCONFIRMED (not claimed)

- Real gitleaks 8.30.1 was not available: nothing here ran against it. Gate-logic with the fake scanners only (section 11.4.289).
- Whether real gitleaks scans commit and tag messages (the scripts scan them as plain text themselves).
- `gitleaks detect --no-git --source <dir>` on real 8.30.1 (used for the message scan) and its report on a clean run (`null` or no file would be exit 2 with the strict array check, F11): PROVISIONAL until a live run.
- Whether `--no-git` should be refused (F10): open operator decision.
