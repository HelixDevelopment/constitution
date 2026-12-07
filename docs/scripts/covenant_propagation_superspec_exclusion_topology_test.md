# covenant_propagation_superspec_exclusion_topology_test.sh — the missing-submodule path must SKIP with 77, never PASS on a vacuous zero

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

The topology contract for `covenant_propagation_superspec_exclusion_test.sh`. It
builds a scratch clone **without** the two submodule carriers and requires:

- the test MUST exit `77`, and
- its **last line** MUST carry `reason=topology_unsupported`,
- and MUST NOT exit `0` on a vacuous zero.

It also asserts the opposite arm: with both carriers present, the needle runs and
the test exits `0`.

It ASSERTS one sentence: **when the fixture that makes a zero meaningful is
absent, the result is a reasoned SKIP, not a pass.**

## Prerequisites

- A git checkout of this repo with at least one commit (it clones from `HEAD`).
- `bash`, `git`, `mktemp`.

## Usage examples

```bash
bash scripts/gates/covenant_propagation_superspec_exclusion_topology_test.sh
echo "rc=$?"
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | the topology arm behaved as specified |
| `1` | an assertion failed |
| `2` | environment error — `mktemp`, `git clone`, `git checkout`, file copy, or a broken precondition (the scratch clone unexpectedly contains the toolkit carrier) |
| `77` | emitted **by the subject under test**, not by this script, when its submodules are absent |

The `77` is the artefact this test exists to pin. Its semantics (`automake`
convention: 77 = test skipped) collide with nothing else in this repo **except**
its own sibling — and with the opposite convention in
`covenant_propagation_third_party_hub_exclusion_test.sh`, which SKIPs at exit 0.
If you are building a runner, handle both and always read the `reason=` line.

## What a FAIL means, and the top three causes

1. **The subject exits 0 in the no-submodule topology.** That is the exact
   false-pass being prohibited: a vacuous zero reported as compliance.
2. **The subject exits 77 but omits `reason=topology_unsupported`.** A bare skip
   code is unreportable; the reason is what makes the gap enumerable (§11.4.118).
3. **`2` from a broken precondition** — the scratch clone already has the toolkit
   carrier checked out (usually because the clone step copied the working tree
   instead of checking out `HEAD`). Fix the clone, not the assertion.

## How §1.1 proves it is not decoration

Two arms, deliberately opposed: absent carriers must give `77 + reason`, present
carriers must give `0`. A subject that always returns `0` fails arm one; a subject
that always returns `77` fails arm two. Neither arm alone is sufficient, which is
why both live in one script.

## Control-needle aspect (§11.4.201(7)(b))

This script is the needle for its sibling's assertion (a). Its own guard is the
`grep -c` on the last line: an empty or unexpected last line fails the assertion
rather than being treated as "no reason needed". If you extend it, keep the
last-line convention — a runner that reads only the exit code cannot distinguish
a reasoned skip from a crash.

## Internal behaviour

`mktemp`s a work dir, clones the repo at `HEAD` into it, copies the subject under
test into the clone, asserts the precondition (no toolkit carrier present), runs
the subject, and evaluates exit status plus last line for each arm.

## Related scripts

- `covenant_propagation_superspec_exclusion_test.sh` — the subject.
- `covenant_propagation_third_party_hub_exclusion_test.sh` — the exit-0 SKIP
  variant this one is designed *not* to repeat.

## Last verified date

2026-12-04 (read against `scripts/gates/covenant_propagation_superspec_exclusion_topology_test.sh`).
