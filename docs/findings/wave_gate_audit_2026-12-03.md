# Wave-36 gate audit — 18 named, 18 REAL, but the class claim covered only 2 of them

**Revision:** 1
**Last modified:** 2026-12-03T00:00:00Z

## The finding

Three results, in order of severity:

1. **All 18 audited gates are REAL**, not decorative. Every one PASSes a clean tree, every one
   FLIPs to FAIL on a violation planted in a scratch tree, and every one has a paired mutation
   test whose own observed run drives the gate to `rc=1` at least twice. None is a text-only
   decoration, none is unpaired. I re-derived 14 of the 18 independently, with my own fixtures,
   rather than trusting the mutation tests' self-reports.
2. **The wave's headline claim does not cover the wave's own gates.** Commit `f489be50` is titled
   "mutation `none`/`artefact` both at 0". Those counts are true, but the instrument that produces
   them (`gate_mutation_class_coverage.tsv`, 202 rows) declares only **2 of these 18** gates. The
   other **16 sit in the `unknown` bucket**, which that instrument's own ratchet file defines as
   *"NOT a pass and NOT a condition: an unmeasured gate."* The 0/0 is therefore a statement about
   pre-existing gates, not evidence about this wave.
3. **The claimed count is 19; the tree and the commit body both say 18.** The body sums
   5+3+4+1+5=18, and `git diff` for the wave commit adds 18 gate scripts. The "19" in the subject
   line is off by one.

Two of the 18 also **caught live drift** during this audit, which is the strongest available
evidence that they are load-bearing rather than ceremonial (see *Live catches*).

## Method

