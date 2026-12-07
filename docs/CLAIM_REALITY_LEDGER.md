# Claim-vs-reality ledger — every capability this repository advertises

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T09:00:00Z |
| Status | active |
| Anchor | §11.4.266 (claim-vs-reality ledger: every ADVERTISED capability is a row, typed from the closed bluff-type vocabulary) |
| Advertised surface | the README.md badge row (the first `shields.io/badge/` line); static badges declared in `config/static_badges.list` are outside the claim set |
| Gate | `scripts/gates/cm_claim_reality_ledger_complete.sh` (CM-CLAIM-REALITY-LEDGER-COMPLETE, §11.4.266) |
| Measured on | `main`, revision 1 of this file |

## Table of contents

- [1. What this file is, and what it is not](#1-what-this-file-is-and-what-it-is-not)
- [2. The ledger](#2-the-ledger)
- [3. Known weight of each type in this repository](#3-known-weight-of-each-type-in-this-repository)
- [4. Provenance](#4-provenance)


## 1. What this file is, and what it is not

§11.4.266 keys a ledger on what the project **advertises**, not on what it knows it has: a
feature-keyed coverage ledger cannot see a claim that has no feature row behind it. The README badge
row is this repository's compact advertised surface — nine derived badges, each a public claim about
the tree — so each badge is one row below.

Each row names the **bluff type** the claim could turn into, from the closed seven-member vocabulary
of §11.4.266(B), a **severity**, and the **challenge** that would catch the claim going false. A
challenge is a repository path that exists (the gate asserts that) — today mostly the computer or the
gate that produces and cross-checks the badge value.

Honest boundary (§11.4.6): a row with a challenge path is **not** a passing challenge. §11.4.266(D)
additionally requires a fresh, candidate-fingerprinted PASS verdict per row; no verdict store exists
in this repository yet (`CON-642` carries the missing retest evidence), so this ledger records each
claim's challenge and its risk class and claims nothing about a live verdict.

## 2. The ledger

| Claim (README badge) | Advertised on | Bluff type | Severity | Challenge (repository path) | Tracker item |
| --- | --- | --- | --- | --- | --- |
| Version | README badge row | doc-vs-code-drift | major | scripts/badges/compute_badges.sh | - |
| Anchors | README badge row | doc-vs-code-drift | major | scripts/badges/compute_badges.sh | - |
| Groups | README badge row | doc-vs-code-drift | minor | scripts/badges/compute_badges.sh | - |
| Gates | README badge row | coverage-theater | critical | scripts/gates/gate_ledger.sh | - |
| Mutation | README badge row | coverage-theater | critical | scripts/gates/gate_ledger.sh | - |
| Progressive | README badge row | doc-vs-code-drift | major | scripts/badges/compute_badges.sh | - |
| Submodules | README badge row | green-but-broken | critical | scripts/gates/cm_dependency_pointer_preflight_fail_closed.sh | - |
| Twins | README badge row | config-present-but-unwired | major | scripts/formats_export_lib.sh | - |
| Readiness | README badge row | green-but-broken | critical | scripts/gates/cm_production_readiness_gauge.sh | - |

## 3. Known weight of each type in this repository

The Submodules row carries the `green-but-broken` type because §11.4.196(F) is measured on this
tree: the badge compares declared against linked gitlinks, never initialisation, and
`docs/services/CAPABILITY_MATRIX.md` §4 records 0 of 27 submodules initialised while that badge is
green. The row is recorded, not hidden; the challenge named above is the pointer preflight that
would catch an unfetchable or absent dependency, and `CON-644` carries the missing
capability→submodule resolution gate.

## 4. Provenance

The advertised set is read from `README.md` at run time by the gate, never copied here; a badge added
to the README without a row, or a row whose badge no longer exists, FAILs the gate. The risk classes
and challenges above were assigned by reading each badge computer's own `Source:` line in
`docs/BADGES.md` and the files named in the Challenge column.
