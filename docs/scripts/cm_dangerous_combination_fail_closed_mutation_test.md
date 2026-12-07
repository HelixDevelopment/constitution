# cm_dangerous_combination_fail_closed_mutation_test.sh — the §1.1 proof that the fail-open detector is not blind in five different ways

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:31:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [The later fixtures, and why they exist](#the-later-fixtures-and-why-they-exist)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_dangerous_combination_fail_closed.sh` (§11.4.252). The gate asserts
that a code path combining two or more dangerous capabilities — mutation, untrusted input,
credential access, external side effect, shell exec, irreversibility — **fails closed**.

This meta-test is the reason such a gate needs a fixture suite at all. The header records that
the gate previously matched Python `except:` handlers with a **line-anchored regex** and read the
handler body at exactly `lineno+1`, and that shape was blind in four ways and false-positive in a
fifth. Each blind spot is pinned by its own fixture so it cannot silently return:

| Fixture | The shape the old gate missed (or wrongly flagged) |
| --- | --- |
| `L1` | trailing comment on the handler line — `except Exception:  # noqa` |
| `L2` | tuple exception clause — `except (OSError, ValueError):` |
| `L3` | a comment between `except` and `pass`, so the body is no longer at `lineno+1` |
| `L4` | silent default return — `except: return None` |
| `L5` | **carrier false positive**: a docstring or string literal that merely *mentions* `except: pass` (a style guide, or this very file) was matched as if it were code |

`L1`–`L4` all **passed** the pre-fix gate and must **fail** a correct one. `L5` failed the pre-fix
gate and must **pass** a correct one. Both polarities are asserted, in **both** the structural
(AST) and the degraded (text-fallback) execution modes — a gate that is correct only when its
parser is available is half a gate.

## The later fixtures, and why they exist

`L30`–`L34` were added after an independent review measured that four gate invariants were pinned
by **nothing** — two of them surviving mutations that restored real defects:

- `L30` a `#` comment on a real `with` line was read as the call's own argument (over-report; red
  against the pre-fix gate, passes now);
- `L31` the multi-token with-line scan must **continue** past a rejected token, not stop —
  `continue → break` survived the whole suite while silently losing a real violation;
- `L32` the **suffix** half of the breadth word boundary — dropping it survived while turning
  `suppress(ExceptionGroup)` (a real 3.11+ builtin, and a genuinely narrow tolerance) into a
  refusal;
- `L33` a `#` **inside a string** must not truncate the line (the comment-tracker pin);
- `L39` an **unparseable** file: deleting the UNPARSED handoff survived, and made the gate claim
  clean on a file it could not read.

## Prerequisites

`bash`, `python3` (the AST mode), the gate, and a writable `${TMPDIR:-/tmp}`. Clean fixtures use
the **legitimate counterparts** — logged/re-raised handling, real fallback work, an
env-var-sourced credential fallback — so a gate that simply refuses all exception handling is
caught.

## Usage examples

```bash
bash scripts/gates/cm_dangerous_combination_fail_closed_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | META PASS — every fixture FAILed on mutation and PASSed on clean |
| `1` (or the `rc` it computes) | META FAIL — the gate did not FAIL on a mutation, or failed a clean fixture |

The verdict is echoed as `META_EXIT=<rc>` immediately before `exit "$rc"`. **Finding — no
environment/BLIND code:** an absent `python3` or an unreadable fixture tree lands on the same
non-zero value as a proven bluff, so the two are indistinguishable. Reported to the conductor.

## What a FAIL means, and the top three causes

1. **`L5` reported as a violation** — the carrier false positive is back: the gate is matching
   text inside strings/comments. That refuses healthy code (§11.4.201(1)) and teaches people to
   disable the gate.
2. **`L31` or `L32` regressed** — the with-line scan stops early, or the suffix boundary is gone.
   Both silently *lose* a real violation while the suite stays green, which is why they are
   pinned.
3. **`L39` passed** — an unparseable file is being reported clean. Unread is not safe
   (§11.4.201(4)).

## Related scripts

- `scripts/gates/cm_dangerous_combination_fail_closed.sh` — the gate.
- `scripts/gates/cm_control_needle_required_mutation_test.sh` — the sibling proof for the "an instrument must prove it can see" rule.
- `Constitution.md` §1.1, §11.4.252, §11.4.201(1)(4).

## Last verified

2026-12-05T03:31:00Z — read directly from
`scripts/gates/cm_dangerous_combination_fail_closed_mutation_test.sh` (lines 1–105 and the tail).
Not executed here.
