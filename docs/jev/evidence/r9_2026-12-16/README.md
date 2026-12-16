# Round 9 evidence (fixer, review round 4 of a fresh 5-round budget; round 5 is the last)

Code head under test: the last column of `runs.tsv` (`71b3c7c5`; every later commit changes only files under `docs/jev/evidence/`, checked with `git diff --stat 71b3c7c5 HEAD`). Local username redacted as `<U>`.
Evidence class: UNIT / GATE-LOGIC (§11.4.289(C)); the live suite was pointed at a nonexistent alias and SKIPPED (`skip=1`), so no real labeller was started.

## Review round 3 findings and what closed them

| Finding | What was done | Killed by (mutant -> case) |
|---|---|---|
| 6.1 three `mv -T` probe checks had no test failing without them | shims MT1e (rc 0, destination never created, source removed), MT1f (copies, keeps the source, rc 0), MT1g (onto the directory: rc 1 but leaves a copy inside it); each also asserts the refusal names `mv -T` | rvA -> MT1e only, rvB -> MT1f only, rvC -> MT1g only (`MT1_each_mutant_killed_by_its_own_shim.log`: each mutant fails only its own shim's three assertions) |
| 6.2 warnings had no golden-false | N8c (normal run: neither warning, no `warning:` at all, scratch dir gone), N8d (staged copies exist and ARE removed: no warning, none left behind, still exit 3), P1 (no prune warning) | rvL, rvL2, own `rv9-prune-warning-always` -> N8 / P1 |
| 6.3 N9 never reached `|| true` | N9b: bad row LAST, with a control that this host's jq exits non-zero for that file | rvP -> N9 (3 assertions) |
| 6.4 second INT/TERM during the EXIT wait only pinned as text | N6b: a TERM-ignoring labeller keeps the EXIT trap waiting its 3 s KILL grace; after the first TERM and the `stop` mark, a TERM and an INT are sent; asserts rc 143 and the scratch dir gone | rvR -> N6b (killed by the scratch-dir assertion; manual run: the call's group is still reaped under rvR, so that assertion is kept but is not what kills it) |
| 6.5 scheduler fails open silently on unreadable PSI / loadavg | `psi-unreadable` / `loadavg-unreadable` logged and printed (policy unchanged); T5u golden-true per input, golden-false for readable files, policy-unchanged assertion, 3 mutants; documented in troubleshooting.md and user-manual.md; policy question recorded as owed (`docs/findings/jev_scheduler_unreadable_psi_policy.md`, row P2) | T5u mutants (call removed, memory check removed, loadavg check removed) |
| 6.6 README evidence honesty | RED logs committed with a reproducible driver; r8 README corrected (see the section at its end) | - |
| 6.7 scheduler warning documented; mutant J | documented; T4b now captures stderr and stdout separately and a mutant J (warning to stdout) is killed | T4b mutant J (inline) |
| 6.8 trailer and P1 | `Roadmap-Item: UNFILED - owed ...`; P1 (§11.4.285 promotion) untouched, still owed | - |

## RED evidence (honest)

`red_driver.sh <scripts commit> <tests commit> <label> <test file> [cases]` builds a throw-away tree from `git archive` and runs only those cases.
- `RED_r9_schedule_unreadable_vs_round8_scripts.log`: the round-9 scheduler test against the round-8 scripts (`7cae8915`): T5u golden-true assertions FAIL (9 FAIL lines plus the 3 inline mutants whose target text does not exist there); `pass=59 fail=12`.
- `RED_r8_cases_vs_round7_scripts.log`: see the r8 README correction: `pass=19 fail=18`.
- NOT RED (a coverage-class, not a behaviour change, so the old scripts already pass them; their proof is the mutant that each kills): MT1e/f/g, N8c/N8d, P1 absence, N9b, N6b. Stated rather than hidden: the calibrator was not changed this round, only the scheduler.

## Results (pasted from `runs.tsv`; all rows rc 0, fail=0; 13 files twice, one at a time, nice 10, load below 25)

- adaptive shard 1: pass=185 (both runs); shard 2: pass=248 (both); shard 3: pass=235 (both)
- schedule 71, per_endpoint 15, calibration_math 42, gate_rows 9, samples 22, skeleton 12, contract 50, safety 25, pi_gate sample 23, live skip=1
- mutants in the three adaptive shards: 166 KILLED, 0 SURVIVED, in each of the two runs (`grep -c 'mutant .* KILLED'` over the shard logs; no `SURVIVED` or `FAIL` line in any log); the schedule suite adds its own inline mutants (T4b x2, T5u x3, T6d, T7 x5), all killed.

## Class table (round 9: a safety-relevant step whose failure is ignored, or whose absence-of-claim is untested)

| Member | Status |
|---|---|
| probe check "destination exists" / "source gone" / "nothing in the directory" | each has its own shim and mutant (MT1e/f/g) |
| EXIT trap `rm -rf` scratch warning; staged-copy warning; prune warning | present on failure (N8a/N8b), ABSENT on success (N8c/N8d/P1), mutants for the `||` -> `;` change |
| `jq ... || true` over the samples | bad row in the middle (N9) and LAST (N9b), mutant rvP |
| EXIT-trap shield against a second INT/TERM | behavioural N6b plus the text pin N6; mutants rvR and the round-8 sig-late/order mutants |
| scheduler `could not disable` warning | stderr-only asserted (T4b), mutant J killed |
| scheduler unreadable PSI / loadavg | visible now (T5u); the fail-open POLICY is an owed operator decision (P2), not changed |
| all earlier members (round 8 table) | unchanged |

## Residuals and mistakes, stated honestly

- N6b kills rvR through the scratch-dir assertion only; the "call's group reaped" assertion passes under rvR too (the KILL still happens), so it is not discriminating for that mutant.
- N6b's "control: still cleaning up" assertion is a timing control; it rests on the 3 s KILL grace and a 20 ms-scale reaction; it passed in every run here.
- The scheduler policy for unreadable inputs is NOT decided (P2). A host without PSI still calibrates, and with an unreadable memory PSI the hard memory ceiling cannot fire; this is now said in the log and on stdout, no more.
- P1 (pre-existing CRITICAL §11.4.285 promotion violation) stays recorded as owed and untouched.
- Mistakes in this round: my first N8d used the scratch-failing `rm` shim (it asserted no scratch warning while the shim forced one); fixed in the same working session before the commit. I first ran the mutant runner without `JEV_ADAPTIVE_CASES`, which also runs all unmutated cases (slower, not wrong).
- Roadmap-Item trailer stays `UNFILED - owed`; no Out-of-scope trailer is needed (only scripts/jev, tests/jev, docs/jev, docs/findings changed).

## Sanitisation note (round 10, review F6)

This README said the local username was redacted as `<U>`, but literal `/home/<username>/` paths remained in some committed logs (r8: 4 files, r9: 7 files). Round 10 replaced every occurrence of the username by `<U>` in them with `sed`, then regenerated this directory's `SHA256SUMS` (the recorded hashes of the changed files therefore differ from the ones committed earlier; every listed hash matches the file now: `sha256sum -c SHA256SUMS`). The content of the logs is otherwise unchanged. Whole-tree scan with control needles: see `docs/jev/evidence/r10_2026-12-16/README.md`.
