# cm_feature_directive.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-FEATURE-DIRECTIVE` for **§11.4.213**. The `FEATURE` research-scheduling directive turns a plain-language
feature description into a **scheduled** (never synchronously executed) deep research + implementation-planning
effort.

This gate asserts **six** invariants proving the mechanism is present, wired, functionally real (not a
grep-only bluff — §11.4 / §11.4.108), decoupled (§11.4.28), delegates rather than reimplements the §11.4.202
item-creation / sync / tracker-push machinery, and is framed as **scheduling**.

| # | Invariant |
| --- | --- |
| 1 | **PRESENCE** — the registry declares the `FEATURE` action with a non-empty expansion; the §11.4.202 single-colon form is *registered-only* (shared with `BUG` / `TASK` / `ISSUE`; re-asserted here so the gate is self-contained). |
| 2 | **ENGINE** — `schedule_feature_research.sh` exists, is executable, and parses clean under **both** `bash -n` and `sh -n` (§11.4.67). |
| 3 | **DECOUPLING** — the engine carries **no** project literal (no hardcoded project name, device serial, track path or id prefix); every project-specific value arrives from the consumer-owned config (§11.4.28 / §11.4.177). |
| 4 | **FUNCTIONAL** — the lib is *sourced and run*: `FEATURE` expands from the single-colon form **and** from the ` :: ` form; lowercase prose (`feature: …`) is a **NO-OP**, never an ASK, because action tokens are UPPERCASE-only per the shared §11.4.140 grammar. |
| 5 | **SCHEDULING-NOT-SYNCHRONOUS** — the registry's `FEATURE` expansion text explicitly frames the directive as *scheduling* work for the autonomous loop to execute later, never as inline synchronous execution. |
| 6 | **DELEGATION-NOT-REIMPLEMENTATION + DURABLE QUEUE** — the engine invokes the **same** `report_item.sh` engine (never a duplicate tracker-push / DB-write implementation) **and** appends scheduled requests to the durable `docs/requests/feature_queue.md` queue, so a request is never dropped. |

Invariant 4 is the load-bearing one and the one a grep-only gate would fake: it sources the real library and
runs the real expansion.

## Prerequisites
- `bash`, `sh`, `python3` (the registry is read with a YAML parser).
- `scripts/action_prefix_lib.sh` (the §11.4.140 grammar), `actions/registry.yaml`, and
  `scripts/reporting/schedule_feature_research.sh`.

## Usage examples
```bash
# the pre-build invocation, default paths
bash scripts/gates/cm_feature_directive.sh

# point at a mutated library (how a mutation test isolates itself, §11.4.84)
bash scripts/gates/cm_feature_directive.sh --lib /tmp/mutant/action_prefix_lib.sh

# mutated registry / engine
bash scripts/gates/cm_feature_directive.sh --registry /tmp/mutant/registry.yaml
bash scripts/gates/cm_feature_directive.sh --engine /tmp/mutant/schedule_feature_research.sh

# FAIL / verdict lines only
bash scripts/gates/cm_feature_directive.sh --quiet
```
Flags: `--lib <path>`, `--registry <path>`, `--engine <path>`, `--quiet`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | All six invariants hold. |
| `1` | At least one invariant FAILed. |
| `2` | Usage error — unknown argument. |

There is **no BLIND exit**: every input is a tracked artefact of the constitution itself, so a missing library,
registry or engine is the wiring defect the gate exists to catch — a **FAIL (1)**, not an undecidable read.
Exit 2 is your command line only. Do not report exit 1 here as "the gate was blind"; the six named lines say
which invariant broke.

## Edge cases
- **Invariant 4 is a RUNTIME check.** If the gate suddenly reports a functional failure where the registry text
  looks correct, suspect the sourced library rather than the YAML — a library that fails to load makes every
  expansion a NO-OP, which reads exactly like "the form is not registered".
- **Lowercase prose must be a NO-OP, not an ASK.** `feature: …` in ordinary prose is not a directive; treating
  it as an ASK would question every sentence (§11.4.202's grammar note).
- **Invariant 6 forbids a second tracker-push path.** A convenient duplicate implementation would create two
  divergent push behaviours — a bluff surface — so the gate requires delegation to `report_item.sh`.
- **The durable queue is part of the assertion.** A scheduled request that exists only in a log line is a
  dropped request; `docs/requests/feature_queue.md` is what makes it durable.
- **Honest scope (§11.4.6).** A PASS proves the directive is registered, functional and scheduled. It does not
  prove any scheduled research actually completed — that is §11.4.197's completion mandate on the created item.

## Internal behaviour
Parses the four overrides, reads the registry (via `python3`), then runs invariants 1–6 in order. Invariant 4
sources `action_prefix_lib.sh` in a subshell and drives the expansion functions against the two accepted forms
plus a lowercase-prose control; invariant 3 greps the engine against a closed literal denylist; invariant 6
greps for the `report_item.sh` invocation and for the queue append. Each prints a PASS/FAIL line; `--quiet`
suppresses PASS lines. Exit 1 on any failure, else 0.

## Related scripts
- `scripts/action_prefix_lib.sh` — the §11.4.140 grammar the functional invariant drives.
- `scripts/reporting/schedule_feature_research.sh` — the engine under test.
- `scripts/reporting/report_item.sh` — the §11.4.202 engine invariant 6 requires it to delegate to.
- `scripts/gates/cm_feature_directive_mutation_test.sh` — the paired §1.1 mutation test; it mutates a library /
  registry / engine copy and proves the gate flips to exit 1.
- Docs: `docs/scripts/action_prefix_lib.md`.

## Last verified
2026-12-04 — the six invariants, flags and exit contract read from `scripts/gates/cm_feature_directive.sh`
(193 lines) in this worktree.
