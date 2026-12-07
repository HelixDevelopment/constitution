# tune_pi_render_budget.sh — bound Pi's transcript render cost

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T08:48:48Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [What it writes](#what-it-writes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

This is the **mechanism** that bounds pi's transcript render cost (§11.4.304). It
is not normally run by hand: `apply_pi_render_budget.sh` is the policy seam that
decides when to call it, and `scripts/setup.sh` / `scripts/update.sh` call that on
every pass.

Root cause, measured 2026-12-07 and documented in
`docs/research/pi_tui_slowdown_root_cause.md`: pi repaints the **entire
transcript** on every streamed chunk, and the transcript had grown to 40.5 MB /
10013 lines because `compaction.enabled` was false and `hideThinkingBlock` was
false. Two hypotheses were investigated and **refuted**: animation (pi ships no
animation loop at all, and `@pi-plugins/no-spinner` was already installed) and the
pi-subagents 50 ms timer.

MEASURED EFFECT of `hideThinkingBlock=true`, one live session:
**pi CPU 95% → 38%** (sampled from `/proc/<pid>/stat` over a fixed window).

## Prerequisites

- `bash`, `python3`.
- A Pi settings file. Default `~/.pi/agent/settings.json`; override with
  `PI_SETTINGS`.

## Usage examples

```bash
# apply (idempotent)
bash scripts/agent_extensions/tune_pi_render_budget.sh

# report only — never writes
bash scripts/agent_extensions/tune_pi_render_budget.sh --check

# a specific settings file
PI_SETTINGS=/tmp/fixture/settings.json bash scripts/agent_extensions/tune_pi_render_budget.sh
```

Exit codes: `0` ok · `1` write failed · `2` settings unreadable or absent.

**`--check` exits `0` in BOTH states** — it reports, it does not judge. Read its
`RESULT … OK` vs `RESULT … WOULD SET -> …` lines for the state; do not read the
exit code as "already applied", because it says the same thing when the tuning is
missing. This is exactly why the automatic seam
(`apply_pi_render_budget.sh`) calls it in **apply** mode and derives its own
`APPLIED` / `ALREADY-APPLIED` verdict from the file's `cksum` before and after,
rather than trusting a report-only exit status.

## What it writes

Exactly two keys, and nothing else:

| Key | Value | Why |
| --- | --- | --- |
| `hideThinkingBlock` | `true` | the single biggest measured win (95% → 38%); a pure render flag, effective immediately |
| `compaction.enabled` | `true` | was false, which let the transcript reach 40.5 MB; it bounds every FUTURE session |

Every other key is preserved, including sibling keys inside the same `compaction`
object and unrelated top-level keys, arrays and nested objects. The write is
idempotent: a second run produces a **byte-identical** file.

The original is backed up once, beside the settings file, as
`<name>.bak-renderbudget`. An existing backup is never overwritten.

## Edge cases

- **No settings file** → prints `BLIND` and exits `2`. Nothing is created; an
  absent config is never conjured.
- **Unparsable settings** → prints `REFUSED` and exits `2`, leaving the file
  **byte-identical** and writing **no backup**. A config it cannot read is never
  overwritten to make the script succeed.
- **The current session's transcript is not shrunk.** `hideThinkingBlock` applies
  immediately, but the existing transcript only shrinks on `/compact` or a fresh
  session — and that is the operator's action, not the script's. The script says
  so in its own `SUMMARY` lines rather than implying a retroactive fix.
- **Not the spinner defect.** The working-spinner CPU sink is a separate seam
  (`install_pi_required_packages.sh`); this script does not install packages.

## Internal behaviour

1. Refuse early: a missing settings file or one that fails `json.load` exits `2`
   before any write path is reached.
2. With `--check`, print `RESULT` lines and the `compaction.enabled` state and
   stop — nothing is written, no backup is made.
3. Otherwise set the two keys, `json.dumps(d, indent=2)`, and rewrite the file
   only after the backup exists. Because the file is rewritten from the parsed
   document, the output is byte-stable across runs — which is what makes
   idempotency provable by comparison.

## Related scripts

- `scripts/agent_extensions/apply_pi_render_budget.sh` — the policy seam that runs
  this automatically (`docs/scripts/apply_pi_render_budget.md`).
- `scripts/setup.sh` §2e, `scripts/update.sh` step 8 — where the seam is called.
- `scripts/agent_extensions/install_pi_required_packages.sh` — the other §11.4.304
  seam (the working spinner).
- `tests/extensions/test_pi_render_budget.sh` and
  `tests/extensions/test_pi_render_budget_mutation.sh` — the proof, including the
  mutation that targets this script's write to break idempotency on purpose.
- `docs/research/pi_tui_slowdown_root_cause.md` — the measurement and the two
  refuted hypotheses.

## Last verified date

2026-12-07 — the tuning is exercised on every run of
`tests/extensions/test_pi_render_budget.sh` (54/54 PASS), and its byte-stable
idempotency is proven RED-capable by `test_pi_render_budget_mutation.sh` (M4).
