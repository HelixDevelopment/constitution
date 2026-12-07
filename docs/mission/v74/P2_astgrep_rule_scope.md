# P2 — Why 66 "unchecked throwing call" findings on robustness_checks.py are not defects

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T14:40:44Z |
| Status | active |

## Table of contents

- [The claim](#the-claim)
- [Three independent reasons it is not a defect](#three-independent-reasons-it-is-not-a-defect)
- [The specific lines, inspected](#the-specific-lines-inspected)
- [Disposition](#disposition)
- [Empirical falsification of the rule's own premise](#empirical-falsification-of-the-rules-own-premise)

## The claim

An `ast-grep` rule `unchecked-throwing-call-python` reports ~42-66 "Call without try/except —
throws on invalid input or missing file" findings against
`scripts/sync/robustness_checks.py`.

## Three independent reasons it is not a defect

**(1) The file declares itself test code, in its own docstring.**

```
the body of tests/sync/test_robustness.sh
Evidence class (§11.4.289): gate-logic / unit class (§11.4.289(C)(2))
```

**(2) The code ALREADY has the guard, at the correct granularity.**

`main()` contains:

```python
try:
    ...
except Exception as e:  # noqa: BLE001 - a fixture that could not be built is a fail
```

One `try/except` per test. That is the right level: a fixture that cannot be built reports a
FAIL for that test and the suite continues to the next one.

Adding 66 per-call `try/except` blocks would be **strictly worse**. A `mkdtemp` that fails
would leave the test running against a sandbox that does not exist, producing either a
misleading pass or a cascade of confusing errors — instead of one clean FAIL. The rule wants
error handling scattered across every call; the code deliberately centralises it.

**(3) The project's own census gate flags this file ZERO times.**

`cm_unchecked_throwing_call_ratchet.sh` excludes `docs/qa/**` and `submodules/` by path, and
the file is a test harness whose calls build sandboxes. The project's equivalent rule reaches
a different conclusion from the same file, which is evidence the rule's scope is wrong here,
not the code.

## The specific lines, inspected

| Line | Code | Why it is not a defect |
| --- | --- | --- |
| L47 | `GIT = shutil.which("git")` | module-level capability probe; `None` is a meaningful answer and is handled by the caller |
| L58 | `with open(path, "w") as f:` | `with` IS the resource management |
| L73 | `tempfile.mkdtemp(...)` | sandbox creation; a failure must abort THIS test, which is what the per-test except does |
| L75 | `os.makedirs(...)` | same |
| L77/104 | `with open(...)` | same as L58 |

## Disposition

Not changed. The refusal is evidence-backed three ways, and acting on the rule would degrade
the harness. If the rule is kept in the toolset, it needs a scope exclusion for test-harness
files — a rule that cannot distinguish "production call that must not throw" from "fixture
step whose failure IS the test result" is measuring the wrong thing.

## Empirical falsification of the rule's own premise

The rule's message is: *"Call without try/except — throws on invalid input or missing file"*.

For its most-reported line, L47 `GIT = shutil.which("git")`, that premise is **demonstrably
false**. Measured:

```
>>> shutil.which("definitely-not-a-real-program-xyz")
None                      # returns None, does NOT raise
>>> shutil.which("git")
'/usr/bin/git'
```

`shutil.which` is *defined* to return `None` for an absent program. It is a capability probe,
not a throwing call. A `try/except` around it would be dead code that can never run.

So for this file the rule is not merely over-broad in scope — its stated rationale does not
hold for the lines it names. That is a different and stronger objection than "the file is test
code", and it is the one to check first when this rule reports anything: does the named call
actually throw?

Three calls do throw, and they are already handled at the correct granularity: the per-test
`except Exception as e:  # noqa: BLE001 - a fixture that could not be built is a fail`.
