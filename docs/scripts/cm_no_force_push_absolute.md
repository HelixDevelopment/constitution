# cm_no_force_push_absolute.sh — user guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-08T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What it does NOT check](#what-it-does-not-check)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related](#related)
- [Last verified](#last-verified)

## Overview
`CM-NO-FORCE-PUSH-ABSOLUTE` closes the two ways §11.4.113's absolute ban on force-pushing can
be lost without anyone noticing: the interactive intercept
`scripts/hooks/guard-forbidden-commands.sh` silently losing one of the spellings (`--force`, `-f`,
`--force-with-lease`, `--mirror`, `+<refspec>`), and a ROUTINE-PATH script baking a force-push into
project tooling — the shape the intercept never sees, because the guard is consulted for tool
calls, not for what the project's own wrappers run.

## Prerequisites
`bash`, `git`, `python3`, `mktemp`; the intercept
`scripts/hooks/guard-forbidden-commands.sh` present and executable.

## Usage
```bash
bash scripts/gates/cm_no_force_push_absolute.sh [--repo DIR] [--guard FILE] [--quiet]
```
Exit `0` PASS, `1` FAIL (a missing spelling, a missing authorization statement, or a routine-path
force-push line named `path:line`), `2` BLIND.

## What it does NOT check
A text scan proves no routine-path SOURCE line spells a force-push. It cannot prove a script
never force-pushes through a variable (`git push $FLAGS`), an alias, or a downloaded binary; that
residual is covered by the interactive guard and §11.4.41's audit artefact, not by this gate.
Excluded corpora are declared in the gate header (`submodules/`, `scripts/gates/`, `tests/`,
`test_*` / `*_test.*` / `*_mutation_test.*`): they exist to reproduce and detect the forbidden
text, so a matching line there is a CARRIER (§11.4.201(7)(a)), and comment lines never count.

## Edge cases
* `git push --mirror` was a REAL hole when this gate landed: the intercept had no `--mirror`
  clause, so a mirror push (which force-updates AND deletes remote refs) passed. The gate failed
  on it and the INTERCEPT was fixed at root cause — the gate was not narrowed.
* The refspec class is asserted the way the intercept spells it (`\+[^[:space:]]` inside an
  already push-narrowed clause); demanding a literal `+refs` would report a real block as a hole —
  a measuring error, not a finding (§11.4.201(6)).
* A commented force-push is a carrier and must NOT fail the gate (false-positive guard).
* A non-executable intercept FAILs: nothing invokes it.

## Internal behaviour
One embedded Python comparator with two rule sets — `CODE_RULES` (command shapes, matched
against routine-path source lines) and `GUARD_RULES` (the spellings the intercept's patterns use).
Both the real run and the needle call the same code. Read-only on the measured tree.

## Related
`scripts/hooks/guard-forbidden-commands.sh`, `scripts/gates/cm_installer_no_push_no_force.sh`,
`scripts/sync/push_all_upstreams.sh`. Paired suite: `cm_no_force_push_absolute_mutation_test.sh`.

## Last verified
2026-12-08 — `PASS` on this tree (all five force-push spellings covered, authorization
requirement named; 1007 routine-path source files scanned, 0 force-push code lines; needle PASS);
paired suite 12/12; the intercept's own suite still 70/70 after the `--mirror` addition.
