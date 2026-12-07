# CON-411 — full-suite manifest carries every sonarqube registry-login test (closure evidence, 2026-12-06)

| Field | Value |
| --- | --- |
| Item | CON-411 (`Bug`, `Fixed (→ Fixed.md)`) |
| Verification head | `549451ce962ef8ceb549de2330d68f487d58cc96` (2026-12-06T10:10Z) |
| Verdict | ALREADY FIXED — re-verified LIVE with the item's own command and the gate it added |
| Evidence class | gate-logic + host behaviour (§11.4.289) |

## The defect (stored root cause)

On main `bd0036bd`, `scripts/run_full_suite.sh --verify-manifest` ended
`RESULT: MANIFEST-MISMATCH (3 problems; nothing was run)`: three sonarqube registry-login test
files had been committed (`ff539dc8`) with no manifest row.

## What this pack proves

1. `run_full_suite_verify_manifest.txt` — LIVE, the item's own command:
   `bash scripts/run_full_suite.sh --verify-manifest` → `RESULT: MANIFEST-OK`, exit 0,
   `census: … total=1266`.
2. `manifest_rows.txt` — the three rows are present (`config/full_suite_manifest.tsv` lines
   806-808): `test_registry_login.sh` (entry/default), `test_registry_login_mutation_test.sh`
   (entry/heavy), `test_registry_login_wiring.sh` (entry/default). The three files exist under
   `scripts/sonarqube/tests/`, so the rows are not dangling.
3. `gate_cm_full_suite_manifest_complete.txt` — the gate the item added,
   `scripts/gates/cm_full_suite_manifest_complete.sh` → `PASS` on `549451ce`, with its control
   needle seen (`missing row, stale row, unaccepted excluded set, stale guide block, duplicated
   row`) and `1266 census file(s)`. It judges a clean export of HEAD, with the ambient git
   variables cleared, so a working tree cannot colour the verdict.
4. `gate_mutation_test.txt` — the paired §1.1 mutation test
   `scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh` → `passed=68 failed=0`,
   `MUTATION PAIR VALID`: every mutated manifest really makes the gate FAIL or go BLIND, and the
   false-positive carriers (caller attributes file, ignore file, fsmonitor, `FULL_SUITE_TMPDIR`,
   linked worktree) leave it green.

## Where the gate binds (§11.4.205 — a seam, not prose)

`scripts/post_update_hook.sh` STEP 5b lists `cm_full_suite_manifest_complete.sh` (line 1334) with
its token `CM-FULL-SUITE-MANIFEST-COMPLETE` (line 1350), so the check runs on **every constitution
pull**, changed files or not — the seam that would have caught this class before the commit.

## Limits (§11.4.6)

- The gate judges HEAD's clean export, so uncommitted work is reported as a NOTE and not judged
  (stated by the gate itself); committing is the seam that brings a file under judgement.
- The manifest census is a manifest↔census comparison, not a proof that the registry-login tests
  pass; their own run status is their own evidence.
