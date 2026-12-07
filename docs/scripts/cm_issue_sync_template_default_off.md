# cm_issue_sync_template_default_off.sh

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
`CM-ISSUE-SYNC-TEMPLATE-DEFAULT-OFF` for **§11.4.300(A)**.

The workable-items → Issues mirror is **OFF by default**: a project turns it on in its own tracked copy. This
gate asserts the shipped consumer template `templates/workable-items-sync.yaml.template` really ships off.

It checks three things about the template:

| Id | Asserts |
| --- | --- |
| (1) | it **parses** and **validates** against the `scripts/issue_sync` config schema |
| (2) | it ships `enabled: false` |
| (3) | it ships `mode: dry-run` |

and then runs the `issue_sync` unit tests (config, visibility, redaction).

Checks (2) and (3) are the substance. A template shipping `enabled: true` would turn a fleet-wide mirror on for
every project that copies it without reading — exactly the default-on mechanism §11.4.300 forbids. And a
template shipping `mode: apply` would write to a live tracker on first run, before anyone had reviewed what the
one-way mirror would publish.

## Prerequisites
- `bash`, `python3`, **PyYAML**.
- The template at `templates/workable-items-sync.yaml.template` under `--root`.
- The `scripts/issue_sync` package importable from `<root>/scripts` (the unit tests run from there).

## Usage examples
```bash
# the standard invocation, root = two levels above the gate
bash scripts/gates/cm_issue_sync_template_default_off.sh

# explicit root
bash scripts/gates/cm_issue_sync_template_default_off.sh --root /path/to/constitution
```
Flag: `--root <dir>`, `-h|--help` (the only two arguments accepted; anything else exits 2).

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | **PASS** — template validates, ships `enabled: false` + `mode: dry-run`, and the unit tests pass. |
| `1` | **FAIL** — the template is invalid, ships `enabled != false`, ships `mode != dry-run`, or a unit test fails. |
| `2` | **BLIND / cannot determine** — `python3` missing, PyYAML missing, the template file missing, or an unknown argument. |

The distinction is stated in the gate's own header as *"2 cannot determine"*, and that is the right reading:
**exit 2 means the gate could not evaluate the template at all** — no interpreter, no YAML parser, no template.
Reporting it as "the template is switched on" would be wrong; nothing was read. Note also that an unknown
argument shares exit 2 rather than getting its own code, so a typo'd flag looks like BLIND — check your command
line first.

## Edge cases
- **`enabled: false` is checked as a boolean identity** (`is not False`), not as a string. `enabled: "false"`
  (quoted) is a string and fails.
- **`mode: dry-run` is an exact string match**, so `mode: dry_run` or `mode: dryrun` fails.
- **Validation runs before the value checks**, so an unparseable template reports `INVALID: …` rather than a
  confusing "enabled != false".
- **The unit tests are part of the gate, not a separate step.** A schema change that breaks redaction fails here.
- **Honest scope (§11.4.6).** A PASS proves the *shipped template* is off. It does not prove any consumer's own
  tracked copy is off — that is the consumer's declaration, and their own gate run.

## Internal behaviour
Resolves `ROOT` from the gate's location, parses `--root`, guards `python3` (BLIND 2), guards PyYAML (BLIND 2),
guards the template's existence (BLIND 2). It then loads the template through `issue_sync.config.load` inside
`<root>/scripts` and fails (1) on validation errors, on `enabled is not False`, or on `mode != "dry-run"`. It
then runs `unittest discover -s issue_sync/tests` and prints the last 15 lines on failure. Read-only.

## Related scripts
- `scripts/issue_sync/config.py` — the schema the template is validated against (`config.load`).
- `scripts/gates/cm_issue_sync_template_default_off_mutation_test.sh` — the paired §1.1 mutation test; it flips
  `enabled` to `true` (and `mode` to `apply`) in a copy and proves the gate flips to exit 1.
- `scripts/gates/cm_issues_sync_pipeline_proof.sh` — the behavioural proof of the pipeline itself (26 controls,
  23 mutations).

## Last verified
2026-12-04 — the three template checks, the unit-test leg, flags and the three-value exit contract read from
`scripts/gates/cm_issue_sync_template_default_off.sh` (31 lines) in this worktree.
