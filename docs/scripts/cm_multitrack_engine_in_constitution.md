# cm_multitrack_engine_in_constitution.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [1. PRESENCE](#1-presence)
  - [2. DECOUPLING](#2-decoupling)
  - [3. PARSEABILITY (§11.4.67)](#3-parseability-11467)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-MULTITRACK-ENGINE-IN-CONSTITUTION` for **§11.4.187** (automatic multi-track ruler orchestration).

§11.4.187 mandates that the **generic ruler engine** — config loader, alias↔worktree resolver, cwd-hook,
bind/fallback/cooldown orchestrator, session launcher, rate-limit monitor, supervisor — lives at
`constitution/scripts/multitrack/`, inherited **by reference** (§11.4.28(B) / §11.4.177), carrying **no
project-specific literal**.

The gate asserts three invariants against that directory.

### 1. PRESENCE
The directory exists and contains at least `--min-scripts` (default **3**) shebang-carrying scripts — proof it is
a real engine, not an empty placeholder.

### 2. DECOUPLING
No discovered script embeds a project-coupling literal, where "literal" means:

- a bare **project basename** (a one-word consumer name);
- an **org identifier** (a code-host org handle);
- a **reverse-domain package prefix** (of the form `com.<consumer>`);
- a **track-mount path combined with the project basename** (of the form `/mnt/track<N>/<consumer>`).

Two precisely-scoped exemptions exist, and both are narrow on purpose:

- **Comment-only documentation of this very rule.** A line is exempt only when it is **both** (a) a pure
  `#`-comment line **and** (b) contains the word "literal" (case-insensitive) — so a line like
  *"no `atmosphere` literal here"* is allowed, while a genuine embedded path is never waved through.
- **A bare `/mnt/track[0-9]` mount point is NOT flagged.** It is the generic multi-track mount convention used as
  an illustrative example inside the universal constitution text itself (§11.4.182), so the engine's own generic
  test fixtures legitimately reference it. Only the mount path **combined with** the project basename is treated
  as real coupling.

### 3. PARSEABILITY (§11.4.67)
Every discovered script parses clean under **the interpreter its own shebang declares** — target-shell
parseability, where the target shell is the declared one. A script declaring a POSIX shell is checked as POSIX;
it is not judged by bash's grammar.

## Prerequisites
- `bash`, `grep`, `sed`, `mktemp`.
- The engine directory at `--engine-dir` (default `constitution/scripts/multitrack/`).

## Usage examples
```bash
# the pre-build invocation, default engine dir
bash scripts/gates/cm_multitrack_engine_in_constitution.sh

# a specific engine directory
bash scripts/gates/cm_multitrack_engine_in_constitution.sh --engine-dir scripts/multitrack

# require a larger engine before passing
bash scripts/gates/cm_multitrack_engine_in_constitution.sh --min-scripts 10

# flag an additional consumer-specific literal
bash scripts/gates/cm_multitrack_engine_in_constitution.sh --extra-literal acme_corp

# FAIL lines only
bash scripts/gates/cm_multitrack_engine_in_constitution.sh --quiet
```
Flags: `--engine-dir <dir>`, `--min-scripts <n>`, `--extra-literal <token>` (repeatable), `--quiet`,
`-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | All three invariants hold. |
| `1` | At least one invariant FAILed — engine absent/too small, a coupling literal found, or a parse failure. |
| `2` | **BLIND / environment error** — bad usage, or a temp file the parse check needs could not be created. |

The exit-2 case is stated as *"a temp file that cannot be created is an environment error (exit 2), never a parse
verdict on the script"*. That distinction is the whole point: a full disk must not be reported as "your script
does not parse". So **exit 2 means the gate could not run the check**, and exit 1 means the engine genuinely
violates one of the three invariants.

## Edge cases
- **`--extra-literal` is the opt-out-free way to widen the denylist.** Consumers whose project name is not
  auto-detected add it here rather than editing the gate — the gate carries no project literal, so it cannot know
  every consumer name in advance.
- **The comment exemption requires the word "literal".** A comment mentioning the project name *without* that
  word is still flagged; the rule is deliberately narrow so it cannot become a general comment pass.
- **`/mnt/track5` alone is fine; `/mnt/track5/acme` is not.** The bare mount convention is generic; the mount
  plus a consumer basename is coupling.
- **Target-shell parseability, not bash-everywhere.** A `#!/bin/sh` script is checked as `sh` — flagging it for
  bash-only syntax would be the §11.4.201(1) false-positive refusal.
- **`--min-scripts` guards against a hollow engine.** A directory with one stub script technically satisfies
  "present" while implementing none of the mandated components; raising the floor is the consumer's judgement
  call.
- **Honest scope (§11.4.6).** A PASS proves the engine is present, decoupled from the denylisted literals, and
  parse-clean. It does **not** prove the engine's behaviour (binding, fallback, supervision) works — those are
  the ruler's own behavioural gates and §11.4.196's alias-priority mechanism gates.

## Internal behaviour
Parses the four flags, resolves `engine_dir` from the gate location unless overridden, then runs PRESENCE
(directory + shebang-carrying count), DECOUPLING (per-script grep against the closed literal classes, applying
the two exemptions line-by-line), and PARSEABILITY (per-script interpreter selection from its own shebang, then
a parse check via a temp file; a temp-file creation failure exits 2). Each violation prints the file and line;
`--quiet` suppresses passes. Exit 1 on any failure, else 0.

## Related scripts
- `scripts/gates/cm_multitrack_engine_in_constitution_mutation_test.sh` — the paired §1.1 mutation test; it
  injects a consumer literal and a bash-only line into a `#!/bin/sh` script, and proves the gate refuses both.
- `constitution/scripts/multitrack/` — the engine the gate audits.
- `scripts/gates/cm_sync_upstreams_ff_only.sh` and the label/binding gates under `scripts/multitrack/` — the
  behavioural layer this structural gate does not cover.

## Last verified
2026-12-04 — the three invariants, both decoupling exemptions, target-shell parseability, flags and exit
contract read from `scripts/gates/cm_multitrack_engine_in_constitution.sh` (343 lines) in this worktree.
