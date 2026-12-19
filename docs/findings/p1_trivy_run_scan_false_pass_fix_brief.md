# Fix brief — `scripts/trivy/trivy_run_scan.sh` can print PASS with zero findings read

**Revision:** 1
**Last modified:** 2026-12-19

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-19 |
| Last modified | 2026-12-19 |
| Status | draft |
| Status summary | FIX-ITEM BRIEF for a defect spotted in review round 1 of the HLBA-2 proposal (named P-1 there). Static reading only: trivy was not installed on the review host, so the path was never run. No tracker id is minted by this document: the item is to be filed through the §11.4.202 reporting directive (`BUG`), and until then the brief is held here as UNFILED - owed, not as a follow-up inside any proposal. |
| Issues | UNFILED - owed (§11.4.302(B): file at once; a tracker id is minted only by the engine) |
| Issues summary | Security-scanner false PASS (§11.4.201), so the minor-follow-up rule of the operator does not apply: it excludes security surfaces. |
| Fixed | — |
| Fixed summary | — |
| Continuation | File through §11.4.202; then reproduce live (§11.4.292); then fix test-first (§11.4.224). |

## Table of contents

- [Defect](#defect)
- [Evidence read](#evidence-read)
- [Required reproduction](#required-reproduction)
- [Required fix](#required-fix)
- [Required tests](#required-tests)
- [Out of scope](#out-of-scope)

## Defect

`scripts/trivy/trivy_run_scan.sh` derives its verdict from a count of findings it reads from `findings.json`, and the count starts at 0. Three paths leave it at 0 without any finding having been read, and the script then prints PASS (a false-null, §11.4.201(6)): an absent or empty `findings.json`; a `jq` failure turned into 0 by `|| echo 0`; a non-numeric count, where the numeric test is silenced and the verdict stays PASS. The only scan-error exit is a status greater than 1, so trivy exit status 1 is not treated as an error.

## Evidence read

Line numbers of `scripts/trivy/trivy_run_scan.sh` at the head of this branch (read 2026-12-19): 66 `if [ "${SCAN_RC}" -gt 1 ]` (the only error exit); 72 `TOTAL=0`; 73 `if [ -s "${EVID}/findings.json" ]` (an empty or absent file skips the count); 75 `jq ... || echo 0`; 77 the `grep -c ... || echo 0` fallback; 100 `VERDICT_RC=0`; 101 `[ "${TOTAL}" -gt 0 ] 2>/dev/null && VERDICT_RC=1`. Not run.

## Required reproduction

Live, through the real invocation path (§11.4.289, §11.4.292, §11.4.199): run the wrapper with a trivy that yields (1) no `findings.json`, (2) an empty one, (3) a non-JSON one, (4) a valid report with no `Results` key, (5) a valid report with one vulnerability. Record the verdict and exit status of each. Expected today, from the reading above: (1) to (3) print PASS. Case (4) is a legitimate clean report and must stay clean only after the control-needle proof below.

## Required fix

Cases (1) to (3) are BLIND: a non-zero exit with a named reason, never PASS. Valid output is accepted only if it parses and carries the report's schema marker; zero findings are clean only when a control needle (a fixture report with one known vulnerability) is seen by the same parser in the same run (§11.4.273). A trivy exit status that is neither 0 nor a documented findings status is an error, not a clean run. The verdict is derived from parsed findings, never from the exit status alone.

## Required tests

Test-first (§11.4.224): a RED test per case above that fails on the current script; a control-needled test that a known finding yields FAIL; a paired §1.1 mutation that restores `|| echo 0`. The scanner-exit-status rule proposed for §11.4.184(I) is in `scanner_exit_parsing_proposal.md`; this fix does not depend on it landing.

## Out of scope

Changing the Trivy database or offline handling; any other scanner wrapper (gitleaks, ZAP, HawkScan, SonarQube) — each needs its own reading and item if affected.
