# _pinned/ — deliberate PRE-FIX snapshots

**Revision:** 1
**Last modified:** 2026-12-05T23:00:00Z

These files are **not** production code and must **not** be "fixed".

Each is a byte-for-byte snapshot of a module **taken before** a specific fix landed, kept
so the regression test that owns it can prove the fix actually *changed* something:

    PINNED="$PINDIR/limit_class_pre_r5i3_fix.py"   # test_limit_class_place_r5i3_regression.sh:127

If you edit a file in here to satisfy a linter, the test that compares pre-fix against
post-fix behaviour loses the very thing it measures — you have destroyed the evidence and
kept a green tick.

## Expected findings in this directory

Static analysis reports real problems in these files **by design**, because they capture
real pre-fix bugs. For example `limit_class_pre_r5i3_fix.py:538` calls
`__doc__.split("\n\n")[0]`, and `__doc__` is `Optional[str]` — the
`reportOptionalMemberAccess` warning is **the bug**, not a defect in the snapshot. The
live module (`scripts/fastcycle/orchestration/limit_class.py`) carries the fix and a
comment naming the review finding (`R9b-I1`), and analyses clean.

Spelling notes such as `UNPARSEABLE` are likewise preserved from the pre-fix text.

## Consequences

`_pinned/` is excluded from both linters, each with a written reason:

- `ruff.toml` → `[lint.per-file-ignores] "scripts/fastcycle/tests/fixtures/**/_pinned/*.py" = ["ALL"]`
- `pyrightconfig.json` → `exclude: ["**/_pinned/**"]`

A clean result on this directory therefore proves **nothing** — it means the tools did not
look. Judge the snapshots by their owning regression test, and judge production code by
the linters. Treating a linter's silence here as evidence would be a false null
(§11.4.201(6)).
