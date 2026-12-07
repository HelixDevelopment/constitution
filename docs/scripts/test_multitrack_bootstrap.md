# test_multitrack_bootstrap.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [How to run](#how-to-run)
- [What RED proves (`1`)](#what-red-proves-1)
- [What GREEN proves (`0`)](#what-green-proves-0)
- [Exit codes and evidence](#exit-codes-and-evidence)
- [Edge cases and failure modes](#edge-cases-and-failure-modes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

**Authority:** constitution §11.4.115 / §11.4.50 / §11.4.164 / §1.1
**Scope:** §11.4.18 companion doc for `constitution/scripts/multitrack/test_multitrack_bootstrap.sh`

## Overview

The RED/GREEN proof for the out-of-the-box bootstrap seam —
[`multitrack_bootstrap.sh`](multitrack_bootstrap.md) plus
`constitution/skills/multitrack/register.sh`. It proves the mechanism is
load-bearing rather than aspirational.

## How to run

```text
RED_MODE=1 sh test_multitrack_bootstrap.sh   # RED (the default)
RED_MODE=0 sh test_multitrack_bootstrap.sh   # GREEN
```

## What RED proves (`1`)

RB-08 is a NEW capability, so there is no older broken commit to diff against.
Instead RED reproduces two defect classes that genuinely exist absent the fix:

- **(A)** with `register.sh` absent, a simulated constitution-pull dispatch does
  not run bootstrap — proven by the scratch project root's cwd-hook symlink
  staying ABSENT. The simulation is grep-cross-checked against the real
  `post_update_hook.sh` so it cannot silently diverge.
- **(B)** a strawman bootstrap that writes a per-run timestamp file is genuinely
  NON-IDEMPOTENT — proven by running it twice and observing the marker content
  differ.

## What GREEN proves (`0`)

- three consecutive runs against the same scratch root produce byte-identical
  **independently re-derived** state (symlink target via `readlink`, track count
  via a fresh `mt_load_config`, `status` exit code via a fresh invocation — never
  bootstrap's own stdout self-report), and **no timestamped marker is ever
  written**;
- the real `register.sh`, given a changed-file set including
  `skills/multitrack/register.sh`, does invoke bootstrap end-to-end; a negative
  control (same file present, changed-file set silent about it) proves the wiring
  is driven by the classification, not mere existence;
- a missing per-host config makes bootstrap exit non-zero and print the literal
  operator step — never green on an unconfigured host.

## Exit codes and evidence

Exit `0` iff `FAIL` is 0. Evidence under
`qa-results/multitrack/rb08_test_<UTC>-<pid>/` (override with
`MT_RB08_TEST_EVIDENCE_DIR`).

## Edge cases and failure modes

- `REPO_ROOT` is derived from this file's own directory via `git rev-parse`, not
  from the engine files under test — so an unrelated in-flight edit cannot make
  the result flap.
- Everything runs against its own scratch `MT_ALIAS_DIR` / `PROJECT_ROOT` /
  `CMA_CWD_HOOK`; nothing touches the live host, a real account or the project's
  real config.
- `RED_MODE=0` needs no live `claude` account: the toolkit-alias step is
  informational in the engine itself.

## Related scripts

- [`multitrack_bootstrap.sh`](multitrack_bootstrap.md) — unit under test.
- [`test_ruler_suite_discovery.sh`](test_ruler_suite_discovery.md) — the
  aggregator's own meta-test.

## Last verified

2026-12-04 — RED/GREEN scenarios, exit rule and evidence paths re-read from the
working tree.
