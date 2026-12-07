# Jev live test matrix (J-07)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-03 |
| Last modified | 2026-12-03T15:42:46Z |
| Status | active |

## Table of contents

- [Test types](#test-types)
- [Scenario matrix](#scenario-matrix)
- [Honest limits](#honest-limits)

Runner: `tests/jev_live/run_matrix.sh [--only <section regex>]` (`KEEP=1` keeps the sandbox). Evidence:
`tests/jev_live/evidence/<UTC>/{verdicts/*.json,artifacts/*,results.tsv,summary.json}`; each verdict JSON carries
test id, type, evidence class, verdict, producing command, artifact sha256 and timestamp. Credentials are referenced by
variable NAME only (sandbox keys file resolves them from the operator keys file at source time; values are never printed or stored).

Evidence classes (§11.4.289): **LIVE** real system (real TypeSafe/OpenRouter, real gate, real `claude-providers`);
**GATE-LOGIC** offline or fixture (proves a gate decides, never that the system works);
**EXPECTED-RED** behaviour owned by a not-yet-landed item, asserted RED-first (flips to `FLIPPED-GREEN` when it lands).
Verdicts: PASS, FAIL, SKIP(reason), EXPECTED-RED, FLIPPED-GREEN. The runner exits non-zero only on FAIL.

## Test types

| Type | Test ids | Class |
| --- | --- | --- |
| unit | unit.risk_floor, unit.kill_switch, unit.fail_open | GATE-LOGIC |
| integration | integ.ranking, integ.cma_jev_env, integ.local_detected | LIVE / LIVE / LIVE (flipped: real sync registers priority-10 jev-local) |
| e2e | e2e.live_decision, e2e.hosted_never_enforces, e2e.dangerous_flagged | LIVE |
| automation | auto.bootstrap, auto.idempotent, auto.status_json | LIVE (sandbox HOME) |
| security | sec.argv_needle, sec.key_not_in_argv, sec.file_needle, sec.key_not_in_logs | LIVE, control-needled (§11.4.273) |
| stress | stress.parallel, stress.no_fallback | LIVE (24 runs, P8) |
| chaos | chaos.unreachable (LIVE), chaos.kill_midrequest (GATE-LOGIC fixture), chaos.402_failover, chaos.402_classified, chaos.openrouter_* | mixed |
| performance | perf.latency (p50/p95 vs 2000 ms budget) | LIVE |
| scaling | scale.ramp (1/2/4/8 workers) | LIVE |
| benchmarking | bench.after_arm (provider usage tokens), bench.before_arm | LIVE / SKIP |
| ux | ux.status_snapshot, ux.credits_line, ux.session_banner | GATE-LOGIC / LIVE (real OpenRouter remaining via --live-credits) / GATE-LOGIC (jev-banner.sh first line) |
| failure-path flood | flood.integrity, flood.rotation | GATE-LOGIC / EXPECTED-RED (no owner) |
| contract | contract.systemone | LIVE |
| key-state | keystate.present/placeholder/absent | LIVE |
| determinism | determ.three_runs (3 identical hashes, §11.4.50) | LIVE |

## Scenario matrix

Axes: TS = TypeSafe {ok, down}; OR = OpenRouter {ok, 402, down}; LM = local models {none, 1 fits, several fit};
K = key {present, placeholder, absent}; M = mode {shadow, enforce(local only)}.
Hosted endpoints are clamped to shadow by the gate (§11.4.279), so enforce is only meaningful for a local endpoint.

| Cell | Coverage |
| --- | --- |
| TS ok, key present, shadow | LIVE: e2e.live_decision, contract.systemone, perf/scale/stress |
| TS ok, any hosted endpoint, enforce requested | LIVE: e2e.hosted_never_enforces (clamped to shadow) |
| TS down (connection refused) | LIVE: chaos.unreachable, unit.fail_open (fallback=unreachable) |
| TS killed mid-request | GATE-LOGIC: chaos.kill_midrequest (stall fixture, then kill) |
| K placeholder | LIVE: keystate.placeholder (auth_rejected from real TypeSafe) |
| K absent | LIVE: keystate.absent (no_key, no request made) |
| OR ok | LIVE when credits exist: chaos.openrouter_live (currently not the case) |
| OR 402 (real) | LIVE: chaos.openrouter_402_live (classification must not be generic endpoint_error) |
| OR 402 (fixture) then TS | GATE-LOGIC fixture primary + live TypeSafe secondary: chaos.402_failover, chaos.402_classified |
| OR down | SKIP(reason: no safe way to take a third-party host down; the unreachable path is covered by chaos.unreachable) |
| LM none | LIVE-covered implicitly (hosted-only cache in integ.ranking) |
| LM 1 fits, decide unit running (8096) | PASS (LIVE): integ.local_detected |
| LM 1 fits, TLS gateway 8095 | SKIP(reason: llmctl CA not locatable on this host, sync-jev reports "not registered (curl rc 60)"; needs CMA_JEV_CA_FILE) |
| LM several fit | SKIP(reason: hardware/topology, one decide unit on this host; capacity placement owned by A4) |
| enforce on local endpoint | SKIP(reason: no validated local decision model, `llmctl require-validated` PASS required first, §11.4.277/.291) |
| shadow + calibration | not covered here: calibration consumer belongs to A2/J-04; add a calibrate test when it lands |
| Credits / banner / alerts | PASS: ux.credits_line (LIVE, --live-credits), ux.session_banner (GATE-LOGIC) |
| decisions.jsonl rotation | EXPECTED-RED: flood.rotation (no backlog owner; reported to conductor) |

## Honest limits

- bench.before_arm is SKIP: a BEFORE arm needs a frozen live agent workload with provider usage accounting; token savings stay UNCONFIRMED (§11.4.283 is not claimed).
- Fixture legs (chaos.kill_midrequest, the 402 fixture) are GATE-LOGIC and are never cited as proof that a provider works.
- A test environment without ambient scrubbing gives false results: an inherited `JEV_MODEL`/`JEV_CA_FILE` from an agent shell turned a healthy TypeSafe call into `endpoint_error` during development; the runner uses `env -i` for every gate call.
