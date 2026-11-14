# Loop-convergence rule of the PE-1/PE-5 + G1 guard change: decision record

| Field | Value |
|---|---|
| Date | 2026-11-14 |
| Status | PROVISIONAL (independent review owed, §11.4.142 / §11.4.209) |
| Roadmap item | CON-PENDING-pe-g1-r3 |
| Guard file sha256 (measured) | 4ed97bba4d82c2737480af56f13e88ecaad0f0ef8b22a07d0eaa15df042399b1 |
| Model / effort | Opus 5.5 subagent; effort UNKNOWN on this dispatch path |

## Question

The PE-1/PE-5 work (alternative states per conditional path, function bodies adopted at the call) made
the guard follow a loop until its state stops changing. With that rule, eight checks of
`test_guard_bypasses.py` failed: five CPU-time checks, three I1 determinism checks, and two negative
controls (one of them later shown to be an I1-class file, see below). The question was whether to keep
the rule, narrow it, or keep the pre-PE rule.

## Options measured

The census runs the guard over every tracked file of this repository that it treats as a script
(1322 files), as a Write payload with the allow marker, so only class P and class X block. Each run
includes two control needles: a protected-path delete that must block as class P, and a plain script
that must pass. Both needles behaved as expected in all three runs (`census/census_*.tsv`, rows
`__needle_pos__` = 2 P, `__needle_neg__` = 0).

| Option | Guard | Real files blocked | Of which class P | Census CPU (user) |
|---|---|---|---|---|
| (a) current rule, before PE-1/PE-5 | branch head 241b5d2f | 4 | 1 | 3m42s |
| (c) PE-1/PE-5 + G1, loop rule unchanged | `guard_pre_narrow` | 155 | 1 | 8m30s |
| (b) PE-1/PE-5 + G1, loop rule narrowed (this commit) | this commit | 105 | 1 | 8m35s |

Option (a) is not a real option: it keeps the silent allows that `test_guard_pe_g1.py` reproduces
(146 checks, all PASS on (b); they were not run against (a) or (c) in this session). Between (b) and (c), (b) allows 51 files that (c) blocks
and blocks one file (c) allows (below). No file changed from class P, and no file blocked by (a) is
allowed by (b).

Block reasons under (b): 71 "a loop changes the state on every pass", 30 "more alternative paths than
the guard follows (64)", 1 strict merged read (see Known gaps), and 3 other reasons (one class P, two unparsable texts) that (a) also reports. All are class X, which the
operator ruled acceptable for state overflow (2026-11-13: fail closed, blocking real scripts on
Write/Edit is acceptable).

## Decision

Option (b). It keeps every PE-1/PE-5 and G1 fix, blocks 50 fewer real scripts than (c), and every
mutant of the narrowing that was tried makes at least one test fail.

## What the narrowing does

1. Relevance. A variable keeps its separate per-path values only when the guard's verdict can depend
   on it: it reaches a delete target, a `cd`, a shell, an interpreter, a function that uses it, or
   another relevant variable through an assignment. A name that occurs only inside an unmodelled
   `$( )` body does not make the assigned variable relevant, because that output is unknown to the
   guard anyway. Filter pipelines (`tr`, `grep`, `sed s///` without `e`/`w`, ...) and commands that
   never read standard input count as data readers. The narrowing is switched off as a whole when the
   text defines aliases, changes `PATH`, enables POSIX mode, or uses another construct that can change
   what a command word means.
2. Strict read. A statement that reads a merged value where the reading counts is class X. This is a
   second layer: it catches the case where relevance judged a variable unused but a statement still
   reads it.
3. Loop invariant. When the second pass still produces new states, the guard builds the product of all
   values it saw (an unset variable is a value), runs one more pass from it, and accepts the loop only
   if that pass produces no state outside the product. Otherwise it fails closed as before.

## Evidence (all in this directory)

- `suites/test_guard_loop_narrowing.py.txt`: unit stage 63 pass, system stage 106 pass, 0 fail.
- `suites/test_guard_pe_g1.py.txt`: 146 pass, 0 fail.
- `suites/test_guard_bypasses.py.txt`: 2429 pass, 0 fail.
- `suites/shell.txt`: shell suite 65 pass, bypass suite 2429 pass, case-alternation suite 628 pass.
- `suites/before_perf_fix_bypasses.txt`: the run before the perf fixes (9 failures), kept for the record.
- `mutants/mutants_final.txt`: eight mutants, all killed (M1, M2, M6, M7, M8 by the unit stage; M3,
  M4, M5 by the system stage). M3 (strict read always off) survived until the real-file case
  `label-sync-prompt.sh` was added; that case is now in the suite.
- `census/`: the three census runs above.

## Test expectation changes (stated, not hidden)

- I1 determinism: `migrate.sh`, `baseline_replay.sh` and `post_update_hook.sh` now block as class X in
  the full analysis (measured CPU 1.1 to 1.6 s each, against a 25 s clock). With the clock forced to 0
  the degraded check decides instead (`migrate.sh` and `post_update_hook.sh` allowed, `baseline_replay.sh`
  blocked). The test now pins both outcomes and requires three identical runs of each. The two settings
  differ by design: a state overflow is class X, a budget run-out goes to the degraded check, where the
  line-1 marker can allow class U. A host that could not finish the analysis within 25 s would get the
  degraded verdict; at a measured 1.6 s this needs a slowdown above 15x.
- R4: `multitrack_alias_orchestrator.sh` was a negative control. A growing accumulator handed to
  `set --` is relevant, so its states exceed 64 and it now blocks as class X. It is kept as a pinned
  case. `compute_badges.sh` passes again (rc 0).
- Loop-narrowing rows "outer read kept by the assignment edge" and "names beside a modelled body" were
  rewritten: the first versions concatenated an unmodelled `$(true)`, which every guard version reports
  as class V (allowed by the marker), so they did not test what their labels said.

## Performance fixes

- Statement-level caches (`clean_segment`, `_balanced_subst_cached`, `_words_of_cached`) now hold up to
  65536 entries. The liveness pre-pass reads every statement before the walk reads it again, so a
  512-entry cache was evicted between the two reads: a 60000-line script went from 13.2 s to 9.9 s CPU.
- A statement longer than 65536 characters is not split into words for the liveness facts. It is
  treated as unknown (strict, may run any function, no assignments recorded), which keeps more states
  apart, never fewer. 200 KB of `$(` went from 8.0 s to 5.7 s CPU.
- Remaining cost: the 60000-line case is still about 1.8x the branch head (head 5.6 s). It passes its
  limits (12 s and 14 s), but the margin is smaller than before PE-1/PE-5.

## Known gaps

- `scripts/label-sync/hooks/label-sync-prompt.sh` is blocked by (b) and allowed by (c): relevance
  judges `branch` unused and the strict read of `u+=(--branch "$branch")` then fails closed. The cause
  of the disagreement between the two layers is UNCONFIRMED; a small reconstruction did not reproduce
  it. It fails closed, so it is a precision gap, not an allow.
- 105 real scripts still block as class X on Write/Edit under (b). They are not reduced further here.
- "Degraded-path PE-1/PE-5 structural work" from the task brief: NOT DONE. The degraded check
  (`fallback_scan`) was not changed in this commit, and no specific defect in it was identified.
- The loop invariant can only accept loops whose value product stays within 64 states.
- This record and the change still need the independent review.
