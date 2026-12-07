# test_multitrack_excluded_aliases.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [How to run](#how-to-run)
- [What it asserts](#what-it-asserts)
- [Exit codes](#exit-codes)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.187(4) / §11.4.6 / §11.4.201(7)(a) / §1.1
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_excluded_aliases.sh`

## Overview

Proves the machine-readable `excluded_aliases:` engine key. Before it existed, the
engine read exactly one alias-policy scalar (`conductor:`); a consumer that wanted
to exclude further aliases could say so only in prose comments, which the engine
cannot read — so a documented-as-excluded alias was still positionally mapped onto
a track. Policy must be READ, never inferred.

## Prerequisites

- `bash`, `awk`, `mktemp`.
- Hermetic: fixtures and config live under a fresh `mktemp -d`.

## How to run

```text
test_multitrack_excluded_aliases.sh
```

No arguments, no environment inputs, no RED_MODE switch.

## What it asserts

- **(A) zero change when the key is absent** — the load-bearing compatibility
  requirement: every existing config must resolve byte-identically.
- **(B) parser shapes** — flow list, bare list and block form are all accepted;
  quotes and trailing comments are stripped; matching is **whole-alias only**, so
  `claude10` being listed does not exclude `claude1` (§11.4.201(7)(a), the
  carrier-vs-thing trap).
- **(C) an excluded alias resolves to STAY-HOME (rc 10)** exactly like the
  conductor, **and** is filtered out of the positional map so it does not shift
  every later alias onto the wrong track.
- **(D) §1.1 paired mutation** — dropping the exclusion filter from the positional
  list re-introduces the off-by-one, proving the filter is load-bearing rather
  than decorative.

## Exit codes

`0` iff every case passed.

## Edge cases and failure modes

- **Case (A) is the one that protects existing consumers.** If it ever fails,
  every host without the key changes behaviour — treat it as a release blocker,
  not a cosmetic assertion.
- The off-by-one in (C)/(D) is the real-world symptom to look for: with two
  excluded-but-unfiltered aliases, tracks silently shift by two positions and
  nobody notices until two tracks write the same checkout.
- Writes only under its own temp dir, removed on exit.

## Related scripts

- [`multitrack_config.sh`](multitrack_config.sh) — the parser
  (`mt_config_excluded_aliases`).
- [`multitrack_resolve_worktree.sh`](multitrack_resolve_worktree.sh) — the
  consumer that must filter before positional mapping.

## Last verified

2026-12-04 — the four asserted properties and the whole-alias matching rule
re-read from the working tree.
