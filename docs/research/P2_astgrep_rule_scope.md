# P2 — why the ast-grep rule cannot scope function-body try/except

| Field | Value |
| --- | --- |
| Revision | 1 |
| Last modified | 2026-12-06T17:30:00Z |
| Status | active |
| Status summary | Root-cause analysis: the ast-grep rule cannot scope function-body try/except |



---

## Addendum 2026-12-06 — the `unchecked-throwing-call` rule fires on NON-throwing constructs

The lens reported **42 blockers** in `scripts/sync/robustness_checks.py` under this rule. Every
one was checked against the source, and the rule is misfiring. The named lines are not throwing
calls at all:

| Reported | Actual line | Why it is not a blocker |
| --- | --- | --- |
| L66 | `with open(path, "w") as f:` | A `with` block **is** the check. It closes the file even when the body raises. Wrapping it in another `try/except` adds nothing. |
| L58 | `"  {} {}{}".format(` | `str.format` raises only on a malformed *template literal*, which is a static authoring error, not runtime input. |
| L75 | `return f.read()` | Reading a file handle already opened inside a `with` — the open was the risky call and it is closed. |
| L100, L104 | dict literal entries | Not calls. |
| L113 | `def p(self, *parts):` | A function *definition*, not a call. |
| L658 | `read_text(log).splitlines()` | Inside a comprehension; the enclosing `check()` reports a verdict rather than propagating. |
| L709 | `)` | A closing parenthesis. |

Two independent premises of the rule are false here:

1. **`shutil.which` does not raise.** Measured directly:
   ```
   shutil.which('definitely_not_a_binary_xyz') -> None   (no exception)
   shutil.which('btop')                        -> '/usr/bin/btop'
   shutil.which('missing_tool_abc')            -> None   (no exception)
   ```
   It returns `None` for a missing binary. A `try/except` around it is dead code, and its absence
   is not an unchecked call.

2. **`with open(...)` is already guarded.** The rule appears to match any `open(` token without
   looking for the enclosing `with`.

### Why these are NOT suppressed and NOT "fixed"

Adding 42 `try/except` blocks around `format()`, `read_text()` and `with open(...)` would:

- nest `except` handlers that can never fire, hiding real ones behind them;
- make a 700-line file materially harder to read for no behavioural change;
- and, worst, teach the next reader that this rule's findings are noise — which is how the ONE
  genuine finding in that file would be missed.

The honest disposition is: **the rule cannot gate this file until it learns (a) `with` as a
guard and (b) a per-function throwing-or-not table.** Same class as the `robustness_checks.py`
premise failure already recorded above.

Recorded, not waived: these line numbers are re-derived on every edit, so "fixing the code" cannot
retire them — only fixing the rule can.
