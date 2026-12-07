# apply_pi_render_budget.sh — apply Pi's render-budget tuning automatically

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
- [The opt-out and the modes](#the-opt-out-and-the-modes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

Pi was killed twice by its own render cost. The root cause, measured 2026-12-07
and documented in `docs/research/pi_tui_slowdown_root_cause.md`, is that pi
repaints the **entire transcript** on every streamed chunk, and the transcript had
grown to 40.5 MB / 10013 lines because `compaction.enabled` and
`hideThinkingBlock` were both false. It is **not** the spinner — that was a
separate defect (`pi-spinner-cpu`, §11.4.304) and was refuted for this symptom.

Setting `hideThinkingBlock=true` measured **pi CPU 95% → 38%** in one live
session.

The mechanism already existed (`tune_pi_render_budget.sh`) but **nothing invoked
it**, so every fresh host kept the cost until a session died of it. This script is
the policy seam that makes it automatic: `scripts/setup.sh` (§2e) and
`scripts/update.sh` (step 8) both call it on every pass, so the tuning cannot
silently regress to unwired (§11.4.205: a rule with no seam is worse than none).

The policy lives here, once, so it cannot be copied into two large scripts and
drift (§11.4.227). The settings edit itself is **not** reimplemented here — this
script decides *whether* and *how*, then delegates.

## Prerequisites

- `bash`, `cksum` (POSIX), and the tuner beside this script.
- A Pi settings file. With `PI_SETTINGS` unset the path is Pi's own default,
  `~/.pi/agent/settings.json`, resolved through `HOME`. A host that does not run
  Pi has no such file, and is untouched.

## Usage examples

```bash
# apply (idempotent — a second run is a byte-stable no-op)
bash scripts/agent_extensions/apply_pi_render_budget.sh

# report only, write nothing
PI_RENDER_BUDGET=dry-run bash scripts/agent_extensions/apply_pi_render_budget.sh

# opt out entirely
PI_RENDER_BUDGET=off bash scripts/agent_extensions/apply_pi_render_budget.sh

# a settings file somewhere else (used by the test suite's fixture HOME)
PI_SETTINGS=/tmp/fixture/settings.json bash scripts/agent_extensions/apply_pi_render_budget.sh
```

Every run ends with exactly one machine-readable verdict line, so a caller reports
the outcome without parsing prose:

| Verdict | Meaning |
| --- | --- |
| `RENDER-BUDGET: VERDICT:APPLIED` | the two keys were written |
| `RENDER-BUDGET: VERDICT:ALREADY-APPLIED` | already set; the file is untouched |
| `RENDER-BUDGET: VERDICT:CHECKED` | dry-run/check: reported, wrote nothing |
| `RENDER-BUDGET: VERDICT:SKIP(<reason>)` | not applicable — **never a pass** |
| `RENDER-BUDGET: VERDICT:FAIL(<reason>)` | on stderr; tuning did not happen |

## The opt-out and the modes

`PI_RENDER_BUDGET` selects the mode:

| Value | Behaviour |
| --- | --- |
| `apply` (default, also when unset) | write the tuning |
| `dry-run`, `check` | report what *would* change; write nothing |
| `off`, `false`, `0` | definitive no-op: the tuner is not even invoked |
| anything else | **refused** — nothing written, exit 3 |

An unrecognised value is refused rather than treated as `off`: a typo must neither
silently disable a measured CPU safeguard **nor** write a config the operator did
not ask for. Naming it is a one-second fix; discovering months later that the
safeguard never ran is not.

`scripts/setup.sh --dry-run` and `scripts/update.sh --dry-run` pass `dry-run` to
this script **scoped to that one call**, so a dry run writes nothing and the
caller's environment is untouched.

## Edge cases

- **No settings file** → `SKIP(no-settings-file)`, exit 0. This is the normal state
  of a host that does not run Pi. Nothing is created: an absent config is never
  conjured, and no directory is made for it.
- **Neither `PI_SETTINGS` nor `HOME` set** → `SKIP(no-home)`, exit 0. Nothing can
  be located; nothing is guessed.
- **Unparsable settings** → `FAIL(settings-refused)`, exit 3, file left
  byte-identical and **no backup written**. A settings file that cannot be read is
  a config the operator should look at, and it is never overwritten to make a
  script succeed.
- **Tuner missing** → `FAIL(tuner-missing)`, exit 3. Reported, never silently
  treated as tuned.
- **A refusal is never reported as done.** `SKIP` is not a pass: a caller that
  prints "tuned" over a `SKIP` line is bluffing the very evidence this seam exists
  to produce.

## Internal behaviour

1. Normalise the mode and resolve the settings path **exactly as the tuner does**,
   so this script's existence check and the tuner's own read can never disagree.
2. Short-circuit the opt-out before anything else is touched.
3. Hand over to `tune_pi_render_budget.sh`, with `--check` for the report-only
   modes.
4. Classify the tuner's exit status into a verdict, comparing the file's `cksum`
   before and after to tell `APPLIED` from `ALREADY-APPLIED` honestly rather than
   assuming.
5. Exit `0` when the tuning is in place, already was, was checked, or is honestly
   skipped; exit `3` when tuning was **attempted** and did not succeed. A caller
   prints a warning and continues — a settings write must never break setup or an
   update.

Write discipline is the tuner's: only the two keys it owns are changed, every
unrelated key is preserved, the write is idempotent, and the original is backed up
once as `<name>.bak-renderbudget`.

## Related scripts

- `scripts/agent_extensions/tune_pi_render_budget.sh` — the mechanism this
  delegates to (`docs/scripts/tune_pi_render_budget.md`).
- `scripts/agent_extensions/install_pi_required_packages.sh` — the other
  §11.4.304 seam: the working-spinner CPU sink, asserted on every pass.
- `scripts/setup.sh` §2e and `scripts/update.sh` step 8 — the two call sites.
- `tests/extensions/test_pi_render_budget.sh` — 54 assertions covering apply,
  key preservation, byte-stable idempotency, the opt-out, refusal-not-overwrite,
  dry-run, the honest SKIP, and both call sites' non-fatal shape.
- `tests/extensions/test_pi_render_budget_mutation.sh` — the paired §1.1 suite
  (4 mutations, each proven to turn the above RED).
- `docs/research/pi_tui_slowdown_root_cause.md` — the measurement.

## Last verified date

2026-12-07 — `test_pi_render_budget.sh` 54/54 PASS,
`test_pi_render_budget_mutation.sh` 9/9 PASS (baseline green, 4/4 mutations
killed).
