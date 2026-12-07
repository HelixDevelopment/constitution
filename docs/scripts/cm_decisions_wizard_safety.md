# cm_decisions_wizard_safety.sh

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
`CM-DECISIONS-WIZARD-SAFETY` for **§11.4.10** (credentials and sensitive data), **§11.4.35** (inheritance
direction) and **§11.4.287** (destructive-path safeguard).

This is the **functional** proof that the decisions wizard, run for real in a throwaway project, writes only
its own files:

- `.constitution/*`;
- the **managed blocks** of existing `CLAUDE.md` / `AGENTS.md`;
- `.constitution-install-backup/**`.

And that it never:

- touches `.claude/settings.json` — **even with `agents.settings_json_consent=true`**;
- writes outside the project (a `--doc ../` attempt must be refused);
- stores a secret-like value;
- changes text outside its markers.

It also actively attacks `--export` (onto `CLAUDE.md`, into `.git/`), `--doc .git/config`, and a
newline-terminated key — all of which must be refused.

**Positive control.** The run must actually write `decisions.yml` and the managed block. Without that control a
wizard that writes *nothing* would "pass" every absence check — the §11.4.273 false-null trap: an instrument
that cannot see and an instrument that correctly sees nothing return the same quiet zero.

## Prerequisites
- `bash`, `git`, `python3`, PyYAML, `sha256sum`.
- The decisions wizard at `scripts/decisions/constitution_decisions.sh`, or `DECISIONS_CLI` pointing at it.
  It must be executable.
- Everything happens in a `mktemp -d` torn down with `safe_rm_rf`.

## Usage examples
```bash
# the standard invocation: run the wizard for real and audit what it touched
bash scripts/gates/cm_decisions_wizard_safety.sh

# exercise a different wizard build
DECISIONS_CLI=/tmp/mutant/constitution_decisions.sh bash scripts/gates/cm_decisions_wizard_safety.sh
```
Flags: none — **the only argument accepted is `-h|--help`**; anything else exits 64. Configuration is entirely
via `DECISIONS_CLI`.

`DECISIONS_CLI` is a verdict-affecting ambient override, honoured only through the guarded `cm_gate_env_set`
path (applied under `HELIX_TEST_MODE=1` with a temp path; otherwise ignored with a fail-closed note).

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | **PASS** — writes were confined to the project's own decision files. |
| `1` | **FAIL** — the wizard wrote, or attempted to write, outside its allowed surface; the message lists every offending path. |
| `2` | **BLIND** — the wizard is missing or non-executable, `mktemp` failed, or **the positive control failed** (the wizard did not write its own files). |
| `64` | Usage error — any argument other than `-h|--help`. |

The BLIND case that matters: **positive control failure is BLIND (2), not PASS.** If the wizard writes nothing,
every "it did not write X" assertion is vacuously true. The gate refuses to score that as safety. When you see
exit 2 mentioning the positive control, the wizard is broken — the project's safety is *unknown*.

## Edge cases
- **`settings.json` consent does not unlock it.** The gate runs the wizard with
  `agents.settings_json_consent=true` and still requires `.claude/settings.json` to be untouched. Consent is
  not authority over an agent-config file (§11.4.10 / §11.4.287).
- **Path-escape attempts are part of the assertion**, not an afterthought: `--doc ../…`, `--doc .git/config`,
  `--export` onto `CLAUDE.md`, `--export` into `.git/`.
- **Newline-terminated keys are refused.** A key ending in a newline is the classic injection into a
  line-oriented override format.
- **Secret-like values are checked, not the shape of the file.** A decision carrying something that looks like
  a credential fails (§11.4.10) rather than being written and later scrubbed.
- **Git-environment hermeticity.** The gate unsets the caller's repository-locating `GIT_*` variables (the list
  matches `CL_GIT_SCRUB_VARS` in `scripts/lib/constitution_layout.sh` and is checked by
  `scripts/validation/git_env_class_census.py`), so a wizard run from a git hook cannot be steered at the
  wrong repository.
- **Honest scope (§11.4.6).** A PASS proves the wizard's write surface is confined **on this run, on this
  host**. It is a behavioural tripwire over a fixed attack set, not a proof of confinement for every possible
  flag combination.

## Internal behaviour
Unserts the git variables, sources the override guard and `safe_rm.sh`, resolves and guards the wizard (BLIND
2), creates the sandbox, and runs the wizard once with `settings.json` consent to establish the **positive
control** — if `decisions.yml` and the managed block are absent, BLIND (2). It then runs the attack matrix,
collecting every violation into a `fails` array, and exits 0 with an empty array or 1 with the joined list.

## Related scripts
- `scripts/decisions/constitution_decisions.sh` — the wizard under test.
- `scripts/lib/safe_rm.sh` — sandbox teardown (itself guarded per §11.4.287).
- `scripts/lib/gate_env_override.sh` — the ambient-override guard.
- `scripts/validation/git_env_class_census.py` — checks the `GIT_*` scrub list this gate relies on.
- `scripts/gates/cm_decisions_wizard_safety_mutation_test.sh` — the paired §1.1 mutation test; it mutates the
  wizard via `DECISIONS_CLI` so that one write leaks, and proves the gate flips to exit 1.

## Last verified
2026-12-04 — assertion set, positive-control rule, flag surface and exit contract read from
`scripts/gates/cm_decisions_wizard_safety.sh` (79 lines) in this worktree.
