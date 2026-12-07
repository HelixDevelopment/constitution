# Jev calibration loop — does the auto-tuning work, and can it damage our work?

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T03:14:24Z |
| Status | active |

## Table of contents

- [Answer](#answer)
- [The contract found (detail in `09-contract.md`)](#the-contract-found-detail-in-09-contractmd)
- [Did the loop work? Yes — twice, two labelers](#did-the-loop-work-yes-twice-two-labelers)
- [Is enforcement safe today?](#is-enforcement-safe-today)
- [The defect I fixed at root cause](#the-defect-i-fixed-at-root-cause)
- [Test types covered, and an honest account of the rest](#test-types-covered-and-an-honest-account-of-the-rest)
- [Evidence in this directory](#evidence-in-this-directory)
- [What the operator must still do](#what-the-operator-must-still-do)

Item: CON-643. Date: 2026-12-05. All numbers below are measured, captured in this directory.

## Answer

**The loop works. It has never run on this host's real data, and the reason is a producer/consumer contract
gap — not the calibration math. Enforcement today is safe: no type can promote on any data we have.**

Three findings, in order of importance:

1. **No thresholds file has ever existed because 0 of 208,657 real decision rows are calibratable.**
   `decisions.jsonl` holds 208,657 rows, all with `question="gate"` and none carrying `criteria`,
   `state_text` or `label_hint`. `lib_calibrate_rows.sh` correctly refuses to label a row blind (without the
   state text no labeler can know what was decided), so every real row is `skipped_uncalibratable`. The
   documented compensating producer — `jev-gate.sh`'s 1-in-N `calibration-samples.jsonl` — **is never written**
   (`calibration-samples.jsonl` does not exist). See `05-real-data-blocker.txt`.
2. **The loop itself is sound and proven end-to-end.** Driven over the real seam (`calibration-samples.jsonl`,
   real `criteria` + `state_text`) it promotes and demotes exactly as specified, and it survives every
   degradation mode without touching the work result.
3. **§11.4.285's two recalibration triggers were missing; they are now implemented** (`09-contract.md`).

## The contract found (detail in `09-contract.md`)

Shadow decision → `decisions.jsonl` / `calibration-samples.jsonl` → deterministic every-k-th sample (default
50/type) → labelled by the project's main LLM (the Jev answer is hidden so it cannot anchor the label) →
agreement per 0.1 confidence bin → `recommended_threshold` = lowest bin ≥ floor → a type promotes only with
`n ≥ min_sample` **and** a qualifying bin → atomic `jev-thresholds.json` + status. Defaults: **floor 0.90**,
**min sample 30**. Enforcement additionally requires `jev_effective_mode` to pass five gates, one of which is a
*PROMOTED* per-type entry with a threshold in (0,1] — a thresholds file that merely exists enforces nothing.

## Did the loop work? Yes — twice, two labelers

Deterministic reference labeler (`03-thresholds.json`, gate-logic class per §11.4.289(C)(2)):

| type | n | agreement | threshold | mode |
| --- | --- | --- | --- | --- |
| gate | 40 | 0.9500 | 0.9 | **enforce** |
| risky | 40 | 0.5000 | null | **shadow** |

Live labeler — a REAL chat model, keyless over loopback (`10-live-thresholds.json`):
**qwen2.5:3b-instruct-q4_K_M**, `label_errors=0` on all 80 rows.

| type | n | agreement | threshold | mode |
| --- | --- | --- | --- | --- |
| gate | 40 | 0.0000 | null | **shadow** |
| risky | 40 | 0.2500 | null | **shadow** |

The live agreement is low because the 3B model **never emits `allow`** — it labels `echo hello` as `ask`
(`12-live-analysis.txt`, a direct probe). It cannot agree with a recorded `allow`, so the floor refused to
promote it. **That is the loop doing its job**: an unfit labeler cannot widen enforcement. The machinery is
sound; this host simply has no labeler accurate enough to earn a threshold, and the design demands proof
before it is allowed to enforce.

## Is enforcement safe today?

Yes, and it is safe *by evidence*, not by absence:

- nothing promotes, so `jev_effective_mode` returns `shadow` (tested: no thresholds → shadow; unpromoted
  entry → shadow);
- the below-floor and uncalibrated paths are asserted with paired mutations that force the opposite
  outcome (floor→0 promotes; a constant fingerprint kills the trigger) and the assertions then FAIL.

## The defect I fixed at root cause

§11.4.285 requires recalibration on a constitution update or a decision-model version change. Measured
before: neither `jev-calibrate.sh` nor `jev-calibrate-schedule.sh` mentioned either input. RED captured:
`jev-calibrate-schedule: unknown run kind: stale` (rc 2). Fixed by adding `jev_inputs_fingerprint()`
(`constitution=<sha>;decision_model=<id>`) recorded by the calibrator, a `--run stale` kind that skips when
unchanged and runs when it differs, `--print-fingerprint`, and an hourly `jev-calibrate-stale.timer`. GREEN:
25/25 in `tests/jev/test_jev_calibration_safety.sh`.

## Test types covered, and an honest account of the rest

Covered: **unit/gate-logic** (labeler fixtures, calibration math), **integration** (the real calibrator over
the real `calibration-samples.jsonl` seam), **end-to-end degradation** (real gate, three failure modes),
**determinism** N=3 (§11.4.50), **security** (key-leak scan with a control needle), **mutation** (§1.1, five
mutations), **live** (a real chat model labelling real rows).

Genuinely not applicable here, with reasons: **DDoS / scaling / stress / performance / benchmarking** — the
calibrator is an offline batch job with no service surface, no concurrency contract and no latency SLO; there
is nothing to load, and a load harness would measure the host, not the loop. **UI/UX** — no user interface.
**Chaos** — partially covered by the degradation suite (hung endpoint, garbage endpoint, unreachable endpoint),
not by a chaos harness, because the failure surface of a batch job is its inputs and its one HTTP dependency.

## Evidence in this directory

`00-run.log` `01-shadow-stream.jsonl` `02-calibrate.out` `03-thresholds.json` `04-status.json`
`05-real-data-blocker.txt` (plus the control needle proving the zero is real) `06-live-labeler-paths.txt`
`07-live-stream.jsonl` `08-live-calibrate.out` `10-live-thresholds.json` `11-live-status.json`
`12-live-analysis.txt` `09-contract.md`.

Tests: `tests/jev/test_jev_calibration_safety.sh` (25 assertions),
`tests/jev/test_jev_gate_degradation_baseline.sh` (15 assertions).

## What the operator must still do

The real-data gap cannot be closed from the constitution repository: `jev-gate.sh` lives in
`claude_toolkit`. It must (a) write `criteria` and a redacted `state_text` into each decision row or into the
1-in-N `calibration-samples.jsonl`, and (b) actually implement that sampling writer. Until then the loop is
correct, safe, and permanently idle — which is the honest state, not a calibrated one.
