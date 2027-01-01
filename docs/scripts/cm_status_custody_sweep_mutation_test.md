# cm_status_custody_sweep_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 8 |
| Created | 2026-12-06 |
| Last modified | 2027-01-01T23:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
  - [Exit codes](#exit-codes)
- [Related scripts](#related-scripts)

## Overview

The **§1.1 paired mutation** for `CM-STATUS-CUSTODY-SWEEP`. §1.1 forbids a gate
without a paired mutation: a gate that cannot be made to FAIL is not evidence of
anything, so this test exists to prove the sweep gate is load-bearing rather
than decorative.

Revision 2 fixes a vacuity defect: revision 1 wrote mutant gate copies into a
temp directory where the gate's `ROOT` resolved outside the repo, so every run was
BLIND (rc 2, no `VERDICT: PASS`) and its "kill" checks passed for free; its first
mutation's `sed` matched nothing and produced a byte-identical copy. Now every
mutant runs the **real gate** on a sandbox copy of the tree it reads
(`--root`/`--config` point into the sandbox) and is asserted to change bytes and to
apply exactly once. A BLIND run of a mutant is an instrument failure, never a kill.

Revision 3 (follow-up to review of revision 2) makes the sandbox faithful and the
cases robust to legitimate data states:

- **Faithful sandbox.** `git clone --shared --no-checkout` of the repository at the
  real tree's HEAD (so `git show HEAD:…` and commit proofs work as on the real tree),
  then every real ref is fetched into `refs/real/*` (retried on a count mismatch, see revision 5) (a clone carries no
  `refs/remotes/*`, and the engine's containment test is "some ref contains the
  commit", so a commit reachable only from a remote-tracking ref would otherwise be
  judged unreachable; the unit FAILs when the ref count differs; measured cost about
  0.2 s for 310 refs), overlaid with the real tree's working-tree files, including
  every `evidence_closures` evidence and subject file. An evidence-only closure or
  an uncommitted ratchet widening therefore gives the sandbox the same result as
  the real tree. Without git the sandbox has no history and a `NOTE` says so.
- **Exit codes asserted.** The control requires the sandbox exit code to equal the
  real tree's and each exit code to agree with its verdict (PASS 0, FAIL 1); D1
  requires exit 1. An engine that exits 0 while printing `VERDICT: FAIL` is caught.
- **Legitimate data states.** D1 SKIPs (with a reason) when the ratchet has no data
  rows or there is no non-exited incomplete item; expected counts exclude ids in
  `config/custody_ratchet_exited.tsv` (reported `EXITED-RE-ENTRY`, never growth).

Revision 4 (follow-up to the round-1 review of revision 3):

- **Git environment scrubbed.** The unit carries the canonical git-env-hermetic line
  (line 2, the same list as `CL_GIT_SCRUB_VARS`), so `GIT_OBJECT_DIRECTORY`,
  `GIT_NAMESPACE` and the other repository-locating variables cannot redirect the
  sandbox clone or write objects into the source repository.
- **Clone failure is a FAIL.** When `HEAD` resolves (a real repository) and the
  clone, the HEAD check or the ref fetch fails, the unit FAILs; it SKIPs the git
  cases only for a tree that is not a repository.
- **Counters must be numeric.** A missing or non-numeric `incomplete=` or `new=` in
  the control's `CUSTODY:` line FAILs instead of reading as zero backlog.
- **Expectations follow the engine.** D2a expects the control's existing widening
  findings plus one per added id, and `new` = the exited ids that are not
  ratcheted. The exit code is asserted against the verdict in D2a, D2b and C1 too.
  The D1 exit-code check is load-bearing: an engine that returns 0 on FAIL only when
  the ratchet is empty is killed by it alone.

Revision 5 (follow-up to the round-2 review of revision 4):

- **Ref-count race.** A ref created or deleted in the source repository between the
  `refs/real/*` fetch and the count no longer fails the unit falsely: on a count
  mismatch the fetch and the count are retried up to 3 times, and the unit FAILs
  only when a ref the sandbox lacks (compared by name) still exists in the source
  after the last try. A partial fetch still FAILs. Verified with a `git` shim that
  adds one ref right after the first fetch (old unit: `FAIL sandbox: 346 of 347 real
  refs present`; new unit: 28/0/0), deletes one (28/0/0) or fetches a single ref
  (FAIL, 353 still missing).
- **Reviewer mutants M1-M3** (each replaces the final `return EXIT_PASS if not
  findings else EXIT_FAIL` of `custody_sweep.py` in a scratch copy; the real engine
  is never edited). Each fails exactly one check:
  M1 `return EXIT_FAIL` always -> `D2b: exit code agrees with verdict`;
  M2 `return EXIT_PASS if (not findings or (not growth and not any(c==F_RATCHET_WIDENED for c,_,_ in findings))) else EXIT_FAIL`
  -> `C1: exit code agrees with verdict`;
  M3 `return EXIT_PASS if (not findings or all(c==F_RATCHET_WIDENED for c,_,_ in findings)) else EXIT_FAIL`
  -> `D2a: exit code agrees with verdict`.
- Header comment of D1 and D2 corrected (`new` = the exited ids that are not ratcheted).

Revision 6 (follow-up to the round-3 review of revision 5, finding R3-1, a regression
of the ref guard):

- **Unreadable source refs no longer pass the guard.** The guard passed when it could
  not read the source: (1) a failing `for-each-ref` on the source gave an empty list,
  so `comm -23` found nothing missing; (2) any `show-ref` error (for example rc 128)
  was read as "ref deleted", but only rc 1 means that. Now the unit FAILs with
  `could not enumerate the real refs` when the source ref count is not above 0, and
  only `show-ref` rc 1 is a deleted ref; every other status counts as still missing.
  Verified with a `git` shim (partial fetch of 1 ref plus failing source
  `for-each-ref`; partial fetch plus `show-ref` rc 128; complete fetch plus failing
  `for-each-ref`): old unit 28/0/0 rc 0 (false PASS) in all three, new unit FAIL
  rc 1 in all three. The earlier race cases still behave: ref added after the fetch
  pass, ref deleted after the fetch pass, partial fetch FAIL. Normal run 28/0/0 with
  `GIT_OBJECT_DIRECTORY` and `GIT_NAMESPACE` set. R3-2 (no committed test for the
  retry logic) and R3-3 stay follow-ups.

Revision 7 (follow-up to the round-4 review of revision 6, findings R4-1, R4-2, R4-3):

- **A repository with zero refs is valid again (R4-1).** Revision 6 refused any source
  whose ref count was not above 0, which also refused a repository checked out by SHA
  (`git init; git fetch <url> <sha>; git checkout --detach FETCH_HEAD`), a repository the
  revision 5 unit accepted. The source refnames are now enumerated once per try into one
  list; only a non-zero status of that enumeration is `could not enumerate the real refs`,
  and the `-gt 0` test is gone.
- **One list feeds both the count and the missing-ref listing (R4-2).** The second,
  unchecked enumeration inside `comm -23` is gone, so a failing second listing can no
  longer turn a partial fetch into a pass.
- **Honest limit.** An enumeration that returns status 0 and no output cannot be told
  from a repository with no refs. The unit catches it only when HEAD is a symbolic ref
  and the list is empty (FAIL `HEAD points at ...`). A HEAD switched once after the
  enumeration (`checkout -b`, `branch -m`) leaves a non-empty list and is retried, not refused. A detached HEAD with
  refs and a silently empty listing from the source is not caught.
- **Committed test (covers R3-2).** `scripts/gates/cm_status_custody_sweep_sandbox_refs_test.sh`
  (its own guide: `cm_status_custody_sweep_sandbox_refs_test.md`) extracts this unit's
  sandbox block and runs it against fixture repositories with a `git` shim: normal
  branches PASS; zero refs PASS; failing enumeration FAIL; truncated enumeration with
  status 128 FAIL; empty status-0 enumeration beside a symbolic HEAD FAIL; partial fetch
  FAIL; partial fetch plus a failing second listing FAIL; `show-ref` 128 and 129 FAIL; a
  ref deleted or added once after the fetch PASS. Replayed on revision 6 it reports two
  BAD cases (zero refs, second listing); on revision 7 all 11 are as expected.
- R5-1..R5-3 (revision 8): HEAD switched once after the enumeration (`checkout -b`,
  `branch -m`) PASS; a failing enumeration beside a detached HEAD FAIL; the shim now fails
  any listing beyond the three retry tries, so a restored unchecked second listing in
  `comm` turns `partial-fetch-2nd-list-fails` BAD. The test has 14 cases.
- R4-3: the revision 6 sentence above ("no longer pass") was too broad; it applies to the
  cases listed there, and the zero-ref and empty-enumeration behaviour is stated here.

Cases: `control` (exit code, verdict, `CUSTODY:` line and finding set equal the real
tree's, and a second run is byte-identical), `blind-detect` (engine removed must
classify BLIND), `D1` (ratchet rows deleted: every non-exited incomplete item
becomes `RATCHET-GROWTH`, verdict FAIL, exit 1), `D2a` (current growth ids added to
the ratchet but left uncommitted: no `RATCHET-GROWTH`, `new` = the exited ids that are
not ratcheted, one `RATCHET-WIDENED-UNCOMMITTED` per id), `D2b` (the same widening committed
in the sandbox repository: no widening finding), `C1` (engine growth computation
neutralised: growth findings lost), `G1` (gate no longer invokes the engine:
`VERDICT` line lost). D1, D2 and C1 report `SKIP` with a reason when there is
nothing for the mutation to act on. The baseline verdict is compared with the real
tree, never assumed PASS.

## Prerequisites

- `bash`, `python3`, `git` (for the faithful sandbox).
- The gate under test (`scripts/gates/cm_status_custody_sweep.sh`) and the engine
  it wraps (`scripts/custody/custody_sweep.py`).

## Usage examples

```bash
# The whole pair — every case must pass
bash scripts/gates/cm_status_custody_sweep_mutation_test.sh

# Run it as the pre-build gate would, and read the verdict
bash scripts/gates/cm_status_custody_sweep_mutation_test.sh; echo "rc=$?"
```

## Edge cases

- **`CUSTODY_MUT_ROOT`** (optional, self-test seam): when set, the unit runs against
  that tree instead of the repository it lives in and prints a visible `NOTE:` line.
  A leftover value in the environment therefore cannot silently redirect the unit.

- **A BLIND mutant run** (rc 2 / `VERDICT: BLIND`) → that case FAILs as an
  instrument failure.
- **A mutation pattern that no longer applies exactly once** (engine or gate source
  changed) → FAIL telling the maintainer to update the unit; never a silent no-op.
- **Control differs from the real tree** → FAIL: the sandbox copy is unfaithful, so
  no mutant result can be trusted.
- **Known limits**: a synthetic new done-claim (fresh tracker row) is not built;
  owed (needs a faithful tracker-row writer). The evidence-only closure path is
  carried faithfully into the sandbox but no mutant targets it; owed.
- Hermetic: no network, no tracker write; the sandbox is a `mktemp` directory
  removed on exit; never reassigns `HOME` (§11.4.287).

## Internal behaviour

1. Build `base`: a shared-object git clone at the real HEAD, every real ref fetched
   into `refs/real/*` with the bounded retry and count check, then the gate,
   `scripts/custody`, `config/custody*`, both databases and every guard, evidence
   and `evidence_closures` file `docs/custody.db` names (copied with modes).
2. Run the real gate on the real tree and on `base`; compare (control).
3. Copy `base` per mutant, apply one mutation, assert bytes changed, run the real
   gate with `--root`/`--config` in the sandbox, assert the guilty-direction change.
4. Print `PASS`/`FAIL`/`SKIP` per case and a summary line.

### Exit codes

| Code | Meaning |
| --- | --- |
| 0 | no case failed (SKIPs are listed and counted, never passes) |
| 1 | at least one case failed |

## Related scripts

- `scripts/gates/cm_status_custody_sweep.sh` — the gate under test.
- `scripts/custody/custody_sweep.py` — the engine.
- `docs/scripts/cm_status_custody_sweep.md` — the gate's own guide.
- `docs/scripts/custody_sweep.md`, `docs/scripts/record_custody_pairs.md` — the harness that writes real chains.

Cross-references: §1.1 (mutation-paired gates), §11.4.146(D3) (Seam B custody
sweep), §11.4.226 (evidence class at closure), §11.4.115(F), §11.4.18.
