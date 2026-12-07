# skill-activate-wrapper.sh — host-level, project-agnostic `skill-activate` entry point

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T10:04:00Z |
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

The command an operator actually types. It works in the three modes that matter: **A** the project
vendors `constitution/` (full dynamic activation), **B** the project does not but a host checkout is
found (full dynamic activation), and **C** the engine is genuinely unreachable (honest, loud
degradation).

It operates on the **invocation directory** and hardcodes no project path; the host fallback is
configurable, so nothing project-specific is wired into shared tooling.

This file is also the **single source of truth** for the host-level wrapper, which was a root-caused
defect: before it existed, the deployed `~/.claude-shared/bin/skill-activate` had no tracked source in
this repository at all — it worked on one host only because someone had hand-installed it once, which
contradicted the mechanism's own documented promise that a project without the submodule still gets a
working command. `register.sh` now installs a byte-identical copy on every constitution pull that
touches the skill, in the same belt-and-suspenders pattern the multitrack mechanism uses.

## Prerequisites

`bash`. The wrapper cannot depend on the constitution to find the constitution, so its resolution step
is self-contained rather than sourcing the engine's own helper.

## Usage examples

```bash
skill-activate list
skill-activate status
skill-activate activate my-skill
HELIX_CONSTITUTION_DIR=/opt/constitution skill-activate list
```

## Edge cases

**Mode C is loud and specific.** When no engine can be located, the wrapper says so and exits `3` — it
never prints nothing and exits `0`, which would be indistinguishable from an empty catalogue.

**Never hand-edit the installed copy.** It is overwritten by the next constitution pull that touches the
skill; changing behaviour means editing this tracked file.

**The invocation directory, not the script's directory, is the project.** A wrapper that resolved from
its own location would operate on whatever project happens to contain the tooling.

**An exported `HELIX_CONSTITUTION_DIR` changes mode B's answer, not mode A's.** A vendored submodule in
the cwd still wins, so a stray host setting cannot redirect a self-contained project.

## Internal behaviour

`_resolve()` implements the mode ladder: the explicit override, the in-project submodule, the ancestor
walk, the operator-configured host checkout, the `~/.claude-shared/constitution-path` file, and the
documented host fallback. On a hit it delegates to the located `skill_activate.sh` with the original
arguments; on no hit it prints the mode-C diagnostic and exits `3`. Argument handling is a pass-through,
which is what keeps the wrapper's surface identical to the engine's.

## Related scripts

`resolve_engine.sh` (the same resolution logic, available to other callers) · `skill_activate.sh` (the
engine) · `constitution/skills/skill-catalog/register.sh` (installs the byte-identical host copy) ·
`test_skill_activation.sh` (exercises mode C explicitly).

## Last verified

2026-11-04.
