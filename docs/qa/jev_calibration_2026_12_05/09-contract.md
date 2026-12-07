# The calibration contract, as read from the code (not assumed)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:14:24Z |
| Status | active |

## Table of contents

- [The loop](#the-loop)
- [The numbers §11.4.285 fixes, and where they come from](#the-numbers-114285-fixes-and-where-they-come-from)
- [What makes a row calibratable (and why most real rows are not)](#what-makes-a-row-calibratable-and-why-most-real-rows-are-not)
- [What actually gates enforcement at runtime](#what-actually-gates-enforcement-at-runtime)
- [§11.4.285's two recalibration triggers — found MISSING, now implemented](#114285s-two-recalibration-triggers-found-missing-now-implemented)

Source of truth: `scripts/jev/jev-calibrate.sh` header + body, `scripts/jev/lib_calibrate_rows.sh`,
`scripts/jev/lib_decide.sh`, `scripts/jev/jev-calibrate-schedule.sh`.

## The loop

| Step | Implemented by | Detail |
| --- | --- | --- |
| 1. shadow-log | the gate (`jev-gate.sh`, toolkit) | writes `$JEV_STATE_DIR/decisions.jsonl` (and, when sampled, `calibration-samples.jsonl`). Shadow mode records the decision; it does not act on it. |
| 2. read | `jev-calibrate.sh` | reads BOTH `decisions.jsonl` and `calibration-samples.jsonl`. |
| 3. sample | `jev-calibrate.sh` | DETERMINISTIC: sort the type's rows by `ts`, take every k-th to reach `--sample` (default 50/type). |
| 4. label | `JEV_CALIBRATE_ALIAS_CMD` | the project's main LLM, headless. The Jev answer is deliberately NOT shown to the labeler (showing it would anchor the label and inflate agreement). Reply must be JSON `{"label": ...}`; a parse failure is counted as `label_error` and **never guessed**. |
| 5. compare | `jev-calibrate.sh` (awk) | per type: overall agreement + 0.1-wide confidence bins. `recommended_threshold` = the LOWEST bin whose empirical agreement ≥ floor. |
| 6. promote | `jev-calibrate.sh` | a type enters `enforce` only when `n_labeled >= MIN_SAMPLE` **AND** a qualifying bin exists. A previously promoted type that now fails is DEMOTED to shadow, loudly. |
| 7. write | `jev-calibrate.sh` | atomic `$JEV_CONFIG_DIR/jev-thresholds.json` (+ a mirror in `$JEV_EVIDENCE_DIR`), tmp+rename, previous file kept as `jev-thresholds.<epoch>.json`, newest 5 retained. Also writes `$JEV_STATE_DIR/jev-calibration-status.json`. |

## The numbers §11.4.285 fixes, and where they come from

- **floor = 0.90** — `JEV_CALIBRATE_FLOOR`, default `0.90` (env-overridable).
- **minimum sample = 30** — `JEV_CALIBRATE_MIN_SAMPLE`, default `30` (env-overridable).
- **sample target = 50/type** — `--sample`, default `50`.
- Both are also stamped into every thresholds file and status record (`floor`, `min_sample`), so a verdict
  can be re-read later without knowing the environment that produced it.

## What makes a row calibratable (and why most real rows are not)

`lib_calibrate_rows.sh` requires, per row: `question` (string), `criteria` (non-empty object), a non-empty
`answer`, and `state_text` (non-blank) **or** a `label_hint` (test seam). The type key is derived, never the
question prose: `question_type` → `.type`/`.question_name`/`.name` → the criteria SHAPE (`allow|ask|deny` →
`gate`, `true|false` → `risky`, else `crit_<keys>`) → the question text only as a legacy last resort.

A row lacking any of these is counted in `skipped_uncalibratable` and reported. It is never labeled blind —
which is correct, because without the state text no labeler can know what was decided.

## What actually gates enforcement at runtime

`jev_effective_mode` in `lib_decide.sh` is the ONE decision. `enforce` requires ALL of:
1. the request is `enforce`;
2. every resolved base URL is loopback (an empty/unresolvable base → shadow, fail closed);
3. a fresh detection record with a qualifying local endpoint (`local-llmctl`, `llmctl-<profile>`, loopback);
4. a thresholds file with a **promoted** per-type entry whose numeric threshold is in `(0,1]`;
5. every qualifying profile passes `llmctl require-validated <profile>` under `LLMCTL_VALIDATE_STRIct=1`.

Any failure → `shadow`, with the reason. Note item 4: a thresholds file that exists but has no promoted
entry is *not* enough to enforce — the file's presence alone never enforces anything.

## §11.4.285's two recalibration triggers — found MISSING, now implemented

§11.4.285 requires recalibration when **the constitution updates** or **the decision-model version changes**.
Measured before this work: neither `jev-calibrate.sh` nor `jev-calibrate-schedule.sh` referenced a
constitution revision or a model version at all — the loop ran on timers and on a new-sample count only.

Implemented in this change:
- `lib_decide.sh`: `jev_constitution_sha`, `jev_decision_model_id`, `jev_inputs_fingerprint`
  (`constitution=<sha>;decision_model=<id>`; unresolvable inputs are named `nogit`/`unknown`, never guessed).
- `jev-calibrate.sh`: records that fingerprint in the status file it already writes.
- `jev-calibrate-schedule.sh`: new `--run stale` kind + `--print-fingerprint`, and new
  `jev-calibrate-stale.{service,timer}.in` (hourly) so the trigger is automatic. `stale` runs the calibration
  when the live fingerprint differs from the recorded one **or nothing has ever been calibrated**, and SKIPS
  when they match — the false-run guard in the other direction.
