# Validation Guide — running the verification harness and proving it is not a bluff

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:51:21Z |
| Status | active |

## Table of contents

- [Task 1 — "I want to run the verification harness"](#task-1-i-want-to-run-the-verification-harness)
- [Task 2 — "It exited 1 before running anything"](#task-2-it-exited-1-before-running-anything)
- [Task 3 — "I want to prove the harness actually fails when it should"](#task-3-i-want-to-prove-the-harness-actually-fails-when-it-should)
- [Task 4 — "There is a leftover scratch directory after a killed run"](#task-4-there-is-a-leftover-scratch-directory-after-a-killed-run)
- [Task 5 — "I want to check the PROVISIONAL-DONE items name a real verification job"](#task-5-i-want-to-check-the-provisional-done-items-name-a-real-verification-job)
- [Task 6 — "A check reports FAIL and I do not believe it"](#task-6-a-check-reports-fail-and-i-do-not-believe-it)

Task-shaped walkthroughs for `scripts/validation/`. Reference detail is in
[`../manuals/validation_harness_manual.md`](../manuals/validation_harness_manual.md); recurring confusion is in
[`../faq/validation_faq.md`](../faq/validation_faq.md).

**Who this is for:** someone who has never run the harness, or who just got `VERIFICATION FAILED` / a missing-submodule
exit and wants the next concrete step.

---

## Task 1 — "I want to run the verification harness"

**You want:** one answer to "is the V&V tooling of this repository intact?"

**Steps**

1. Run it from anywhere; it resolves its own root:
   ```bash
   bash scripts/validation/run_verification.sh
   ```
2. Read the **first** section first — `=== Required Submodules Check ===`. If any required submodule is missing the
   script exits 1 right there and never reaches the framework checks, so the later sections will be absent, not failed.
3. If the required section is green, read the per-framework `✓ PASS` / `✗ FAIL (exit code: N)` lines, then the
   `=== SUMMARY ===` block.

**Verify it worked:** `echo $?` gives `0` and the final line reads `ALL VERIFICATIONS PASSED`. On failure it reads
`VERIFICATION FAILED` and the summary names each failed check.

---

## Task 2 — "It exited 1 before running anything"

**You want:** the missing prerequisite restored.

**Steps**

1. The output names each missing entry, e.g. `✗ REQUIRED submodule MISSING: verification`.
2. Confirm the directory really is absent rather than uninitialised:
   ```bash
   ls -d submodules/*/ | head -30
   ```
3. Initialise submodules and re-run. Do **not** edit `REQUIRED_SUBMODULES` to make the list pass — the list *is* the
   contract, and removing an entry is weakening the gate (the paired mutation exists precisely to detect that).

**Verify it worked:** re-run and confirm the required section is green **and** the framework section now runs.

---

## Task 3 — "I want to prove the harness actually fails when it should"

**You want:** the paired mutation, not an assurance.

**Steps**

1. Run it:
   ```bash
   bash scripts/validation/meta_test_verification.sh
   ```
2. Read the last line — `=== meta-test verification: pass=N fail=M ===`. Exit `0` means both mutations behaved as
   required.
3. Confirm all three steps are represented in the output: mutation 1 (real gate must FAIL), mutation 2 (weakened gate
   must PASS), and the control (real gate on the real tree must PASS).

**Verify it worked:** exit `0` **and** a control step present. Without the control, "the gate fails on a broken tree" is
compatible with "the gate fails on every tree" — the control is what excludes that reading.

**What you must not do:** run the mutation against the live tree. Each mutation gets its own scratch root under
`$TMPDIR` holding a copy of the gate and symlinks to submodules; the checked tree is never modified.

---

## Task 4 — "There is a leftover scratch directory after a killed run"

**Steps**

1. Look under `$TMPDIR` for the `mktemp -d` root the run created.
2. Remove it with `rm -rf` on that path.
3. Do **not** use a link-following tool (`find -L`, `cp -rL`, `chmod -R` with `-L`) inside it: the root contains
   symlinks to real submodules, and following them reaches the checked tree. The trap cannot run after `SIGKILL`, which
   is why the directory survives a hard kill.

**Verify it worked:** `ls -d "$TMPDIR"/tmp.*` shows no scratch root from the run.

---

## Task 5 — "I want to check the PROVISIONAL-DONE items name a real verification job"

**You want:** the §11.4.290 checker's verdict on the tracker.

**Steps**

1. Run with defaults (DB `docs/workable_items.db`, targets `config/verification_targets.tsv`):
   ```bash
   python3 -I scripts/validation/check_provisional_verification_lines.py
   ```
2. Re-run against a specific DB or root while investigating:
   ```bash
   python3 -I scripts/validation/check_provisional_verification_lines.py --root . \
           --targets config/verification_targets.tsv docs/workable_items.db
   ```
3. Freeze "today" for a reproducible result:
   ```bash
   python3 -I scripts/validation/check_provisional_verification_lines.py --today 2026-12-04
   ```

**Verify it worked:** the findings list is empty, or every reported line names the item and the specific part of its
verification line the closed grammar rejected.

---

## Task 6 — "A check reports FAIL and I do not believe it"

Use the constitution's normal route rather than relaxing the check:

1. **Reproduce** the exact command and capture its output (§11.4.292).
2. **Confirm the instrument sees a positive** — put a known-good value through the same path before trusting a
   zero/negative result (§11.4.273 control needle).
3. **Fix the cause**: a missing submodule is fixed by initialising it; a malformed verification line is fixed in the
   item.
4. If the check itself is wrong, add a regression test under `scripts/validation/` that fails on the current code,
   fix the check, and confirm the new test passes while all prior behaviour is unchanged.
