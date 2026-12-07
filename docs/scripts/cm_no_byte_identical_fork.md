# cm_no_byte_identical_fork.sh — user guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:31:36Z |
| Status | active |
| Status summary | Implements the byte-identical half of §11.4.251; reports every duplicate content group outside declared legitimate-duplicate paths |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Configuration (consumer DATA — §11.4.35)](#configuration-consumer-data-11435)
- [Edge cases and honest boundaries](#edge-cases-and-honest-boundaries)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)


## Overview

§11.4.251 forbids maintaining the same code as two near-identical copies that differ only
in configuration, in place of ONE code copy plus a role-as-data-pack. The copies drift, one
gets patched and the other does not, and the drift becomes an unowned defect surface.

The mechanically decidable core is byte-identity: two tracked source files under the same
scan root must not be byte-identical above a real-content size floor. The gate hashes every
candidate once and reports each SHA-256 group with two or more remaining paths, naming every
path so a three-way fork is reported once rather than as three pairs.

**What this gate cannot do, stated on every verdict:** near-identical forks that differ in a
hostname or a flag value are NOT caught. Deciding those needs a judgement about which bytes
are configuration, and a gate that guessed would either refuse correct code or wave the real
fork through. That half stays §11.4.142 / §11.4.194 review territory.

## Prerequisites

- bash 4+, coreutils and grep. `cm_no_byte_identical_fork` additionally needs
  `sha256sum`/`shasum` and `find`; `cm_mandatory_translation_review` needs `python3`
  for the syntax check only (absent → BLIND, never PASS).
- No credentials, no network, no engine binary: every one of these gates is read-only.
- Optional: git, for the tracked-file check in `cm_session_resumption_file_present`
  (skipped outside a work tree).

## Usage

```
scripts/gates/cm_no_byte_identical_fork.sh [--root DIR]
```

Exit contract shared by all four gates: `0` PASS · `1` FAIL · `2` BLIND (an input the gate
cannot read) · `3` SKIP (declared disabled — never a fabricated PASS) · `64` usage error.
Every run prints a machine-readable `VERDICT:` line first, then one line per finding.

## Configuration (consumer DATA — §11.4.35)

| Variable | Default | Meaning |
| --- | --- | --- |
| `CM_FORK_SCAN_ROOTS` | `scripts` | space-separated repo-relative roots; `-` = honestly disabled (SKIP) |
| `CM_FORK_MIN_BYTES` | `200` | content floor; smaller files are trivially identical and are not a fork claim |
| `CM_FORK_EXCLUDE_RE` | tests / fixtures / testdata / `__pycache__` / vendor / third_party / node_modules / .git | ERE of legitimate duplicate paths |
| `CM_FORK_ALLOWLIST` | none | file of extra exempt path prefixes, one per line, each with a reason after a tab |

No project path is hardcoded: every location is consumer data with a sensible default, so
the gate travels to any incorporating project unchanged.

## Edge cases and honest boundaries

- **Legitimate copies are excluded by a declared, reviewable regex** — never a silent
  skip. Test fixtures, recorded evidence, vendored trees and build caches are the shapes
  that are routinely identical on purpose.
- **The false-positive guard matters more than the detector here:** two files differing only
  in one configuration line MUST NOT be flagged, and the mutation test asserts exactly that.
- **A declared scan root that does not exist is a FAIL**, not a clean scan over nothing.
- **Zero candidate files is BLIND** (exit 2): a scan that inspected nothing looks exactly
  like a clean tree and must not report as one.
- **A file that vanishes mid-scan** (a concurrent generator removing it) makes the scan
  incomplete → BLIND, not a confident PASS over a partial corpus.
- **`CM_FORK_SCAN_ROOTS=-`** is an honest SKIP (exit 3).

## Internal behaviour

Read-only on the tree, scrubbing to `mktemp -d` and removing it on exit. Candidates are
enumerated per root with `find` on source extensions above the content floor, filtered by
the exclusion ERE, then hashed with `sha256sum` (hash failures are recorded, not ignored).
Groups are derived by sorting on the hash; allowlisted paths are dropped from a group before
it is judged, so a group is a fork only if two or more real paths remain. Exit contract:
0 PASS · 1 FAIL · 2 BLIND · 3 SKIP · 64 usage.

## Related scripts

- `scripts/gates/cm_no_byte_identical_fork_mutation_test.sh` — the paired §1.1 test:
  golden-good, three control needles (near-identical pair, tests/fixtures copies, allowlisted
  pair) and mutations for byte-identity, withdrawn allowlist, missing scan root, empty corpus.
- `scripts/gates/cm_near_duplicate_source_check.sh` — where such a gate exists, the
  near-identical half is that review-assist territory, not this gate's.
- `§11.4.28` — the decoupling rule that makes role-as-data-pack the correct resolution.

## Last verified date

2026-12-06 — verified by running the gate on this tree (PASS) and running its paired
mutation test (all cases behaved).
