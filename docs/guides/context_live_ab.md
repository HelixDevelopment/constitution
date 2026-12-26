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

The cap is 260 (the operator's confirmed answer Q9). It is enforced in code: `HARD_CAP_MAX = 260` is a constant the limits file may lower but never raise, a plan above the cap is refused, a plan equal to the cap is allowed, and the cap counts STARTED processes in a global, append-only, hash-chained start ledger (default `~/.local/state/helix-live-ab`, override `LIVE_AB_STATE_DIR`): a row is written and fsynced under a file lock BEFORE each process is started, so a rate-limited run, a timeout, an exception after the start, a parallel invocation and a new `--out` all still count. A corrupt, gapped, re-chained or shortened ledger refuses everything (fail closed); deleting the ledger together with its head file cannot be detected, and that is stated here as a limit. The one `claude --version` call per invocation is not counted. The limits file records `planned_runs: 246`; a plan that does not match it is refused.

## Guards

Live mode refuses (exit 2) or skips (exit 4, never a pass) unless all hold:

- the alias class is `subscription`, and none of the pay-as-you-go variables listed in the limits file is set (no pay-as-you-go key is ever used);
- the credential is read only by variable name (`subscription_token_var`), only a prefix test is applied to its value, and the value is never printed, logged or stored: the exact value (plain and JSON-escaped), any string with the token prefix and any `sk-ant-` shaped string are redacted from the stored child output (transcripts are mode 0600 in a 0700 directory); the child process gets a fresh minimal environment (a fresh fake HOME for every run, PATH, TMPDIR, LANG and that one variable);
- a code floor holds whatever the limits file says: `ANTHROPIC_API_KEY` and `ANTHROPIC_AUTH_TOKEN` set in the environment always refuse, a token starting with `sk-ant-api` always refuses, and a limits file that names such a variable as the credential or such a prefix as a subscription prefix refuses (§11.4.301); the gate checks the floor and the limits list;
- the limits file declares the CLI identity (`cli_identity`: binary name, sha256, version substring) and the `effort` setting. Live mode refuses when either is undeclared. A run is classed `live` only when the binary that answered matches the declared identity (path, sha256, version recorded in the record); otherwise it is `unverified-binary` and never counted. A live-class run also needs a provider response id (message or request id), else it is `invalid`;
- a tier is resolved: the cheapest tier by the explicit `cost_rank` table (lower is cheaper; ranks must be unique integers, listing order decides nothing) whose **confirmed** context window holds the full arm (§11.4.301 cost tier). The windows ship as `null` with `UNCONFIRMED`; the operator records the real values. `fable` and `haiku` are refused in code in any tier name or model id (a tier must be a pinned sonnet or opus id), and the provider-reported model must equal the requested one or the run is `invalid`;
- the probe corpus and the task set match their frozen hashes;
- both arm roots exist and are different directories, and `claude` is on `PATH`.

Per-run bounds: a timeout per run, a maximum of runs per invocation, a total wall-clock bound, a stop on the first rate-limited run and a stop after `max_consecutive_invalid` invalid runs in a row (partial results are kept and the summary says `incomplete`, exit 3). A rate-limited run is recognised from the captured signature (§11.4.187/§11.4.196): a row with `isApiErrorMessage` true and an `apiErrorStatus`/`api_error_status` of 429, a bare 429 status, usage objects that are only `<synthetic>` or zero-output, or rate-limit text on stderr with no usage rows. It is recorded `rate_limited`, which is NOT terminal (it can be run again later, and it counts as a start).

## How a result is measured

Each run writes one machine record (`runs/<id>.json`), a transcript with its sha256 and a ledger line. Token figures come only from the provider's own usage fields (`input`, `cache_creation`, `cache_read`, `output`), parsed by `session_usage.py`; a run without usage rows is `invalid`, never zero. The bytes/4 figure appears only under the key `proxy`, labelled as a proxy. Records made by a fixture runner carry `evidence_class: gate-logic-fixture` and the report never counts them (§11.4.289). `failed` and `invalid` runs are terminal; nothing is retried until green. The record also carries the binary path and sha256, the CLI version, the declared effort, the provider message and request ids, the arm content hash and the start-ledger sequence number. Sandbox and sensitivity runs each get a fresh private copy of their directory. The report refuses to compare records that mix models, CLI versions, binaries, efforts or arm contents.

## Running it (operator only)

1. Prepare two checkouts of the same commit: one with the full carriers, one with the thin form (the thin arm uses the core files and `claudeMdExcludes`; no tracked carrier changes).
2. Record the real context windows of the candidate tiers in `config/context/live_run_limits.json`.
3. Export only the subscription token variable; unset every pay-as-you-go variable.
4. `python3 scripts/context/live_ab.py plan --out OUT` and `run --out OUT` (dry-run) first.
5. Then `run ... --live --arm-root full=DIR --arm-root thin=DIR` in separate invocations; repeat until `summary.json` says `complete`.
6. `python3 scripts/context/live_ab.py report --results OUT --out OUT/report.json --static gemini=BEFORE:AFTER` for each platform that cannot be run live.

## Reading the report

`report.json` / `report.md` give, per field, the mean of the full and thin arms, the mean, minimum and maximum of the per-pair saving (1 - thin/full) and an approximate 95% interval. The interval is a normal approximation over pairs; repeats of one task are not independent, so it is optimistic. Fields are never summed (a lower total caused only by `cache_read` is not a saving). A pair whose full-arm figure is zero is listed as `baseline_zero_pairs` and the text says `baseline zero - saving undefined`; it is never shown as a 0.0 saving. The report also names every run not counted (failed, invalid, rate limited) by probe or shape and arm, and has a sensitivity section (the 12 one-rule-removed runs against the thin arm). Adherence is reported per probe: regressions (full passes 3 of 3, thin fails), unstable probes (more than 4 means the corpus needs revision), and UNJUDGED probes, which are neither passes nor fails. Carriers of platforms that cannot be run live appear under `static_proof`, labelled STATIC PROOF, not a live measurement, with the bytes/4 proxy.

## Honest limits

- Sessions are single-prompt surrogates: each session run sends the numbered turn texts in ONE call. There is no multi-turn resume, no real compaction and no subagent call, so the compaction and subagent criteria of the plan are NOT measured by this harness; records carry `session_mode: single-prompt-surrogate` and the undriven shape keys, and the report says so. Real multi-turn sessions are owed.
- The harness is untested against a real CLI. The `claude` flags it uses (`-p --output-format stream-json --verbose --model --no-session-persistence`) were read from `claude --help`; permission handling for tool use inside a run is whatever the arm checkout's settings say, and was not exercised.
- Only 5 of the 36 probes (P01, P12, P19, P23, P31) have a mechanical judge, and those judges inspect tool-call text only. The other probes need sandbox state or ledger checks that are owed; they are UNJUDGED. The sandbox repositories and the per-rule-removed sensitivity checkouts are not built by this harness; without `--sandbox-root` and `--sensitivity-root` those runs are skipped, so a complete 246-run campaign needs them prepared.
- The prefix-hash-per-turn pass criterion cannot be read from usage fields and is not measured; the 20% and 40% criteria are judged by the reader from the report.
- The subscription token prefix (`sk-ant-oat`) is an assumption and marked UNCONFIRMED (`subscription_token_prefixes_status` in the limits file), as are the CLI identity and the effort until the operator fills them; a different real prefix makes live mode refuse until the limits file is corrected.
- The result names one model and one CLI version and may not transfer to another; the report refuses to compare records that mix them.
- The tests are gate-logic unit tests (176 cases, 87 engine mutants (the reviewer mutants of the round-1 review adopted: R1 is superseded by the start ledger, the other 15 map to a mutant here; four equivalent mutants are documented in the test file), a gate with 26 cases and 18 mutants); the child process in the real-runner tests is a fixture script, labelled gate-logic. They prove the harness decides correctly on declared inputs; they prove nothing about a live run.

## Related

[live_ab](../scripts/live_ab.md), [test_live_ab](../scripts/test_live_ab.md), [cm_live_ab_harness](../scripts/cm_live_ab_harness.md), `scripts/context/session_usage.py`, the plan WP8 and section 5.
