# cm_tracked_symlink_not_absolute.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-18T16:00:00Z |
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

`CM-TRACKED-SYMLINK-NOT-ABSOLUTE` — the gate that makes the CON-655 link drift impossible to reintroduce
(audit findings SC-01 "two installers ping-pong the same skill links" and SC-10 "13 tracked `.pi/**` symlinks
store absolute `/home/<operator>/...` targets").

It asserts nine checks, each named by id in the machine-readable output:

| Check | What it proves |
| --- | --- |
| `TSA-A0-INSTRUMENTS` | the authority, the other installer, the portable-link library and both data tables are readable |
| `TSA-A1-NO-ABSOLUTE-LINK` | no TRACKED symlink stores an absolute target, except an allow-listed fixture whose reason is checked in |
| `TSA-A2-CONTROL-NEEDLE` | the SAME absolute-target extractor, over the SAME path list, DOES report a known-absolute link — a zero that cannot see is never clean (§11.4.201(7), §11.4.273) |
| `TSA-A3-ONE-MECHANISM` | every shipped non-test script that writes agent links sources `scripts/portable_symlink_lib.sh` (one relative-path rule, never a second copy) |
| `TSA-A4-ONE-WRITER` | a bare `ln -s*` primitive exists only in the authority and in the one declared relocation helper — "two code paths for one destination" is refused |
| `TSA-A5-DELEGATION` | `install_cli_agent_plugins.sh`'s `link_skills()` creates NO link and calls the authority; `setup.sh`, `update.sh` and `post_update_hook.sh` all reach the authority |
| `TSA-A6-NO-FLIP` | in one fixture, A → B → A → B leaves byte-identical link targets once fully wired (the ping-pong, reproduced as an assertion) |
| `TSA-A7-DIFFER-SELF-VALID` | the manifest comparator reports a deliberately mutated manifest as DIFFERENT, so A6's "identical" is an observation |
| `TSA-A8-FIXTURE-LINKS-PORTABLE` | every link the installers actually wrote stores exactly the portable text the shared mechanism computes (the SC-10 defect in the authority itself) |
| `TSA-A9-NO-HOME-LEAK` | the fixture runs wrote nothing outside the fixture: a before/after snapshot (content hash / link target) of the user-scope paths `platforms.tsv` declares, the fixed config files and `PI_CODING_AGENT_DIR` / `CLAUDE_CONFIG_DIR` when exported, plus a search of them for the fixture root's UNIQUE mktemp name (not its absolute path: real tools store relative spellings, which keep only that name when the temp root sits under HOME). A file that names the fixture root is FAIL; a change that does not is BLIND (unattributed: probably a concurrent writer). Paths outside the watch list are not measured. The fixture runs use `HOME` pinned to the fixture, every location variable unset, `PI_REQUIRED_PACKAGES=off` and the `HELIX_AGENT_*` / `HELIX_GUARD_HOOKS_FILE` overrides scrubbed. A9 builds its watch list from the repository's own `platforms.tsv`, never from an override file, so a user path declared only in an override is not watched. An unset or empty `HOME` makes A9 BLIND |

A1 reads the **index**, not the working tree: what a fresh clone receives is the recorded blob, so a locally
rewritten link must not be able to hide a host-baked committed one.

## Prerequisites

`bash`, `git`, `mktemp`, `readlink`, `cmp`, `sort`. Read-only with respect to the repository: every write happens
inside a `mktemp` fixture with its own `HOME`.

## Usage examples

```bash
# the standard invocation (root defaults to the git top level of the gate's own directory)
bash scripts/gates/cm_tracked_symlink_not_absolute.sh

# point it at another checkout (used by the paired mutation test)
bash scripts/gates/cm_tracked_symlink_not_absolute.sh --root /path/to/constitution

# machine-readable only
bash scripts/gates/cm_tracked_symlink_not_absolute.sh --quiet
```

Output lines:

```text
CHECK<TAB><check-id><TAB>PASS|FAIL|BLIND|SKIP<TAB><detail>
VERDICT<TAB>CM-TRACKED-SYMLINK-NOT-ABSOLUTE<TAB>PASS|FAIL|BLIND|SKIP
```

Exit codes: `0` PASS (nothing FAILed, nothing BLIND) · `1` FAIL · `2` BLIND (an instrument or input could not be
read — undecided is never reported as intact) · `3` SKIP (no git repository, nothing inspected — not a PASS).

## Edge cases

- **Allow-list rows are policed.** `scripts/gates/tracked_symlink_absolute_allowlist.tsv` holds one row per
  tracked link that is *allowed* to be absolute, with a reason. A row naming a path that is not a tracked symlink
  FAILs the gate, so an exemption cannot rot into a silent hole. The only legitimate absolute row is a fixture
  whose subject IS an unresolvable path — never a host path.
- **A missing allow-listed fixture makes A2 BLIND** rather than quietly clean: with no certified positive, the
  extractor's zero is unproven.
- **A fixture that produces no links FAILs A6/A8** instead of passing vacuously (a harness that measured nothing
  is not a clean result).
- **The behavioural fixture is built from copies of this repository under the gate's own temp root**, with the
  consumer project as a sibling. That shared root is what makes A8 decidable: a relative target is always
  expressible there, so an absolute one is always a defect.

## Internal behaviour

`platforms.tsv` supplies the destination tokens (columns 5–8), so the writer classification cannot drift from the
wiring. A script is a *link writer* when it calls a link primitive (`ln -s*` on a non-comment line, or
`hc_ln_relative` / `hc_want_relative`) and names a declared destination. The single sanctioned exemption is
`scripts/skill_activation/skill_activation_lib.sh:sa_absolutize_relative_links`, which stores absolute text on
purpose for a directory about to be moved into the gitignored attic; the gate FAILs if that file disappears, and
its exemption never covers a platform destination or a tracked link.

## Related scripts

- `scripts/gates/cm_tracked_symlink_not_absolute_mutation_test.sh` — the paired §1.1 mutation test (mutants M1..M4+ and scrub cases S1..S5; count is printed on its last line, not fixed here).
- `scripts/agent_extensions/install_agent_extensions.sh` — the one link authority.
- `scripts/install_cli_agent_plugins.sh` — the delegating installer.
- `scripts/portable_symlink_lib.sh` — the one relative-link mechanism.
- `tests/extensions/test_link_authority.sh` — behavioural idempotency/containment suite.

## Last verified

NOT currently green end to end. The gate itself (TSA-A0..A9) passed 9/9 on the repaired tree on 2026-12-05. Its paired mutation test
ends `META FAIL` on `main` (re-measured 2026-12-18, round 7): mutants M2 and M4 expect TSA-A4 and TSA-A3 to FAIL, but those two
checks also match a COMMENT token in `scripts/post_update_hook.sh`, so the mutated tree is not distinguished from the clean one. That
is a defect of the symlink-gate item (branch `task/triage-g3b-symlinks`, `CON-PENDING-G3B-SYMLINK-GATE`), not of the hermetic-home
item, and is NOT worked around here. The five env-scrub cases S1..S5 have a passing control each. A trial merge with
`task/triage-g3b-symlinks` conflicts in the mutation-test file (verified round 7), so the two branches must be reconciled by the g3b
owner. OWED (operator): land g3b first, then re-run this mutation test and restore this section.

## Landing order (honest note)

On a tree that does not yet carry the symlink-authority fix (branch `task/triage-g3b-symlinks`; referenced by branch name
because its head moves), A3/A4 fail on pre-existing bare `ln -s` writers, so this gate's own mutation test is META FAIL and
its M2/M4/M8 kills are not discriminating. That fix must land first or together with this one; the evidence for
this change was produced on a trial merge of both.

Pre-existing failures that are NOT caused by this change (measured 2026-12-18, the same on `main` `289c137b`
and on the trial merge, with `PI_REQUIRED_PACKAGES=off`): `tests/extensions/test_relinked_counter.sh` PASS 13 /
FAIL 2 (C1 text assert, C3 `installed=13` vs 12), and `tests/extensions/test_link_authority.sh` case LA-T4 FAIL;
both are in `docs/reports/CON-661_full_suite_failure_classification.md`. The earlier "PASS 14 / FAIL 1" figure
quoted in a hand-off was wrong. The N3b anchor failure of `cm_gate_env_reads_allowlisted_mutation_test.sh` is also
pre-existing (the anchor exists in no census source on `main`); `g4` replaces that anchor.

## Fixture callers and the shared sandbox (round 4)

Tests that can reach a CLI owning a per-user config location use the ONE helper `tests/lib/hermetic_home.sh`
(`hh_init <sandbox>`): HOME, `PI_CODING_AGENT_DIR`, the XDG variables and the npm config live inside the test's
sandbox, guard stubs for pi/claude/kimi/opencode/npm/npx are first on PATH (exit 97, counted), and the run refuses to
start when HOME is the account home or any pi path resolves outside the sandbox. `tests/lib/test_hermetic_home.sh` proves
the refusals, with recording decoys for every guarded CLI on PATH before `hh_init` so a regression of the helper cannot
reach a real CLI. Tests whose subject detects platforms by the CLIs on PATH use `--no-path-stubs` and stop the real CLIs
another way (`PI_REQUIRED_PACKAGES=off`).

This is NOT yet true of every script. The class is tracked by a census defined BY REACH, `tests/lib/hermetic_census.py`
with the data file `tests/lib/hermetic_census.tsv` and the name list `tests/lib/hermetic_census_baseline.txt`: every
shell test, gate or mutation script that can reach a real CLI (pi, claude, kimi, opencode, codex, gemini, kilo, qwen,
npm, npx) or an installer, whether by a direct call, through a variable (`"$PI" --print`), through a wrapper function,
or by sourcing or running a library or script that reaches, needs one row. Classes: `HH` (sources the helper, calls
`hh_init`; the census runs the file up to `hh_init` under a scratch HOME with decoy variables and requires the helper's
proof that the sandbox is working, so text alone never passes), `INERT` (reviewed, pinned by sha256), `LIVE` (a deliberate
live leg, §11.4.289; sha-pinned, the note starts `live leg:`), `OWED` (not yet sandboxed). The header counts
`#OWED_COUNT` and `#LIVE_COUNT` must equal the rows exactly, every OWED or LIVE row must be in the baseline name list,
and `--prev-baseline FILE` makes any name that the previous baseline did not hold a FAIL, so an adopted script cannot be
swapped for a new one. Any growth over the MERGE BASE with `main` additionally needs a `#OPERATOR_ACK=<operator-decision-id>:<sha8>` line in the baseline (sha8 = first 8 hex of the sha256 of the added `CLASS<TAB>path` lines); the gate prints the digest and refuses until the operator supplies the id. Round 7 (F-S1-1..): the helper now proves INHERITED state (top-level-shell check, DEBUG trap, account-home config signature at EXIT) and never falls back to `$HOME`; the by-reach census was found to miss most reach forms and a v2 net is drafted in `docs/qa/g3_round7/` (OWED). Moving from the earlier text-based census to the by-reach census raised the OWED total from 124
to 142 (newly discovered members; the growth needs an operator acknowledgement, see `#OPERATOR_ACK` below); adopting the helper in them is tracked as `CON-PENDING-G3-HERMETIC-ADOPT` and the
list only shrinks. `tests/lib/test_hermetic_census.sh` proves it with needles and mutants.

`tests/install/test_round9.sh` runs the real `setup.sh` under a fake HOME. Measured 2026-12-18 on the previous
version of that test with only the guard stubs added (no `PI_REQUIRED_PACKAGES=off`): the run recorded 0 calls to
pi, claude, kimi, opencode, npm or npx (logging stand-ins, `--agent none`).
The run itself ended 111 passed / 7 failed, all seven being exit 124 (the 600 s budget of the real `setup.sh` cases
under host load 20 to 30); whether those timeouts predate the stubs is UNCONFIRMED (no run without stubs was made).
That run therefore does not show that a real pi was unreachable: it never got past the slow step, and a 0 without a
positive control is not evidence (§11.4.273). The test now exports `PI_REQUIRED_PACKAGES=off` (which is what holds
today), asserts the guard log is empty at the end and adds a needle (a guard stub called on purpose IS counted).
`tests/install/test_round8.sh` M-1 got the same treatment.

