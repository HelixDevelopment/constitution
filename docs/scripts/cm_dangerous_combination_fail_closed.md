# cm_dangerous_combination_fail_closed.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Detection scope — the honest tradeoff (§11.4.6)](#detection-scope-the-honest-tradeoff-1146)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-DANGEROUS-COMBINATION-FAIL-CLOSED` for **§11.4.252**.

§11.4.252 mandates that any code path **combining ≥ 2 dangerous capabilities** — mutation / untrusted-input /
credential-access / external-side-effect / shell-exec / irreversible — must **fail closed**: refuse unless
every precondition is verifiably satisfied, never fail open on an ambiguous, missing or unresolvable signal.
The anchor names a closed set of fail-open **anti-pattern shapes**, and those shapes are what this gate looks
for:

```text
catch { /* ignore */ }
credential = credential || default
if (!valid) { log("warn"); return proceed(input); }
target = user_input || default_target
unbounded retry { dangerous(); }
```

### Detection scope — the honest tradeoff (§11.4.6)
Proving that a path genuinely *combines* ≥ 2 capabilities requires real data-flow and control-flow analysis
that this gate **cannot honestly claim**. It therefore implements the literal, named, structurally precise
half of the anchor — the two most unambiguous fail-open shapes the anchor itself enumerates:

| Id | Shape | Meaning |
| --- | --- | --- |
| (A1) `SWALLOW` | a handler whose sole body statement is `pass` (or `...`) | the exception is discarded |
| (A2) `SILENT DEFAULT` | a handler whose sole body statement returns a trivial literal — bare `return`, a constant, or an **empty** container | the caller gets a plausible-looking value carrying zero information about the failure |

A2 is the same defect as A1, arguably worse: `pass` at least leaves the value absent, while a silent default
launders a failure into something that looks like data.

**This is a best-effort tripwire, not a security boundary.** Read "Internal behaviour" and the gate's own
header for the blind spots it names against itself.

## Prerequisites
- `bash`, `grep`, `find`, and for the AST leg an `ast-grep`-class tool or a Python AST helper on `PATH`.
- A scan root (default resolved from the gate's own location; otherwise `--root`).

## Usage examples
```bash
# default scan root
bash scripts/gates/cm_dangerous_combination_fail_closed.sh

# explicit root
bash scripts/gates/cm_dangerous_combination_fail_closed.sh --root /path/to/repo

# only findings
bash scripts/gates/cm_dangerous_combination_fail_closed.sh --quiet

# include vendored code and bound the walk
bash scripts/gates/cm_dangerous_combination_fail_closed.sh --include-third-party --max-depth 12
```
Flags: `--root <dir>`, `--quiet`, `--include-third-party`, `--max-depth <n>`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | No anti-pattern shape found in scope. |
| `1` | At least one finding — the gate reports the offending file/line. |
| `2` | Usage/environment error — unknown argument, scan root not found, `--max-depth` not a non-negative integer, or no default root resolvable from the gate location. |

There is **no BLIND exit** here, and that asymmetry is worth stating plainly: a **zero-finding result is not
proof of cleanliness**, because the instrument's blindness is *structural*, not conditional. The gate's own
header names the remaining blind spots explicitly — string-blindness lives in the import harvesters, not the
pattern matcher, and two blind spots remain open and are named in-source. So:

- exit `0` means *"this scanner, at this depth, with this flag set, found none of the two shapes it knows"*;
- it does **not** mean "no fail-open path exists". A path that swallows through a helper, a logging handler
  that also returns a fabricated success, or a language/runtime deletes through its own API are all outside it.

When you need a real assurance answer, this gate is one input; §11.4.142 review and §11.4.252's own design
rule are the others.

## Edge cases
- **`--max-depth` is validated, not clamped.** A non-integer or negative value exits 2 rather than silently
  scanning shallower than requested — a silently narrowed scan is a false-null generator (§11.4.201(6)).
- **Third-party code is excluded by default.** Vendoring a dependency with a swallowed exception is not your
  defect, and including it by default would drown the signal. `--include-third-party` opts in.
- **Both an AST leg and a text leg run.** They deliberately overlap: the measured pre-fix cases report
  `ast_rc=1` **and** `text_rc=1`, so a finding caught by only one leg is visible as such. A text-only match on
  a comment is the classic false positive; the AST leg exists to reduce it, not to remove it.
- **A2's "trivial literal" includes an empty container** — `return []`, `return {}`, `return ""`. These are the
  shapes that look like data downstream.
- **Measured honesty.** The gate's comments record measured `rc=1` results for specific pre-fix shapes,
  including one caught only by the existing shape-A matcher. Those are evidence, not decoration.

## Internal behaviour
Resolves the scan root (exit 2 if none), validates `--max-depth`, then walks the tree honouring the
third-party fence. For each candidate file it runs the AST leg first and the text leg second, unioning findings
and recording which leg fired. Findings print as file/line plus the matched shape; `--quiet` suppresses
non-finding output. Read-only.

## Related scripts
- `scripts/gates/cm_dangerous_combination_fail_closed_mutation_test.sh` — the paired §1.1 mutation test. It
  plants each shape (and a benign look-alike that must NOT fire) and proves the gate flips.
- `scripts/hooks/guard-destructive-paths.py` — the sibling preventive guard for §11.4.287's destructive-path
  class; also a best-effort tripwire with a documented open-limits list.

## Last verified
2026-12-04 — condition, detection scope, honest boundary, flags and exit contract read from
`scripts/gates/cm_dangerous_combination_fail_closed.sh` (2016 lines) in this worktree.
