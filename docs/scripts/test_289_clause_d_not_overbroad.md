# test_289_clause_d_not_overbroad.sh — §11.4.289(D) is applied to the carriers, and the allow-list has not swallowed everything

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:18:43Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [How §1.1 proves it is not decoration](#how-11-proves-it-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

A two-sided guard on §11.4.289 clause (D) (a live-labelled result must carry
machine fields proving a real target). It checks that the anchor reaches every
declared carrier **and** that the clause's forbidden-shape list has not been
widened until it forbids legitimate shapes.

It ASSERTS:

1. `11.4.289` appears in each of the declared carriers (`$CARRIERS`).
2. A **planted needle** — the first forbidden shape — is actually findable by the
   same instrument (`BLIND: planted needle not found` if not).
3. The clause is not over-broad: the named legitimate shapes are still permitted.

The failure mode this exists for: an over-broad clause that forbids the real
service a test boots on demand. Requiring tests to boot real infrastructure and
then disqualifying that infrastructure because it was booted would forbid exactly
the live testing §11.4.289 mandates (§11.4.201(1) false-positive refusal).

## Prerequisites

- `Constitution.md`, `CLAUDE.md`, `AGENTS.md` (and any other declared carrier)
  readable from the repo root.
- `bash`, `grep`, `mktemp`.

## Usage examples

```bash
bash scripts/gates/test_289_clause_d_not_overbroad.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | PASS — clause present in every carrier, needle found, shape neither missing nor over-broad |
| `1` | FAIL — a carrier lacks the clause, or the shape is over-broad |
| `2` | BLIND — a carrier has no `11.4.289`, or the planted needle was not found |

Note `2` here means **BLIND**, not SKIP and not usage: the instrument could not
see, so no verdict about breadth is possible. Do not read `2` as a soft warning.

## What a FAIL means, and the top three causes

1. **A carrier lost the clause.** `CLAUDE.md` / `AGENTS.md` no longer mention
   `11.4.289`. Fix the propagation, not the test.
2. **The shape became over-broad.** A legitimate live-target form is now listed as
   forbidden — usually because someone "tightened" the pattern to catch a
   fixture. Narrow it back; the clause's own honest boundary already names the
   residue risk (forgeable fields) and leaves it to §11.4.115(F) / §11.4.240 /
   §11.4.268.
3. **`2`** — either the anchor text moved out of the carrier, or the planted needle
   stopped matching because the pattern changed. Investigate the instrument before
   editing the clause.

## How §1.1 proves it is not decoration

The planted-needle check is the §1.1-shaped mutation: it writes a line known to
contain the forbidden shape to a temp file and requires the same grep to find it.
If that assertion fails the run goes BLIND (`fail=2`) instead of reporting
"nothing forbidden found" — the exact false-null §11.4.201(6) forbids.

To prove the breadth half bites, temporarily add a legitimate shape (a
loopback-booted real container) to the forbidden list and confirm the test fails.

## Control-needle aspect (§11.4.201(7)(b))

The needle is explicit and worth quoting: `grep -qF -- "${FORBID[0]}" "$tmp"` over
a file written with that exact line, so the zero in assertion 3 is only believed
after the same instrument demonstrably found the needle.

## Internal behaviour

Iterates `$CARRIERS` requiring the anchor literal (BLIND on absence), writes the
first forbidden shape to a `mktemp` file and greps for it (BLIND on absence), then
evaluates the breadth condition across `$OTHERS`. Prints
`PASS 289(D) not over-broad (carriers: N, others: M)` and `exit $fail`.

## Related scripts

- `cm_no_stub_in_live_evidence.sh`, `cm_fixture_server_classified_unit.sh` — the
  recommendation gates for §11.4.289's clauses.
- `docs/scripts/` guide for §11.4.289's propagation wrapper.

## Last verified date

2026-12-04 (read against `scripts/gates/test_289_clause_d_not_overbroad.sh`, 88 lines).
