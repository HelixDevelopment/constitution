# lib_control_needle.sh — judge a RECORDED control result: does this certification actually certify the zero?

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
- [What a failure means, and the top three causes](#what-a-failure-means-and-the-top-three-causes)
- [How §1.1 proves it is not decoration](#how-11-proves-it-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

The E4 control-result **evaluator** (T219, FR-005 / FR-006). It answers one
question about a null finding: *does the recorded certification attached to it
actually certify the zero?*

It reads the recorded E4 artifact
`{needle, needle_hits, query_class_match, needle_command}` that a producer writes
alongside a null finding, and returns `SIGHTED` or `BLIND` with a reason.

It is deliberately **not** a second copy of the live pattern/target scanner. That
layer belongs to `chain_control_needle.sh` (`cn_pattern_class`, `cn_needle_covers`,
`cn_count`), which this file SOURCES rather than forking (§11.4.251 — a second,
drifting copy of the ERE-dialect classifier is precisely the bug that classifier
exists to catch).

The division is worth stating plainly:

- `chain_control_needle.sh` — **live**: run a needle now over real targets.
- `control_needle.sh` (this) — **recorded**: judge a needle result written earlier.

## Prerequisites

POSIX `sh`, and `grep` via `chain_control_needle.sh`. No `sed`, no `awk` — fields
are extracted with shell parameter expansion on purpose (a greedy `sed 's/.*"k".../'`
binds to the LAST occurrence of a key on the line; `${v#*"k":}` always takes the
FIRST).

## Usage examples

```sh
. constitution/scripts/gates/lib/control_needle.sh

# the honest form: RUN the needle and DERIVE query_class_match, don't assert it
cn_record_live out.json "$grep_flags" "$needle" "$query" "$target"...

cn_evaluate out.json                 # -> SIGHTED|BLIND + reason
cn_assert_same_path out.json "$certified_query_command"

# self-test
sh constitution/scripts/gates/lib/control_needle.sh --selftest
```

## Exit-code contract

It is sourced, so the contract is per-function return values:

| Return | Function | Meaning |
| --- | --- | --- |
| `0` | `cn_evaluate` | `SIGHTED` — the certification certifies the zero |
| `1` | `cn_evaluate` | `BLIND` — it does not (needle found nothing, or the classes do not cover) |
| `0` | `cn_assert_same_path` | the needle ran through the same path as the certified query |
| `1` | `cn_assert_same_path` | different command string, dialect or redirection — crossed different layers, certifies nothing |
| `0` | `cn_record` / `cn_record_live` | the record was written |

There is no SKIP and no BLIND exit code: `BLIND` is a *printed verdict* with
return `1`. A caller must therefore propagate that `1` — mapping it to its own
`2` (BLIND) is right; mapping it to `0` re-creates the false-null.

## What a failure means, and the top three causes

1. **`needle_hits=0`** — the instrument did not find what it was told is present,
   so its zero for the query says NOTHING. Printed verbatim as
   `BLIND needle_hits=0 — …`.
2. **`query_class_match` false** — the needle exists but is of a different query
   class than the certified query (for example a bare literal needle certifying a
   dialect-dependent alternation query). It proves only the layers a bare literal
   crosses.
3. **`cn_assert_same_path` returns 1** — the needle and the query ran through
   different commands. The measured case: `grep -q X f | head -1` reports the
   PAGER's status, so a needle run without the pipe and a query run with it are
   not the same instrument even though the pattern is identical.

Every field is REFUSED when absent or unparseable: a missing `needle_hits` is
never defaulted to a hit, and an unreadable control result is `BLIND`, never
`SIGHTED`.

## How §1.1 proves it is not decoration

`sh scripts/gates/lib/control_needle.sh --selftest` runs `cn_e4_selftest`, which
exercises the SIGHTED / BLIND / absent-field / wrong-class paths. On top of that,
`cm_control_needle_required.sh` is the gate that requires callers to *have* a
recorded needle at all, with its own paired mutation.

## Control-needle aspect (§11.4.201(7)(b))

This library *is* the control-needle aspect, applied to a recorded artifact rather
than a live run. Its own guard is the refusal discipline above: the quiet zero of
a broken instrument and the quiet zero of a clean artifact are indistinguishable,
so only a positive certification counts. When extending it, keep `cn_record`
producing a record that `cn_evaluate` can *refuse* — a recorder that always emits
a passing shape makes the evaluator decorative.

## Internal behaviour

`cn_record` writes the artifact from caller-supplied values verbatim;
`cn_record_live` runs the needle through `cn_count` and derives
`query_class_match` from `cn_needle_covers`, so neither field is a claim the
caller simply asserted; `cn_evaluate` parses and decides; `cn_assert_same_path`
compares the recorded needle command against the certified query command.

## Related scripts

- `lib/chain_control_needle.sh` — the live scanner this sources.
- `cm_control_needle_required.sh` — the gate mandating a recorded needle.
- `lib/covenant_propagation_engine.sh` — the other consumer of the same idea.

## Last verified date

2026-12-04 (read against `scripts/gates/lib/control_needle.sh`).
