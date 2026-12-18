# cm_killpg_pgid_guard_mutation_test.sh — the §1.1 proof that the BOB-126 process-group shape fails and the legitimate `kill -9 $pid` does not

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-05 |
| Last modified | 2026-12-17T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_killpg_pgid_guard.sh` (`CM-KILLPG-PGID-GUARD`, §11.4.263). The gate
asserts that no process-group signal call can be issued without a guard, and — the other half —
that the legitimate ordinary single-process `kill -9 $pid` idiom is **never** flagged.

The forensic shape it must catch is the `BOB-126` defect: an unguarded process-group signal call, the
literal defect that `SIGKILL`ed the operator's desktop session seven times over 48h. It must PASS on
the anchor's own prescribed guard idiom applied across **every language class §11.4.263(B) names** —
Python `os.killpg`, Go `syscall.Kill(-pgid,…)`, Rust `nix::killpg`, Bash `kill -<pgid>` / `pkill -g`,
C `killpg` / `kill(-pid,sig)`.

Beyond those two polarities the suite carries two further groups:

- **review round 1 (NO-GO) bypass shapes** — each MUST FAIL, and a `golden-FALSE` set MUST PASS.
  Several of these survive a base gate that "blanks nothing"; the header records that the gate at
  `3ad667a` caught the blanking-class ones and the round-1 shapes were added because they escaped.
- **`R*`** shapes each MUST FAIL; **`GF*`** shapes each MUST PASS.
- **joined records (review round 3 of `vehicle/gates-main`, finding N1)** — a call split across
  several physical lines is one record, and an audited marker sets it aside only when EVERY line the
  record spans carries its own marker, and only on a test path. `F-J2`, `P1-LAST`, `P2-MID`, `P4-HD`
  (inside a heredoc), `P6-NONTEST` (all lines marked, but not a test path) and `F-J4` (last item a
  triple-quoted string spanning two lines) MUST FAIL; `GF-J1`, `GF-J3`, `P3-ALL3` and `P5-HDALL`
  MUST PASS.
- **joined-record paired mutations** — each is applied to a private copy of the gate, and the named
  fixtures must then change their exit status. `KM3` (check only the first and last line), `KM4`
  (check only the last line) and `KM6` (heredoc record ends on its first line) are the reviewer's
  mutants, adopted verbatim; `KX1` (range stops one line short), `KX2` (`any` instead of `all`),
  `KX3` (markers honoured off a test path) and `KX4` (markers never honoured) are this round's own.
  `KM8` (a string token's end line read from its start line) is recorded EQUIVALENT and asserted
  so on every joined-record fixture: the first line of a multi-line string can never hold a comment
  token, so that line is never in the marked set and the record is kept either way. A mutation whose
  target text is not found exactly once in the gate is reported as a stale mutation (META FAIL).

Review round 4 of `vehicle/gates-main` (structural, §11.4.276(C)) added four classes, each with its
members enumerated and a planted violation (MUST FAIL) plus, where the shape allows one, a golden-FALSE
(MUST PASS):

- **joined-record span** — every branch of `joined_records` that sets a record's first or last line (a
  string item, an f-string item, a `+` operand that is not a string, the lone record, the heredoc
  offset) has a marker-on-the-first-line-only fixture and a marker-on-the-last-line-only fixture
  (`JR-*`, `SR-*`), and an all-lines-marked twin where every line can hold a comment. `JR-RPLUS` and
  `JR-FSC3` are the reviewer's round-3 shapes.
- **f-string render** (`FR-*`) — a replacement field is read by its tokens: a blank or a comment inside
  the field (right after the expression, `FR-GL`, or after a conversion, `FR-GI` / `FR-GM`, with the
  unguarded twin `FR-GU` as the control needle), an expression, a format spec, a dotted chain, `int()`,
  a t-string.
- **string value** (`ES-*`, `AD-*`, `SD-*`) — a string is read at its run-time value: escapes decoded,
  adjacent literals glued with no blank, and a `$` inside a Python string kept apart from the Python name
  of the same spelling. `AD-MARK1` / `AD-MARKALL` / `AD-CONST` pin the shape the repository scan found:
  adjacent literals on several lines are one record, so a marker on one of them does not set aside the
  others.
- **paired mutations** — `RK1`..`RK6` are the reviewer's round-3 mutants re-applied to this gate's text;
  `KX1`..`KX4` (round 3), `KX5`..`KX14`, `RF1`..`RF23` and `RF1X` (round 4) are our own. Each mutant
  runs on a gate copy inside a repository-shaped tree (`$TMP/shadow_<name>/scripts/{gates,lib}`), so
  the copy resolves its libraries as the real gate does; an unmutated `CONTROL` copy must reproduce
  the real gate on every fixture first.
  `RF23` (render_operand's own NL/COMMENT filter removed) is recorded EQUIVALENT and asserted so on every
  fixture: both callers of render_operand already drop those tokens. `RF1X` removes both filters at once
  and must flip `FR-GL`, which shows the pair is load-bearing. `RF1` alone is killed by `FR-GI` and
  `FR-GM`, where the comment or line break sits after the conversion, outside render_operand's reach.
- **round-6 recursion** — `pk_recurse` (the pkill scanner no longer recurses into quoted strings) keeps
  `c30` and `c34`; `c31` (`os.system(f"pkill -g {pg}")`) is no longer reached through that recursion,
  because an f-string with a replacement field is blanked from the shell-operand view and read only
  through its own record. `fs_lone_c31` (the lone record disabled) proves the record is what catches it.

**One verdict judge (review of 91356a6a, F4).** The round-6, joined-record, control-copy and round-7 checks no
longer compare exit codes. `verdict` answers `0` for a PASS, `1` only for a FAIL that names one of the four site
findings, and `E<exit>` for everything else, so a mutant that crashes the extractor (`cannot analyse`) or an exit 1
with no finding line is neither a right verdict nor a kill.

Every fixture is **inert source text** the gate's scanner reads. No real `killpg`/`kill` syscall is
ever executed.

## Prerequisites

`bash` and the sibling gate. Creates and removes a temp fixture dir under `$TMPDIR` (trap-cleaned).
No network, no commit. Parses clean under `bash -n`.

## Usage examples

```bash
bash scripts/gates/cm_killpg_pgid_guard_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | gate FAILs-on-mutation AND PASSes-on-clean for every fixture pair |
| `1` | a fixture did not produce its expected verdict — bluff gate, or a **false-positive refusal** |
| `2` | environment error — the gate script is missing |

