# pi-lens — verified false positives (do not "fix" these in code)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Last modified | 2026-12-06T18:05:00Z |
| Status | active |
| Status summary | Rules that fire on correct code; the defect is in the instrument, not the file |

The lens re-reports these on every pass. Each entry below was verified against
source, not argued from the label. Editing the cited code to silence the rule
would be the §11.4.201(1) anti-pattern — changing correct code to satisfy a
broken guard. Fix the rule, or ignore it with this file as the citation.

## 1. `ast-grep:no-identity-operator-on-literals` on `scripts/sync/sync_all_upstreams.py:292`

Cited line: `and rest[0] == "--is-ancestor"`

The rule's own YAML says it only flags `is` / `is not`, that "`x == "literal"` is
the correct form", and that `is None`, `is True`, `is False` are excluded
(`kind: none` deliberately absent; bool singletons excluded). The cited line uses
`==`, which the rule states it does not flag. The file also carries 44 `is None` /
`is not None` comparisons, which PEP 8 explicitly requires.

Verdict: FALSE POSITIVE. Code correct, unchanged.

## 2. `ast-grep:unchecked-throwing-call` on `scripts/sync/sync_all_upstreams.py:1394`

Cited line: `os.makedirs(path, mode=0o700, exist_ok=True)` inside `def fs_ensure_dir`.

The single caller (line 3824) wraps the call in `try: ... except OSError as e:`
and prints the redacted path plus every move already made — richer failure context
than a local catch would give. Measured: 8 of 9 `fs_*` helpers in that file use
`try`; the two that do not are `fs_is_regular` (cannot throw) and `fs_ensure_dir`
(caller-handled). The file's convention is intact.

Verdict: FALSE POSITIVE. Code correct, unchanged.

## 3. The 42 "blockers" in `scripts/fastcycle/tests/lib/robustness_checks.py`

All are non-throwing constructs: `with open(...)`, `str.format`, dict literals,
function definitions. `shutil.which` returns `None` rather than raising. Wrapping
them in `try/except` would hide real errors while removing zero risk. Root-cause
analysis: `docs/research/P2_astgrep_rule_scope.md`.

Verdict: FALSE POSITIVES. Code correct, unchanged.

## 4. Contradictory pairs (the tool cannot satisfy itself)

- `E402` — reported as "non-enabled" by RUF100 even when E402 is in `select`.
- `UP031` on a line plus `RUF100` on the next line for the same suppression: the
  tool asked for a format change AND reported the `noqa` as unused. The real
  defect was a misplaced `noqa`, fixed in `1c80313c`.

When two findings on adjacent lines cannot both be satisfied, one of them is
wrong. Investigate before editing.

## 5. `scripts/full_suite/run_full_suite.py` and `scripts/sync/robustness_checks.py`

Both are cited as long-standing blockers. Both EXIST (5268 and 5175 lines) and
`ruff check` — the authoritative linter under this repo's declared 407-rule
standard in `ruff.toml` — reports **"All checks passed!"** on both.

Note the path trap: `scripts/sync/robustness_checks.py` is a DIFFERENT file from
`scripts/fastcycle/tests/lib/robustness_checks.py` in entry 3 above. A blocker
that cites a basename rather than a full path cannot be verified against the
documented entry — always resolve the full path before treating a repeat finding
as already-covered.

Verdict: FALSE POSITIVES on the same non-throwing-construct class. Code correct,
unchanged.

## 6. `shellcheck SC2329` on trap-referenced functions

Cited: `scripts/extensions/install_speckit_superpowers_bridge_test.sh:145`
`cleanup() { [ -z "$TMP" ] || rm -rf "$TMP"; }`

SC2329 says "This function is never invoked." It IS invoked — the very next line is
`trap cleanup EXIT INT TERM`. shellcheck does not treat a `trap` reference as a call
site, so the rule cannot see it.

The function body is also correct as written: `[ -z "$TMP" ] || rm -rf "$TMP"` is the
proper §11.4.287 guard shape — an empty `TMP` makes `[ -z ]` true, `||` short-circuits,
and nothing is deleted. Removing or "fixing" this would break cleanup-on-exit.

Verdict: FALSE POSITIVE. Code correct, unchanged.

## 7. `unchecked-throwing-call` on `scripts/custody/probes/con020_live_target.py`

All 11 cited lines are `with open(path, "rb")` / `os.makedirs(...)` / `with open(incoming, "wb")`.
The first and third are the CORRECT context-manager pattern the rule claims is missing. The file
carries handlers at four levels — `try/except OSError` (:95), nested (:163-168),
`except (ValueError, OSError)` (:217), `except TimeoutError` (:243) — plus three explicit
`raise ValueError` fail-closed validations. `ruff check` reports "All checks passed!"

