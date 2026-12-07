# agent_wiring_verdict.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.201(1)(6) / §11.4.108 / §11.4.107(10) / §11.4.115(F)
**Scope:** §11.4.18 companion doc for `constitution/scripts/lib/agent_wiring_verdict.sh`

## Overview

The ONE classifier for agent-wiring outcomes, used by `scripts/post_update_hook.sh`.
It answers a three-valued question with evidence instead of the pre-fix two-valued
"warning or nothing": did the wiring happen (`PASS`), can it not happen on this host
for a named external reason (`EXTERNAL`), or did the repository's own wiring not happen
(`DEFECT`)?

It exists because the stack-conflict audit's SC-09 row measured every wiring failure
being downgraded to a WARNING while the hook still printed "completed successfully" —
a guard that could not fail (§11.4.201).

## Prerequisites

Sourced, not executed. Requires `CONST_DIR`, `HOME`, `git` (for the tracked-at-HEAD
question) and optionally `HELIX_AGENT_PLATFORMS_FILE`. Pure functions; no writes.

## Usage examples

```bash
. scripts/lib/agent_wiring_verdict.sh
_agent_wiring_classify_extensions 0     # -> PASS
_agent_wiring_classify_extensions 1     # -> DEFECT
_agent_wiring_classify_extensions 4     # -> EXTERNAL (no platform) | DEFECT (platform present)
_agent_wiring_classify_plugins 1 "$installer_output"
_agent_wiring_missing_mechanism scripts/skill_activation/skill_activate.sh
_agent_platform_present && echo present || echo absent
```

## Edge cases

* `rc=4` (BLIND) is EXTERNAL only when `platforms.tsv` shows NO platform installed; with
  a platform installed it is a self-contradiction and therefore a DEFECT.
* The external `claude` CLI absence is recognised from the installer's OWN line, never
  inferred from an exit code alone.
* A mechanism HEAD tracks but the checkout lacks is `MISSING-DEFECT` (broken checkout);
  one HEAD never tracked is `MISSING-EXTERNAL` (a minimal subset or a fixture); an
  undeterminable answer (not a git repository) is also EXTERNAL, because a defect fired
  on a guess is a false refusal.
* `detect_dirs` is split on `;` without touching `IFS`, and `~` is expanded from `HOME`.

## Internal behaviour

`_agent_mechanism_tracked` asks `git cat-file -e HEAD:<path>` (never the working tree),
which distinguishes "should be here and is not" from "was never here".
`_agent_platform_present` reads the same `platforms.tsv` the installer reads, so "no
platform" is a measured fact.

## Related scripts

`../post_update_hook.sh` (the only consumer) ·
`../agent_extensions/install_agent_extensions.sh` (its `platforms.tsv` and exit codes) ·
`../../tests/lib/test_agent_wiring_verdict.sh` (the both-direction suite)

## Last verified

2026-12-05 — `tests/lib/test_agent_wiring_verdict.sh` GREEN (15 assertions, N=3 per
case, control needle proving all three verdicts are reachable).
