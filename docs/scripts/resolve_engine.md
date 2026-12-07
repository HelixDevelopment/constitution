# resolve_engine.sh — locate the skill-activation engine, in either mode

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:02:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Answers one question so that the host-level command works on every kind of project: **where is the
skill-activation engine?** A project that vendors the constitution submodule and a project that does not
must both get a working command — or, when the engine is genuinely unreachable, an honest, loud refusal.
Never a silent no-op, because a command that does nothing is indistinguishable from one that ran and
found nothing.

The resolution order is explicit and first-hit-wins: `$HELIX_SKILL_ENGINE` (always wins) →
`<cwd>/constitution/scripts/skill_activation` → any ancestor of `<cwd>` with that path →
`$HELIX_CONSTITUTION_DIR/scripts/skill_activation` → `~/.claude-shared/constitution-path` → the
documented host fallback → not found.

## Prerequisites

`bash`. An engine directory is recognised by the presence of a **readable** `skill_activate.sh`; a
directory that merely exists does not count.

## Usage examples

```bash
engine="$(bash scripts/skill_activation/resolve_engine.sh)" || exit $?
bash "$engine/skill_activate.sh" list
HELIX_SKILL_ENGINE=/opt/constitution/scripts/skill_activation \
  bash scripts/skill_activation/resolve_engine.sh
```

It prints the engine directory on stdout and exits `0`; exit `3` when unresolved.

## Edge cases

**Exit `3` is reserved for "engine absent"** and is deliberately distinct from `1` (an operation
failed). A caller can therefore degrade honestly on `3` — announce that the dynamic engine is
unavailable and fall back to the static catalogue — without mistaking a genuine failure for absence.

**The ancestor walk terminates at `/`.** The loop breaks when the directory equals `/`, so a cwd deep in
an unrelated tree cannot walk into a filesystem-wide search.

**An explicit override is not validated further.** `$HELIX_SKILL_ENGINE` wins if it holds a readable
`skill_activate.sh`; if it does not, resolution simply continues to the next candidate rather than
failing, which keeps a stale exported variable from disabling the command entirely.

**A relative path in `~/.claude-shared/constitution-path` is the operator's problem, not the script's.**
The file holds one path and is read literally.

## Internal behaviour

`_try()` is the single predicate: it prints the candidate and exits `0` when `$1/skill_activate.sh` is
readable, and returns otherwise. The six candidates are attempted in the documented order, with the
ancestor loop as the only iterative step, and the final `exit 3` is the honest "not found" answer.

## Related scripts

`skill-activate-wrapper.sh` (the host-level entry point that consumes this resolution) ·
`skill_activate.sh` (the engine being located) · `skill_activation_lib.sh`.

## Last verified

2026-11-04.
