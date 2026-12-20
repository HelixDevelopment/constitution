# Secret-scanner false-PASS cluster (v74): reproduction, class inventory, results

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-20 |
| Last modified | 2026-12-20T00:00:00Z |
| Status | active |
| Items | CON-585, CON-586, CON-589, CON-454, CON-455, CON-459 |
| Evidence class | gate-logic with the fake scanners (section 11.4.289); the real gitleaks binary was NOT available on this host and could not be obtained, so no live-class run exists (UNCONFIRMED) |

Scripts: `scripts/gitleaks/gitleaks_run_scan.sh` (S), `scripts/security/history_secret_scan.sh` (H).
Tests: `tests/security/test_scanner_cluster.sh` (117 cases), `tests/security/test_scanner_cluster_mutations.sh` (20 mutants).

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
| 1 | refs/replace/* | closed (CON-435) | closed (CON-425) | unchanged | existing, A8 |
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
| 13 | stale `findings.json` from an earlier run in the same second (evidence directory named by the second) | OPEN | n/a | removed before the scan | E2 (only when two runs share a second; not deterministic) |
| 14 | ref outside the scan (dangling or unreachable objects, `refs/stash` reflog, objects behind no ref) | not read | not read | out of scope, stated; the exact-match pass of H reads every blob | none |
| 15 | `.gitleaksignore`, `# gitleaks:allow` and config allowlists committed by the repository | tool semantics, not changed | same | accepted, documented | none |
| 16 | `--no-git` (history not read) | allowed, caller's choice | n/a | still allowed, in the accepted list; UNCONFIRMED whether the PASS line should say so | none |

## Results

| Run | Count |
| --- | --- |
| RED, test against main scripts (new fixtures) | 24 passed / 92 failed of 116 |
| GREEN, after the fix | 117 / 117 |
| Existing suites after the change | run_scan_replace 9/9, read_time_hiding 33/33, history_secret_scan 45/45, replace 17/17, shallow 7/7, ref_collision 9/9, caller_config 9/9, secret_scanner_fix_reverts 13/13 |
