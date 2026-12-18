# cm_tracked_symlink_not_absolute_mutation_test.sh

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

The paired §1.1 mutation test for `CM-TRACKED-SYMLINK-NOT-ABSOLUTE` (§1.1, §11.4.115(F)). A gate that can never
FAIL is decoration, so this test builds a disposable repository fixture, asserts the real gate PASSES on the clean
fixture (the anti-false-refusal half — refusing correct state is a FAIL-bluff of equal severity, §11.4.201(1)),
then injects one defect per check and asserts that check — **named by id, not by count** — flips.

| Mutant | Injection | Check that must fail |
| --- | --- | --- |
| `M1-absolute-tracked-link` | commit a tracked symlink with an absolute target (the SC-10 defect) | `TSA-A1-NO-ABSOLUTE-LINK` |
| `M2-second-writer` | add a second script that hand-rolls `ln -sfn` into `.claude/skills` (the SC-01 defect) | `TSA-A4-ONE-WRITER` |
| `M3-link-skills-writes-again` | reinstate link creation inside `link_skills()` | `TSA-A5-DELEGATION` |
| `M4-authority-skips-mechanism` | the authority stops sourcing the portable-link library | `TSA-A3-ONE-MECHANISM` |
| `M5-authority-stores-absolute` | the authority writes absolute text again (the flip mechanism itself) | `TSA-A8-FIXTURE-LINKS-PORTABLE` |
| `M6-delegation-call-deleted` | the delegation call is renamed away | `TSA-A5-DELEGATION` |
| `M7-stale-allowlist-row` | an exemption naming a path nobody tracks | `TSA-A1-NO-ABSOLUTE-LINK` |
| `M8-blind-extractor` | the gate's own extractor is blinded (instrument mutant) | `TSA-A2-CONTROL-NEEDLE` → BLIND |
| `M9-home-leak` | the pre-fix shape: no HOME redirect, no `--home`, no engine pins; a stub `pi` models pi's `PI_CODING_AGENT_DIR`-before-`HOME` rule | `TSA-A9-NO-HOME-LEAK` |
| `M9b-writes-user-scope` | the fixture run writes `~/.claude/skills/<x>` and `~/.pi/agent/mcp.json` naming the fixture root | `TSA-A9-NO-HOME-LEAK` |
| `M9c-decoy-agent-dir` | as M9, plus a decoy `PI_CODING_AGENT_DIR` | `TSA-A9-NO-HOME-LEAK` |
| `M9d-unattributed-writer` | an unrelated writer touches the watched tree; its content never names the fixture root | `TSA-A9-NO-HOME-LEAK` → BLIND, never a false FAIL |
| `M9e-writes-relative-spelling` | the real tools' RELATIVE spelling (relative package path, relative link) is written into the watched dirs; `TMPDIR` is under the fake `HOME` | `TSA-A9-NO-HOME-LEAK` |
| `M9f-verbatim-stub-control` | M9 with a stub pi that stores the path verbatim (the earlier model) | `TSA-A9-NO-HOME-LEAK` |
| `M9g-no-common-prefix-tmpdir` | M9 with `TMPDIR` sharing no prefix with `HOME` (`/dev/shm`) | `TSA-A9-NO-HOME-LEAK` |

Scrub cases (F-R3-3, round 3): the gate's `fx_env` must scrub every override a caller can export. Each case runs the
UNMUTATED gate with the hostile value exported (control: must PASS) and a copy with that one `-u VAR` removed (must NOT
pass); a control that fails or a mutant that survives is a BAD.

| Case | Variable dropped from the scrub | Hostile value |
| --- | --- | --- |
| `S1-scrub-HELIX_AGENT_EXTENSIONS` | `HELIX_AGENT_EXTENSIONS` | `off` |
| `S2-scrub-HELIX_AGENT_PLATFORMS_FILE` | `HELIX_AGENT_PLATFORMS_FILE` | an empty override file |
| `S3-scrub-HELIX_AGENT_EXTENSIONS_FILE` | `HELIX_AGENT_EXTENSIONS_FILE` | an empty override file |
| `S4-scrub-HELIX_AGENT_HOOKS_FILE` | `HELIX_AGENT_HOOKS_FILE` | a path that does not exist |
| `S5-scrub-HELIX_GUARD_HOOKS_FILE` | `HELIX_GUARD_HOOKS_FILE` | a path that does not exist |

Caller protection (F-R4-1, round 5): the test starts with the shared sandbox (`tests/lib/hermetic_home.sh`) and exports
`PI_CODING_AGENT_DIR` to a sentinel caller agent dir. Every M9 case that passes no agent dir of its own runs with
`env -u PI_CODING_AGENT_DIR`, so the stub pi writes only the case's fake home. After all cases the sentinel must be
byte-identical, and a CONTROL runs the stub pi without the unset and requires the sentinel to CHANGE (a protection that
cannot be seen working is decoration). Before this the M9 family wrote the caller's exported agent dir (24 entries
measured by the round-4 review).

`M8` is the one that matters most: with the extractor blinded, `TSA-A1` reports its vacuous PASS ("no absolute
links") and only the control needle A2 stops that zero from reading as clean. The gate exits 2 on it.

Determinism (§11.4.50): the gate is run N=3 against the clean fixture and the CHECK lines plus the exit code must
be byte-identical across all three runs.

## Prerequisites

`bash`, `git`, `python3` (used for two of the mutants), `cp`, `sed`, `cmp`, `diff`, `mktemp`. Every fixture lives
under a temp root with its own `HOME`; the real repository and the real `$HOME` are never written.

## Usage examples

```bash
# the whole paired suite
bash scripts/gates/cm_tracked_symlink_not_absolute_mutation_test.sh
```

## Edge cases

- **A mutation that does not apply is reported as BAD, never as a kill.** An ineffective edit would otherwise make
  a surviving defect look proven-absent — the tautology §11.4.115(F) refuses. (The first draft of this file had
  exactly that bug: a rename to `portable_symlink_lib.sh.moved` still contains the original literal, so the
  substring check kept matching and the mutant was a no-op. It was caught by this rule and fixed to a genuinely
  different name.)
- **A mutation that leaves the gate exiting 0 is a SURVIVED mutant**, whatever the named check says.
- **The clean fixture must PASS every check**, not merely exit 0, so a check that silently degrades to SKIP on the
  clean tree is caught here.

## Internal behaviour

`build()` stages a minimal but real repository: the real installers, the real library, the real data tables, the
real entry points (for the A5 greps) and the real skills. Defects are injected into fresh copies of that fixture;
the gate under test is always the REAL gate, pointed at the mutant copy with `--root`. `check_of` reads a single
named check out of the gate's output, so an assertion can never be satisfied by a neighbouring failure.

## Related scripts

- `scripts/gates/cm_tracked_symlink_not_absolute.sh` — the gate under test.
- `tests/extensions/test_link_authority.sh` — behavioural idempotency/containment suite.

## Last verified

2026-12-05 — `META PASS`: clean fixture green on all 9 checks, 8/8 mutants killed, N=3 deterministic.
