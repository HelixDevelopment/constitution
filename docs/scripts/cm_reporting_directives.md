# cm_reporting_directives.sh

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
- [Control needle (§11.4.201(7)(b))](#control-needle-1142017b)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-REPORTING-DIRECTIVES` for **§11.4.202**.

The reporting directives (`ISSUE` / `BUG` / `TASK`) turn a plain-language report into a **real, fully-populated,
fully-synced workable item**. This gate asserts **five** invariants that together prove the mechanism is present,
wired, functionally real (not a grep-only bluff — §11.4 / §11.4.108), decoupled (§11.4.28), and **structurally
incapable of faking a tracker push** (§11.4.10).

| # | Invariant |
| --- | --- |
| 1 | **PRESENCE** — the registry declares all three actions (`ISSUE` / `BUG` / `TASK`), each with a non-empty expansion; and the grammar declares the §11.4.202 **single-colon form** (`single_colon_form_regex` + `single_colon_registered_only`) |
| 2 | **ENGINE** — `report_item.sh` exists, is executable, and parses clean under **both** `bash -n` and `sh -n` (§11.4.67) |
| 3 | **DECOUPLING** — the engine carries **no** project literal (no hardcoded project name, device serial, track path or id prefix); every project-specific value arrives from the consumer-owned config (§11.4.28 / §11.4.177) |
| 4 | **FUNCTIONAL** — the lib is **sourced and run**: each of the three actions expands from the single-colon form **and** from the ` :: ` form; ordinary prose (`TODO:` / `FIXME:`) is a **NO-OP**, never an ASK; a **registered** single-colon token (e.g. §11.4.140 `NOTE:` / `CRITICAL:`) **does** expand; and a `\`-escaped directive stays literal |
| 5 | **NO-FAKED-PUSH** — the engine defines the honest SKIP reasons (`credentials_absent` / `tracker_client_absent`) and contains **no** path that reports a tracker PASS without executing a real command (§11.4.6 / §11.4.10) |

Invariant 4 is the load-bearing one: it sources the real library and drives the real expansion functions, which is
what separates a functional gate from a grep that merely confirms the words exist.

Invariant 5 is the one that keeps a report from being lost *or* laundered: a tracker with no credentials is
**SKIPPED with a machine-readable reason**, never reported as pushed.

## Prerequisites
- `bash`, `sh`, `grep`, `python3` (the registry is read with a YAML parser).
- `scripts/action_prefix_lib.sh`, `actions/registry.yaml` and `scripts/reporting/report_item.sh`.

## Usage examples
```bash
# the pre-build invocation, default paths
bash scripts/gates/cm_reporting_directives.sh

# point at a mutated library (how the mutation test isolates itself, §11.4.84)
bash scripts/gates/cm_reporting_directives.sh --lib /tmp/mutant/action_prefix_lib.sh

# mutated registry / engine
bash scripts/gates/cm_reporting_directives.sh --registry /tmp/mutant/registry.yaml
bash scripts/gates/cm_reporting_directives.sh --engine /tmp/mutant/report_item.sh

# FAIL / verdict lines only
bash scripts/gates/cm_reporting_directives.sh --quiet
```
Flags: `--lib <path>`, `--registry <path>`, `--engine <path>`, `--quiet`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | All five invariants hold. |
| `1` | At least one invariant FAILed. |
| `2` | **BLIND** — the control needle could not certify the presence detector (§11.4.201(7)(b)). Nothing is claimed: no PASS, no FAIL. |
| `64` | Usage error — unknown argument, or an override flag without its value. |

There is **no SKIP exit (3)** here: every input is a tracked artefact of the constitution itself, so an absent library,
registry or engine is the wiring defect this gate exists to catch — a **FAIL (1)**, not an honest absence the way an
absent consumer-owned `docs/Issues.md` is for the tracker gates. Exit `2` is reserved for BLIND and is emitted only
by the control needle; a bad command line exits `64` so it can never be mistaken for blindness. Do not report exit 1
here as "the gate was blind".

## Control needle (§11.4.201(7)(b))
Before any claim, the gate plants a known violation and confirms the shared presence detector sees it, then confirms
the detector goes negative once the violation is planted out. The needle builds its own **synthetic fixture**, never
a copy of the real registry: a needle coupled to the subject would report BLIND whenever the registry is genuinely
deficient, replacing a real FAIL with a false-positive refusal (§11.4.201(1)). It mutates only a file under `$TMPDIR`
— the real tree is never touched (§11.4.84). If the detector cannot be certified the gate exits `2`.

## Edge cases
- **Prose must be a NO-OP, never an ASK.** `TODO:` and `FIXME:` appear in ordinary English; treating them as
  clarify prompts would question every sentence. The single-colon form is **registered-action-only by
  construction**.
- **A registered token DOES expand.** `NOTE:` / `CRITICAL:` are §11.4.140 severity markers, so the escape hatch
  for prose cannot be "reject every single-colon token".
- **`\`-escaping keeps a directive literal** — the mechanism that lets a user write about a directive without
  triggering it.
- **Invariant 5 forbids a faked push structurally.** The gate looks for the absence of any path that emits a
  tracker PASS without a real command exit 0; the honest SKIP reasons must exist by name.
- **Invariant 4 is a RUNTIME check.** If the registry text looks right but the functional invariant fails, suspect
  the sourced library — a library that fails to load makes every expansion a NO-OP, which reads exactly like "the
  action is not registered".
- **Honest scope (§11.4.6).** A PASS proves the directive grammar is registered, functionally real and structurally
  unable to fake a push. It does **not** prove any tracker was reachable, that credentials exist, or that an
  imported item's content is correct — those stay §11.4.202's runtime obligations and the per-tracker gates.

## Internal behaviour
Parses the four overrides, runs the C0 control needle (synthetic fixture, §11.4.201(7)(b)), then reads the registry
via `python3` and runs invariants 1–5 in order. Invariant 4 sources `action_prefix_lib.sh` in a subshell and drives
the expansion functions against both accepted forms plus prose, registered-token and escaped-directive controls;
invariant 3 greps the engine against a closed literal denylist; invariant 5 checks for the two honest SKIP reason
names and for the absence of an ungated tracker-PASS path. Each prints a PASS/FAIL line; `--quiet` suppresses
passes. Exit 2 on an uncertified detector, exit 1 on any failure, else 0.

## Related scripts
- `scripts/action_prefix_lib.sh` — the §11.4.140 grammar invariant 4 drives.
- `scripts/reporting/report_item.sh` — the engine under test (and the §11.4.202 item-creation/sync/tracker-push
  machinery that `cm_feature_directive.sh` requires delegation to).
- `scripts/gates/cm_reporting_directives_mutation_test.sh` — the paired §1.1 mutation test; it mutates a library,
  registry and engine copy and proves the gate flips to exit 1, plus M7 which breaks the shared detector and proves
  the gate flips to exit 2 (the control needle is load-bearing, not decorative).
- Docs: `docs/scripts/action_prefix_lib.md`.

## Last verified
2026-12-06 — the five invariants, the prose/registered/escaped controls, the C0 control needle, flags and the
0/1/2/64 exit contract read from `scripts/gates/cm_reporting_directives.sh` (238 lines) in this worktree;
baseline `bash scripts/gates/cm_reporting_directives.sh` exit 0 and mutation test 8/8 GREEN at 2026-12-06T22:46Z.
