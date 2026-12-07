# cm_instrument_trap_scan_mutation_test.sh — the §1.1 proof that disabling ONE class matcher is attributable, because class 3 would blind the scanner

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:25:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why class 5 and not class 3 — the most useful paragraph in the file](#why-class-5-and-not-class-3-the-most-useful-paragraph-in-the-file)
- [Why the matcher is edited rather than switched off](#why-the-matcher-is-edited-rather-than-switched-off)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `CM-INSTRUMENT-TRAP-SCAN` (T231; the mutation T215 names). The scan lives in
`constitution/scripts/gates/lib/instrument_trap_scan.sh` and detects five classes of "instrument trap"
— shell constructs where a measurement silently lies about what it measured.

The mutation disables exactly **one** class matcher, `trap_greedy_display_transform`, in an out-of-repo
copy, and then requires that `scripts/testing/anti_slop/us2_trap_scan_red.sh` FAILs **and misses
exactly that fixture** — the other four classes must still be flagged. That last requirement is what
makes the flip attributable to this matcher rather than to general breakage (§11.4.194(6)(d)).

## Why class 5 and not class 3 — the most useful paragraph in the file

The gate's own control needle is a **class-3** (`trap_inverted_match`) fixture. Removing class 3
blinds the scanner entirely, so it correctly refuses to report on *any* file. That is right behaviour
and a useless mutation: every fixture would fail and the flip would prove nothing about one matcher.
Class 5 is outside the needle's path, so the scanner stays sighted and misses exactly the one fixture.
Choosing a mutation *outside the control needle's path* is the discipline a reviewer should copy.

## Why the matcher is edited rather than switched off

The library carries **no env-var suppression knob, on purpose**: a scanner that can be blinded by an
environment variable is the very defect it exists to detect. So the mutation edits code — which is
also what §11.4.115(F) requires, since a mutation that only deletes the literal strings the gate greps
for is a refused tautology.

## Prerequisites

POSIX `sh` (shebang `#!/bin/sh`), `sha256sum`, `mktemp -d`, and a staged copy of the repository
libraries. Everything runs in an out-of-repo `mktemp -d` staged at the **same directory depth** as the
repository, so the gate under test resolves its own libraries and fixtures exactly as the tracked one
does. The tracked library is never edited; its `sha256` is compared before and after (§11.4.84).

## Usage examples

```bash
sh scripts/gates/cm_instrument_trap_scan_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | `=== MUTATION PAIR VALID — T215 per-class assertions are load-bearing on the matchers ===` |
| `1` | `=== PAIR NOT DEMONSTRATED (<n> failed) ===` |
| `-` | **no environment/BLIND code** |

Three directions are exercised: direction 0 (unmutated staged copy → T215 must PASS), direction 1
(matcher disabled → T215 must FAIL on `bad_05` specifically), direction 2 (restore → PASS again).

## What a FAIL means, and the top three causes

1. **Direction 1 failed on the wrong fixture** — the flip is not attributable; the mutation is hitting
   more than the one matcher, usually because the staged copy did not resolve its libraries the way the
   tracked one does.
2. **Direction 0 or 2 failed** — the staged copy is not GREEN to begin with, so nothing downstream is
   evidenced.
3. **The tracked library changed** — the mutation wrote in place (§11.4.84 violation, not a result).

## Related scripts

- `scripts/gates/cm_instrument_trap_scan.sh` — the gate; `scripts/gates/lib/instrument_trap_scan.sh` — the library with the five matchers.
- `scripts/testing/anti_slop/us2_trap_scan_red.sh` — the RED test whose failures the mutation must move.
- `scripts/gates/cm_control_needle_required_mutation_test.sh` — the sibling proof for the needle rule that made class 3 unusable here.
- `Constitution.md` §1.1, §11.4.194(6)(d), §11.4.115(F), §11.4.201(7)(b), §11.4.84.

## Last verified

2026-12-05T04:25:00Z — read directly from `scripts/gates/cm_instrument_trap_scan_mutation_test.sh`
(lines 1–40 and the tail). Not executed here.