A mechanical runner (`/tmp/audit_gates.sh`, §11.4.274 — mechanical work belongs in a script, not in
an agent's context) executed each gate and its paired mutation test, recording the **real** exit
code. Exit-code vocabulary for these gates: `0` PASS, `1` FAIL, `2` BLIND, `3` SKIP, `64` usage.

Two full runs were taken because the tree moved under the audit (see *Live catches*):

| run | HEAD | worktree | result |
| --- | --- | --- | --- |
| 1 | `f489be50` | clean | 18/18 gates `rc=0`, 18/18 mutation tests `rc=0` |
| 2 | `c1b82eac` | dirty (concurrent edits) | 16/18 gates `rc=0`; 2 `rc=1` for real reasons; 18/18 mutation tests `rc=0` |

For question 3 (mutation class) I did not accept the wave's label. I built my own fixtures for 14
of the 18 and planted the violation myself, checking that the gate's diagnostic **named the planted
fact**. A gate that flips without naming the planted fact is not proven to be detecting that fact.

## The 18

`class` is my own determination after reading each mutation test and, for 14 gates, planting the
violation myself. `obs rc=1` is the count of `rc=1` outcomes visible in the mutation test's own log.

| # | gate | gate exit run1 | gate exit run2 | mutation exit | mutation class | obs rc=1 | I planted it myself | verdict |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | cm_closure | 0 | 0 | 0 | condition | 3 | yes — terminal Status on open tracker → `rc=1` | **REAL** |
| 2 | cm_fixed_column_alignment | 0 | 0 | 0 | condition | 5 | yes — Fixed_Summary header without `Status` → `rc=1` | **REAL** |
| 3 | cm_gitignore_precommit_audit | 0 | 0 | 0 | condition | 4 | yes — tracked `build/out.o` → `rc=1` | **REAL** |
| 4 | cm_universal_markdown_export_sync | 0 | **1** | 0 | condition | 3 | yes — backdated `.html` → `rc=1` citing stale render | **REAL** |
| 5 | cm_item_obsolete_details | 0 | 0 | 0 | condition | 2 | yes — stripped `**Obsolete-Details:**` → `rc=1` (found a defect, below) | **REAL** |
| 6 | cm_git_hooks_source_dir | 0 | 0 | 0 | condition | 4 | yes — untracked hooks dir → `rc=1`; tracked → `rc=0` | **REAL** |
| 7 | cm_doc_integrity_validation | 0 | 0 | 0 | condition | 4 | yes — committed conflict markers → `rc=1` ×3; clean → `rc=0` | **REAL** |
| 8 | cm_work_track_binding_hook_main_default_tested | 0 | 0 | 0 | condition (inspects test TEXT) | 5 | yes — full removal of the assertion → `rc=1` (see caveat) | **REAL** |
| 9 | cm_antimess_level_triggered_loop | 0 | 0 | 0 | condition | 6 | no — evidence-judged (log: plant/restore/plant + 2 false-positive guards + SKIP) | **REAL** |
| 10 | cm_antimess_reconcile_or_refuse | 0 | 0 | 0 | condition | 6 | yes — out-of-set reconcile class → `rc=1`; good row → `rc=0` | **REAL** |
| 11 | cm_antimess_saga_forward_no_loss | 0 | 0 | 0 | condition | 5 | no — evidence-judged (log: force/reset/-s ours/-D each → `rc=1`, restore → `rc=0`) | **REAL** |
| 12 | cm_blocked_unblock_choices | 0 | 0 | 0 | condition | 6 | no — evidence-judged (log: 6 distinct field removals → `rc=1`, restore → `rc=0`) | **REAL** |
| 13 | cm_gate_reconciled_not_fake_passed | 0 | **1** | 0 | condition | 7 | yes — stale deferral row → `rc=1`; honest deferral → `rc=0` | **REAL** |
| 14 | cm_safe_rm_protected_list_equals_guard | 0 | 0 | 0 | condition | 4 | yes — list entry absent from guard's set → `rc=1`; real files → `rc=0` | **REAL** |
| 15 | cm_no_force_push_absolute | 0 | 0 | 0 | condition | 6 | yes — `git push --force` in a tracked script → `rc=1`; removed → `rc=0` | **REAL** |
| 16 | cm_git_hooks_install_script | 0 | 0 | 0 | condition | 5 | no — evidence-judged (log: 5 seam/installer breakages → `rc=1`, plus a scan-removal mutant that PASSes, proving the scan load-bearing) | **REAL** |
| 17 | cm_process_ownership_verified | 0 | 0 | 0 | condition | 6 | yes — stripped the `/proc/<pid>/cmdline` read → `rc=1` | **REAL** |
| 18 | cm_wrapper_stale_lock_auto_reap | 0 | 0 | 0 | condition | 5 | yes — stripped the `kill -0` liveness probe → `rc=1` | **REAL** |

### Does any mutation test fail to flip the gate?

**No.** All 18 flip. Each mutation test's log shows the gate returning `rc=1` on its planted
violation at least twice, and in every case I re-derived I confirmed the flip was caused by the
planted condition (the gate's diagnostic named it) rather than by an unrelated failure. Several
mutation tests are better than the bar: `cm_no_force_push_absolute` M7/M7c and
`cm_git_hooks_install_script` M6/M6c remove the gate's *own* detection mechanism and show the
mutant then PASSes the same fixture — proving the detection is load-bearing rather than incidental.

### Condition-class vs artefact-class

All 18 are **condition-class**. Every mutation test writes into a `mktemp -d` scratch tree; none
writes to the repository under test (checked directly: the two tests that write with `sed -i` do so
under `${scratch}/proj/`, never the live tree). This matters for gates whose subject *is* a
registry — `cm_gate_reconciled_not_fake_passed` (deferral ledger), `cm_antimess_reconcile_or_refuse`
(invariant catalogue), `cm_safe_rm_protected_list_equals_guard` (protected list). For these the
registry **is** the governed condition (the anchor requires the catalogue to declare a closed-set
class, the ledger to be reconciled, the list to equal the guard's set), so mutating it in a scratch
copy is a condition mutation. The distinction that makes something artefact-class — editing a record
*about* a gate (a verdict, score or coverage row) so the gate's output looks correct while the
underlying condition is untouched — is not committed by any of the 18.

## The class claim is unsupported for 16 of 18

`scripts/gates/gate_mutation_class_coverage.tsv` holds 202 data rows, one per declared gate. Matching
the 18 audited gate names against those keys, with a control needle to prove the extraction works:

```
data_rows= 202
distinct_keys= 202
control_needle_anchor_block_integrity= True      # known-declared gate IS found
neg_needle_fabricated= False                     # fabricated name is NOT found
cm_closure_declared= False                       # the audited gate is absent
declared_count= 2 ['cm_gitignore_precommit_audit', 'cm_no_force_push_absolute']
undeclared_count= 16
```

So `mutation none/artefact both at 0` is arithmetically true and materially uninformative about this
wave: 16 of the 18 gates the wave shipped were never examined by the instrument that produces the
0/0. The ratchet file states the consequence in its own words — `unknown` is *"NOT a pass and NOT a
condition: an unmeasured gate"*, and it is a ratcheted debt metric precisely because it cannot be
reduced by inference. The wave raised that debt by 16 and reported the artefact metric instead.

This is not a product defect in the 18 gates (my independent reading says all 18 are genuinely
condition-class, so the true answer matches the claim). It is an **evidence defect in the claim**:
the conclusion was right and the measurement did not cover it.

## Defects found while auditing

**1. `cm_item_obsolete_details` double-counts every violation (diagnostic defect).** The embedded
checker emits a machine-readable trailer `ITEMS<TAB><n>`, and the bash violation loop parses that
trailer as a violation record, emitting a spurious `unclassified violation '<n>'` line and inflating
the count:

```
❌ FAIL  C3 docs/Fixed.md:1 §1 [ATM-9] x — obsolete item with no '**Obsolete-Details:**' ...
❌ FAIL  C3 docs/Fixed.md:4 §2 [ATM-10] y — obsolete item with no '**Obsolete-Details:**' ...
❌ FAIL  docs/Fixed.md:ITEMS — unclassified violation '3'
── CM-ITEM-OBSOLETE-DETAILS: 3 obsolete item(s) examined, 3 violation(s)
```

Two real violations are reported as three. The PASS/FAIL verdict is unaffected (clean tree → `rc=0`),
so this is a count/diagnostic defect, not a decoration — but any consumer that reads the violation
count is misinformed. Its own mutation test does not catch this because it asserts exit codes only.

**2. `cm_work_track_binding_hook_main_default_tested` tolerates partial removal.** Deleting one of
the six matching `... staged on main ... allowed` assertions leaves the gate at `rc=0`, because the
check is existential (at least one assertion with expected `rc=0`), not exhaustive. Full removal
does flip it (`rc=1`, `found=[none]`), which is the condition the anchor actually requires, so the
gate meets its contract — but a weakened test file retaining a single assertion survives. Bounded
sensitivity, worth knowing; not a decoration.

## Live catches (why these gates are not ceremonial)

During the audit the repository moved twice (`f489be50` → `900fea2d` → `c1b82eac`) with concurrent
work, and on the second run two gates flipped to `rc=1` — each on a real, current violation:

```
FAIL gate=CM-CORRELATION-ID-THREADED-ACROSS-BOUNDARIES reason=NEW_STALE_DEFERRAL
FAIL gate=CM-CUTTING-EDGE-POSTURE-ALWAYS-ON reason=NEW_STALE_DEFERRAL
  → 2/788 reconciliation obligation(s) unmet over 458 deferral row(s)
```

Both gates were added by `900fea2d` while `gate_ledger_deferrals.tsv` still carried rows saying they
had "no executable seam yet" — genuine §11.4.227(A) debt introduced by the newer wave, caught by the
older gate. And:

```
❌ FAIL  C3 README.html is OLDER than README.md (stale render, §11.4.60 mtime parity)
❌ FAIL  C3 README.pdf  is OLDER than README.md (stale render, §11.4.60 mtime parity)
```

A stale export currently in the tree. Both are open findings at time of writing, not gate defects.

## Honest boundary (§11.4.6)

- This audit proves each gate **can** fail on a violation I or its test planted, and that it detects
  the specific planted fact. It does **not** prove any gate is complete against every possible
  violation of its anchor — that is discovery pressure, not a certifiable property.
- 14 of 18 were re-derived with my own fixtures; 4 (`cm_antimess_level_triggered_loop`,
  `cm_antimess_saga_forward_no_loss`, `cm_blocked_unblock_choices`, `cm_git_hooks_install_script`)
  were judged from their mutation-test logs plus mechanism reading, and are labelled as such above
  rather than presented as independently re-derived.
- Four of my first fixtures were **wrong** and the gates correctly refused them (`rc=2` BLIND):
  `cm_safe_rm_protected_list_equals_guard` (malformed guard), `cm_work_track_binding` (no git
  work-tree), `cm_no_force_push_absolute` (wrong flag, missing intercept guard),
  `cm_antimess_reconcile_or_refuse` (invalid plane letter, non-closed-set evidence shape).
  A BLIND is not a PASS, and I treated those as fixture errors to fix, not as gate successes —
  the same trap for the other direction is recorded in defect 1, where a gate's FAIL was real but
  its count was wrong.
- Run 2's two failures reflect the tree at `c1b82eac` with a dirty worktree; they are not gate
  flakiness (§11.4.50). The first run at `f489be50` had all 18 at `rc=0`.

## Reproduction

```
bash scripts/gates/<gate>.sh                 # clean-tree verdict
bash scripts/gates/<gate>_mutation_test.sh   # paired mutation verdict
bash scripts/gates/cm_gate_mutation_class.sh # the class instrument behind the 0/0 claim
```

Exit codes are recorded in the table above. The class-coverage numbers came from a read-only
Python pass over `scripts/gates/gate_mutation_class_coverage.tsv` with a positive and a negative
control needle (§11.4.273) because the result is decision-bearing.
