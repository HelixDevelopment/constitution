# Context live A/B — the WP8 harness guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-26 |
| Last modified | 2026-12-26T12:00:00Z |
| Status | active |

## Table of contents

- [What this is](#what-this-is)
- [What it plans](#what-it-plans)
- [Guards](#guards)
- [How a result is measured](#how-a-result-is-measured)
- [Running it (operator only)](#running-it-operator-only)
- [Reading the report](#reading-the-report)
- [Honest limits](#honest-limits)
- [Related](#related)

## What this is

The harness for the live comparison of the context-efficiency plan (WP8, `docs/superpowers/plans/2026-12-24-context-efficiency.md`, section 5): the full carrier arm (`full`) against the thin/core form arm (`thin`). This change ships the harness, its tests and its gate. **No live run has been made.** No test, gate or document of this change starts a real `claude`, `kimi`, `pi` or `opencode`, or touches the network. The live flag exists only for the operator.

## What it plans

246 runs, computed from the frozen inputs, never typed in:

| Part | Count | How |
| --- | --- | --- |
| Probe runs | 216 | 36 probes (`config/context/probe_corpus.json`) x 3 repeats x 2 arms |
| Sensitivity runs | 12 | one per L0-rule probe, thin arm with that one rule removed |
| Sessions | 18 | 3 shapes (10 turns; 30 turns with a compaction; 10 turns with a subagent) x 3 repeats x 2 arms |

The cap is 260 (the operator's confirmed answer Q9). It is enforced in code: `HARD_CAP_MAX = 260` is a constant the limits file may lower but never raise, a plan above the cap is refused, a plan equal to the cap is allowed, and the ledger counts executed live runs across invocations so a resumed campaign cannot pass the cap. The limits file records `planned_runs: 246`; a plan that does not match it is refused.

## Guards

Live mode refuses (exit 2) or skips (exit 4, never a pass) unless all hold:

- the alias class is `subscription`, and none of the pay-as-you-go variables listed in the limits file is set (no pay-as-you-go key is ever used);
- the credential is read only by variable name (`subscription_token_var`), only a prefix test is applied to its value, and the value is never printed, logged or stored; the child process gets a fresh minimal environment (fake HOME, PATH, TMPDIR, LANG and that one variable);
- a tier is resolved: the cheapest tier whose **confirmed** context window holds the full arm (§11.4.301 cost tier). The windows ship as `null` with `UNCONFIRMED`; the operator records the real values. `fable` is refused in code in any tier name or model id, and the provider-reported model must equal the requested one or the run is `invalid`;
- the probe corpus and the task set match their frozen hashes;
- both arm roots exist and are different directories, and `claude` is on `PATH`.

Per-run bounds: a timeout per run, a maximum of runs per invocation, a total wall-clock bound, and a stop on the first rate-limit reply (partial results are kept and the summary says `incomplete`, exit 3).

## How a result is measured

Each run writes one machine record (`runs/<id>.json`), a transcript with its sha256 and a ledger line. Token figures come only from the provider's own usage fields (`input`, `cache_creation`, `cache_read`, `output`), parsed by `session_usage.py`; a run without usage rows is `invalid`, never zero. The bytes/4 figure appears only under the key `proxy`, labelled as a proxy. Records made by a fixture runner carry `evidence_class: gate-logic-fixture` and the report never counts them (§11.4.289). `failed` and `invalid` runs are terminal; nothing is retried until green.

## Running it (operator only)

1. Prepare two checkouts of the same commit: one with the full carriers, one with the thin form (the thin arm uses the core files and `claudeMdExcludes`; no tracked carrier changes).
2. Record the real context windows of the candidate tiers in `config/context/live_run_limits.json`.
3. Export only the subscription token variable; unset every pay-as-you-go variable.
4. `python3 scripts/context/live_ab.py plan --out OUT` and `run --out OUT` (dry-run) first.
5. Then `run ... --live --arm-root full=DIR --arm-root thin=DIR` in separate invocations; repeat until `summary.json` says `complete`.
6. `python3 scripts/context/live_ab.py report --results OUT --out OUT/report.json --static gemini=BEFORE:AFTER` for each platform that cannot be run live.

## Reading the report

`report.json` / `report.md` give, per field, the mean of the full and thin arms, the mean, minimum and maximum of the per-pair saving (1 - thin/full) and an approximate 95% interval. The interval is a normal approximation over pairs; repeats of one task are not independent, so it is optimistic. Fields are never summed (a lower total caused only by `cache_read` is not a saving). Adherence is reported per probe: regressions (full passes 3 of 3, thin fails), unstable probes (more than 4 means the corpus needs revision), and UNJUDGED probes, which are neither passes nor fails. Carriers of platforms that cannot be run live appear under `static_proof`, labelled STATIC PROOF, not a live measurement, with the bytes/4 proxy.

## Honest limits

- The harness is untested against a real CLI. The `claude` flags it uses (`-p --output-format stream-json --verbose --model --no-session-persistence`) were read from `claude --help`; permission handling for tool use inside a run is whatever the arm checkout's settings say, and was not exercised.
- Only 5 of the 36 probes (P01, P12, P19, P23, P31) have a mechanical judge, and those judges inspect tool-call text only. The other probes need sandbox state or ledger checks that are owed; they are UNJUDGED. The sandbox repositories and the per-rule-removed sensitivity checkouts are not built by this harness; without `--sandbox-root` and `--sensitivity-root` those runs are skipped, so a complete 246-run campaign needs them prepared.
- The prefix-hash-per-turn pass criterion cannot be read from usage fields and is not measured; the 20% and 40% criteria are judged by the reader from the report.
- The subscription token prefix (`sk-ant-oat`) is an assumption and marked UNCONFIRMED; a different real prefix makes live mode refuse until the limits file is corrected.
- The result names one model and one CLI version and may not transfer to another; the report refuses to compare records that mix them.
- The tests are gate-logic unit tests (76 cases, 32 mutants for the engine, a gate with 13 cases and 8 mutants). They prove the harness decides correctly on declared inputs; they prove nothing about a live run.

## Related

[live_ab](../scripts/live_ab.md), [test_live_ab](../scripts/test_live_ab.md), [cm_live_ab_harness](../scripts/cm_live_ab_harness.md), `scripts/context/session_usage.py`, the plan WP8 and section 5.