Verdict: FALSE POSITIVES.

Note for a PROBE specifically: a probe that swallows an install/read failure and continues
produces FABRICATED evidence. Fail-closed is the required behaviour here (§11.4.252), so
"add try/except" is not merely noise on a probe — it is actively the wrong change.

## 8. `unchecked-throwing-call` on `os.access` / `os.path.*`

Cited: `scripts/custody/custody_sweep.py:1304` `elif not os.access(guard_file, os.X_OK):`

`os.access` RETURNS False on failure — it does not raise. Wrapping it in try/except is
meaningless. The same applies to `os.path.exists` / `isfile` / `isdir`. `ruff check`
reports "All checks passed!" on the file.

Verdict: FALSE POSITIVE.

Pattern worth naming: this rule seems to fire on any `os.*` call outside a visible
`try`, without modelling which os functions can raise. `os.access`, `os.path.*` and
`shutil.which` (returns None) are the recurring instances of that gap.

## Instrument error (mine, 2026-12-06) — measuring the parent, not the worker

I sampled CPU ticks on the SHELL processes (`test_run_full_suite_mutations.sh`,
`test_forge_mutations.sh`) and read 0 ticks over 3s, concluding "stalled". That
was wrong, and the reasoning is worth keeping.

A parent shell waiting on a child is in `do_wait` and consumes **no CPU while
its work proceeds normally**. `do_wait` at 0 CPU is the *expected* state of a
correctly-waiting parent, not evidence of a stall. The processes actually doing
the work were their `python3` grandchildren — one of which was advancing
(13→15 ticks, `poll_schedule_timeout`), and one of which had already exited.

This is §11.4.201(7)(a) — carrier vs thing — inside my own measurement. The
instrument was sound; I pointed it at the wrong subject. Same shape as:
  * weak_spot matching the TEXT "set -u" instead of the ROLE of the file;
  * todo_fixme_placeholder matching the WORD "placeholder" instead of a real
    marker, in a repo whose subject matter is detecting placeholders.

**Rule for next time:** to decide whether a process tree is advancing, measure
the LEAF that owns the work (the deepest child), never the intermediate shell.
Where the leaf is unknown, walk `ps --ppid` down until the process has no
children, and sample that.

## The pattern behind four separate defects in one session (2026-12-06)

Four unrelated-looking bugs, one shape: **the instrument was sound; the aim was
wrong.** Each measured a proxy and treated the proxy as the subject.

| # | What was measured | What should have been measured | Why it mattered |
| --- | --- | --- | --- |
| 1 | the TEXT `set -u` in a file | the file's ROLE (sourced lib / fixture / entrypoint) | 185 `weak_spot` findings, 180 of them where the advice was inverted or meaningless |
| 2 | the WORD `placeholder` in a line | a real marker at a comment head | 140 findings, **0 real** — the repo's subject matter is detecting that word |
| 3 | CPU ticks of the parent SHELL | the leaf process owning the work | I nearly intervened on two healthy test runs; a parent in `do_wait` is 0 CPU *by definition* |
| 4 | `bash custody_sweep.py` | `python3 custody_sweep.py` | every custody check I reported was a shell syntax error, hidden by `2>/dev/null` |

Instance 4 has a second lesson that is not about aim at all: **`2>/dev/null`
when you need to know whether a command succeeded converts a loud failure into
a silent empty result.** An empty result then reads as "zero" and gets reported.
The sweep had the same disease in its own output (`done=0` on a non-adopted
state), which is why the fix landed there too.

**The rules this yields:**
1. Name the subject before choosing the instrument (role, leaf PID, real file
   type) — not the string you happen to have a tool for.
2. A null result is not evidence until a control needle proves the instrument
   could have seen a positive (§11.4.201(7)(b)). This is the rule that would
   have caught all four.
3. Never `2>/dev/null` on a command whose success you are about to report.
4. When a report says "zero", ask what produced the zero. "Nothing to do" and
   "nothing was measured" must never share a representation.

### 2026-12-06 — `run_full_suite_guarded.sh:47` SC2034 "d appears unused"

**Claimed:** `d` is assigned but never used.
**Reality:** `d` is the root-search cursor and is used SIX times — assigned at 47,
tested and reassigned in the `while` loop at 48-53, and read at 49/50.
**Proof:** `shellcheck -S warning scripts/full_suite/run_full_suite_guarded.sh`
exits 0 with no output.
**Verdict:** lens false positive on a loop-mutated variable. Not suppressed; the
code is correct and `d` is genuinely used. Verified 2026-12-06.