House convention including `2`. The gate is driven through `--root`, so the test carries no hardcoded
project path (§11.4.28).

## What a FAIL means, and the top three causes

1. **An `R*` bypass shape passed** — a spell of the unguarded call that the scanner does not see. Given
   what this rule protects (the operator's session), every survivor here is a live lane back to the
   original incident.
2. **A `GF*` or `golden-FALSE` case failed** — the legitimate `kill -9 $pid` idiom is being flagged.
   That false-positive refusal is as serious as the miss (§11.4.201(1)): it trains people to bypass the
   guard.
3. **A language-class guard idiom failed** — the anchor prescribes the idiom per language, so a
   refusal there means a compliant call site is blocked.

## Related scripts

- `scripts/gates/cm_killpg_pgid_guard.sh` — the gate.
- `scripts/gates/cm_guard_class_p_not_overridable_mutation_test.sh`, `cm_test_mock_pid_explicit_int_mutation_test.sh` — the neighbouring §11.4.263 pairs.
- `Constitution.md` §1.1, §11.4.263, §11.4.201(1), §11.4.28.

## Last verified

2026-12-05T04:34:00Z — read directly from `scripts/gates/cm_killpg_pgid_guard_mutation_test.sh`
(lines 1–12, the exit-code block at 31–40, and the tail). Not executed here.

2026-12-16 (revision 3) — the review-round-4 classes above, read from
`scripts/gates/cm_killpg_pgid_guard_mutation_test.sh` in this worktree; the RED (tip gate) and GREEN
(committed head) runs are recorded in `docs/qa/gates_main_7d2677ed_2026-12-09/README.md`, section
"Review round 4".

2026-12-15 (revision 2) — the joined-record fixtures and mutations above were added in review round 3
of `vehicle/gates-main`; the runs of this suite on the committed head are recorded in
`docs/qa/gates_main_7d2677ed_2026-12-09/README.md`, section "Review round 3".
