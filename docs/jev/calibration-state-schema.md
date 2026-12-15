# Calibration status file — the one shared schema

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-03 |
| Last modified | 2026-12-15T19:00:00Z |
| Status | active |
| Owner | `scripts/jev/jev-calibrate.sh` (producer); `scripts/jev/jev-status.sh` (the only reader of the raw file) |
| Contract test | `tests/jev/test_jev_calibration_contract.sh` (real producer, no hand-written consumer fixture, paired mutations) |

## Table of contents

- [The file](#the-file)
- [What consumers read (`jev-status.sh --json`)](#what-consumers-read-jev-statussh---json)
- [Changing the schema](#changing-the-schema)


Why this document exists: the producer wrote `last_run_ts` and `per_type.<type>.{promoted,agreement}`, but the banner and the
report read `.last_run`, `.promoted[]` and `.agreement`. The tests fed the consumers a file in the consumers' assumed shape,
so every test passed and the calibration alert could never fire. There is now ONE schema, ONE reader and a contract test that
runs the real producer.

## The file

Path: `$JEV_STATE_DIR/jev-calibration-status.json` (default `~/.local/state/jev/`), mode 0600, written atomically on every
non-dry run of `jev-calibrate.sh`, also when nothing was calibratable. Since round 5 (2026-12-15) a calibrated run stages
both copies of `jev-thresholds.json` and this file first and renames them only when all three are staged, this file last,
so a reader never sees new thresholds next to an old status. A failure before the renames (for example a read-only or
missing evidence directory) leaves all three unchanged and exits 3. A failure between two renames cannot be undone; the
run prints `COMMIT INCOMPLETE`, names the files, and exits 3. Schema version 1:

| Key | Type | Meaning |
| --- | --- | --- |
| `version` | int | always 1 |
| `last_run_ts` | number (epoch s) | clock of the last calibrator run |
| `result` | string | `calibrated`, `nothing-calibratable` or `no-decisions` |
| `floor`, `min_sample` | number, int | the promotion floor and minimum labelled sample used |
| `rows` | object | `total`, `calibratable`, `skipped_uncalibratable` |
| `per_type` | object | `<type>` -> `{n, agreement, promoted, mode, reason, label_errors, label_error_classes, not_attempted}` (`n` labelled rows, `agreement` 0..1, `promoted` bool, `mode` `shadow` or `enforce`; `reason` why the type was not promoted, for example `insufficient-sample (<n> < <min>)` (followed by the label-error and not-attempted counts when there were any) or `no-confidence-bin-meets-floor (<floor>)`, empty when promoted; `label_errors` calls that produced no comparable label, split in `label_error_classes` `{timeout, cmd_failed, unparseable, invalid_label}`; `not_attempted` sampled rows the run budget or the fail-fast stop left unlabelled. Errors and unattempted rows are never counted as agreement or as disagreement) |
| `demoted` | array of string | types that were promoted by the previous run and are now back in shadow |
| `samples_watermark_ts` | number | newest calibratable sample ts seen; the sample-size trigger counts rows newer than this |
| `next_due_ts`, `trigger_n` | number, int | advisory schedule values |
| `inputs_fingerprint` | string | constitution revision and decision-model id the calibration was earned against |
| `labeller` | object or null | how the labeller behaved (added 2026-12-09): `kind`, `timeout_s` (start of run), `timeout_final_s`, `timeout_source` (`env:...` fixed, or `adaptive:...`), `timeout_min_s`/`timeout_max_s`/`timeout_factor`, `measured_calls`, `latency_p50_s`/`latency_p90_s` (a timed-out call counts as its timeout, a lower bound; fast `cmd_failed` calls are excluded), `latency_censoring` (string: a fixed sentence that states that censoring rule inside the record itself, so a reader of the raw file does not take the percentiles for exact latencies; written since 2026-12-09, missing from this table until round 5), `parallelism` and `parallelism_inputs`, `budget_s`, `budget_exhausted`, `fail_fast`, `max_wave` (the largest number of calls one wave really started; 0 when no call started), `host_refused` (bool: the host was over its memory or thread reserve before a wave, so no further call started and the remaining rows are `not_attempted`), `host_refusal` (string: the measured reason, empty when not refused), `labeller_unavailable_run` (bool: the fail-fast stop fired in this run; it is run-wide, so later types are `not_attempted` and carry `labeller_unavailable: true`). Added 2026-12-15 (round 3): these four keys were written since 2026-12-09 but were missing here. A run that labels nothing carries the previous latency values over, so the next run's adaptive timeout keeps its history |

## What consumers read (`jev-status.sh --json`)

`calibration_status` is the raw file, passed through unchanged. `calibration_summary` is the derived view that the banner and
the report use; nothing else parses the raw file.

| Key | Derivation |
| --- | --- |
| `schema_ok` | `true` only when `last_run_ts` is a number and `per_type` is an object. `false` means producer/consumer drift: the banner and report print `UNREADABLE SCHEMA` instead of a silent `n/a` |
| `last_run_ts`, `last_run` | the producer's `last_run_ts`; `last_run` is the same instant as a UTC ISO string |
| `promoted` | sorted types whose `per_type.<t>.promoted` is `true` |
| `demoted` | the producer's `demoted`, sorted |
| `agreement` | n-weighted mean of `per_type.<t>.agreement` over types with `n > 0` (4 decimals); `null` when there is none |
| `types` | number of types in `per_type` |
| `result` | the producer's `result` |

The periodic status line (`jev-banner.sh --periodic`) emits when the `promoted` or `demoted` set changes, so a demotion
recorded by the calibrator produces `calibration demoted <type>` and `calibration un-promoted <type>`.

## Changing the schema

Change the producer, `calibration_summary` in `jev-status.sh`, this document and the contract test in one commit. The contract
test's paired mutations (renamed producer keys, a consumer reading the raw file, a flipped promoted selector) must keep failing
when the schema drifts; if a mutation stops being killed, the contract test has lost its teeth.
