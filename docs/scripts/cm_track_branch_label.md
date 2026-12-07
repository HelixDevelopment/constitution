# cm_track_branch_label.sh — the §11.4.182 label guard actually validates the alias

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

Asserts four invariants over the shipped §11.4.182 PreToolUse guard hook and its
reference labeler:

1. **PRESENCE+EXEC** — `guard-track-branch-label.sh` and `track_branch_label.sh`
   exist, are readable, and are executable.
2. **PARSEABILITY** (§11.4.67) — both parse clean under `bash -n`.
3. **DOC** (§11.4.18) — `docs/scripts/guard-track-branch-label.md` exists and is
   non-empty.
4. **ALIAS-VALIDATION — behavioural, load-bearing** — drives the REAL hook (not a
   grep of the source) and proves it validates the alias field:
   (a) a format-valid label whose alias provably disagrees with a known live
   alias is BLOCKED (exit 2); (b) the matching-alias label is ALLOWED (exit 0);
   (c) an honest `?` label with the live alias unknown is ALLOWED (exit 0).

The invariant in one sentence: **the label hook must reject a stale alias and
must not over-block an honest unknown.**

## Prerequisites

- The hook and labeler installed in the repo's hook path
  (`.claude/hooks/guard-track-branch-label.sh`, `scripts/multitrack/track_branch_label.sh`).
- The §11.4.18 convention doc present.
- `bash`.

## Usage examples

```bash
bash scripts/gates/cm_track_branch_label.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | PASS — labeler+hook present/exec/parseable, doc present, hook validates the alias field |
| `1` | FAIL — see the violations printed above the verdict line |
| `2` | environment error |
| `3` | (internal only) a sub-check propagated a refusal code; not part of the documented verdict set |

The verdict lines are the stable contract: `✅ CM-TRACK-BRANCH-LABEL: PASS — …`
on success and `❌ … FAIL — see violations above` on failure.

## What a FAIL means, and the top three causes

1. **The hook exists but does not validate the alias.** It accepts a label whose
   alias disagrees with the live one — the exact stale-`claude4`-while-live-
   `claude3` defect §11.4.182 closes. This is checked *behaviourally* precisely
   so a source grep cannot satisfy it.
2. **The hook over-blocks.** A matching-alias label, or an honest `?` with the
   live alias unknown, is refused. That is a §11.4.201(1) false-positive refusal
   and is reported the same severity as under-blocking.
3. **Presence/parse/doc.** Hook or labeler missing, not executable, `bash -n`
   dirty, or the convention doc empty. Fix the artifact, not the gate.

## How §1.1 proves it is not decoration

The paired mutation test edits the hook so the alias comparison always returns
"match", then requires this gate to FAIL — proving check 4 is genuinely driving
the real hook rather than reading a file. A gate that still PASSes after that
mutation is unvalidated instrumentation (§11.4.115(F)); report it.

## Control-needle aspect (§11.4.201(7)(b))

Check 3 is a presence check, and presence is not behaviour — that is why the
behavioural check 4 exists and why a PASS requires both. If the "blocked" probe
never actually runs the hook (wrong path, non-executable), the expected-block
assertion would fail rather than pass, so the gate fails closed. Keep that
ordering if you edit it: run the probe, then assert on its exit status.

## Internal behaviour

Locates hook + labeler from the repo root, `bash -n`s both, checks the doc, then
builds a throwaway fixture that supplies a known live alias and invokes the hook
with three labels (stale-alias, matching-alias, unknown-alias), asserting exit 2,
0, 0 in that order. Counts failures and prints one verdict.

## Related scripts

- `docs/scripts/guard-track-branch-label.md` — the convention doc this checks for.
- `cm_agent_type_label.sh` — the sibling label gate (`T<N>-<branch>-<model>-<effort>` agent types).
- `scripts/multitrack/track_branch_label.sh` — the reference labeler.

## Last verified date

2026-12-04 (read against `scripts/gates/cm_track_branch_label.sh`, 203 lines).
