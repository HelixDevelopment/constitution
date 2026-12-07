# llm-alias-health Manual — the alias health engine (`scripts/llm-alias-health/`)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:26:44Z |
| Status | active |
| Status summary | Reference for `llm-alias-health`: the four flags, the YAML config schema and its validation rules, the closed status vocabulary, the health/evidence/event artefacts, the native-preferred ranking, and the exit-code contract. |
| Authority | The Go source governs. §11.4.196(A) (native-alias-first priority), §11.4.196(B) (per-alias real-signal limit tracking), §11.4.187 (multi-track ruler orchestration), §11.4.28(C) (exec-decoupling), §11.4.69 (evidence), §11.4.116 (event stream), §11.4.10 (credentials), §11.4.6 (no-guessing). Where this document and the source disagree, the source is right and this document is wrong. |
| Scope | Universal (§11.4.17). It is project-agnostic by construction: every alias, path and credential variable *name* comes from a consumer-owned YAML config, never from the binary. |
| Measured | 2026-12-04, read from `cmd/llm-alias-health/` at the revision of this document. Flag names, defaults, ranking tables and validation errors are quoted from the source, not recalled. |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

## Table of contents

- [Contents](#contents)
- [1. What the engine is for](#1-what-the-engine-is-for)
- [2. The two processes, and why it is not a library](#2-the-two-processes-and-why-it-is-not-a-library)
- [3. Command reference](#3-command-reference)
- [4. Config schema](#4-config-schema)
- [5. Config validation, in full](#5-config-validation-in-full)
- [6. The status vocabulary](#6-the-status-vocabulary)
- [7. `health.json` and its ranking](#7-healthjson-and-its-ranking)
  - [7.1 The ranking](#71-the-ranking)
- [8. Evidence and the event stream](#8-evidence-and-the-event-stream)
- [9. The bridge protocol](#9-the-bridge-protocol)
- [10. Exit codes](#10-exit-codes)
- [11. Build and test](#11-build-and-test)
- [12. Honest limits](#12-honest-limits)


Related: [alias health guide](../guides/llm_alias_health_guide.md) · [alias health FAQ](../faq/llm_alias_health_faq.md) · [multitrack manual](multitrack_manual.md) · [script companion docs](../scripts/README.md)

## Contents

- [1. What the engine is for](#1-what-the-engine-is-for)
- [2. The two processes, and why it is not a library](#2-the-two-processes-and-why-it-is-not-a-library)
- [3. Command reference](#3-command-reference)
- [4. Config schema](#4-config-schema)
- [5. Config validation, in full](#5-config-validation-in-full)
- [6. The status vocabulary](#6-the-status-vocabulary)
- [7. `health.json` and its ranking](#7-healthjson-and-its-ranking)
- [8. Evidence and the event stream](#8-evidence-and-the-event-stream)
- [9. The bridge protocol](#9-the-bridge-protocol)
- [10. Exit codes](#10-exit-codes)
- [11. Build and test](#11-build-and-test)
- [12. Honest limits](#12-honest-limits)

## 1. What the engine is for

The engine answers one question per configured alias, on demand and out of band: **is this alias
usable right now, or is it rate-limited, quota-exhausted, or broken?**

That question has to be answered *before* dispatching work if a multi-track ruler is to choose a
healthy alias rather than discovering unhealthiness when a worker fails. §11.4.196(A) requires
native aliases to outrank providers while any native is operational; §11.4.196(B) requires
"operational?" to come from real captured signals, never a guess. This engine is the mechanism the
constitution's own reference implementation uses to produce those signals.

It replaces a *reactive* cooldown-only rotation (learn about a dead alias when a dispatch fails) with
a *proactive* out-of-band probe (ask first, then dispatch).

## 2. The two processes, and why it is not a library

The binary never speaks a provider's API itself. For every alias it **execs** the LLMsVerifier
`claude-alias-probe` bridge binary, whose path is injected through config (`llmsverifier_bin`).

The reason is decoupling at the process boundary (§11.4.28(C) exec-decoupling): this utility does
not import LLMsVerifier as a Go dependency, so either side can be rebuilt, re-pinned or replaced
without dragging the other through a module graph. The cost is a wire contract that both sides
maintain independently — see [§9](#9-the-bridge-protocol).

```text
llm-alias-health                     bridge (claude-alias-probe)
  reads YAML config                    probes one alias
  per alias: exec ------------------>  returns one JSON report on stdout
  classifies verdict                   (verdict, latency_ms, model, sentinel_matched, …)
  writes evidence + events
  atomically rewrites health.json
```

## 3. Command reference

`llm-alias-health` takes exactly four flags. There are no subcommands.

| Flag | Default | Required | Meaning |
| --- | --- | --- | --- |
| `-config` | *(empty)* | **yes** | Path to the YAML health config |
| `-health-out` | `health.json` | no | Path of the atomically-rewritten snapshot |
| `-events-out` | `events.jsonl` | no | Path of the append-only JSONL event trail |
| `-evidence-dir` | *(empty)* | **yes** | Directory for the per-alias evidence JSON files |

```bash
go build -o bin/llm-alias-health ./cmd/llm-alias-health
./bin/llm-alias-health \
  -config health_config.yaml \
  -health-out health.json \
  -events-out events.jsonl \
  -evidence-dir qa-results/llmsverifier_pwu3/evidence
```

Two of the four are mandatory: a missing `-config` or `-evidence-dir` is a config error, exit `2`,
with the message `config error: -config is required` or
`config error: -evidence-dir is required` on stderr. A directory that cannot be created is also a
config error: `config error: cannot create -evidence-dir "<path>": <reason>`.

`-config` must be given explicitly; there is no default discoverable location and no environment
variable for it. The flag set uses `flag.ContinueOnError` and writes to stderr, so an unknown flag
prints the usage block and exits `2` rather than panicking.

## 4. Config schema

```yaml
llmsverifier_bin: /path/to/claude-alias-probe   # required
timeout_seconds: 60                             # optional, default 60
sentinel_prefix: "LLM_ALIAS_HEALTH_"            # optional, default shown
aliases:
  - alias: claude1
    kind: native                # native | provider-native | provider-router
    config_dir: /home/user/.claude-claude1
    model: claude-opus-4-8      # optional
  - alias: zai-glm-router
    kind: provider-router
    base_url: http://127.0.0.1:3456
  - alias: some-provider
    kind: provider-native
    base_url: https://api.example.com
    auth_token_env: SOME_PROVIDER_TOKEN   # the NAME of the env var holding the secret
```

Per-alias keys, all read with YAML tags (unknown keys are ignored by the decoder):

| Key | Type | Required when | Meaning |
| --- | --- | --- | --- |
| `alias` | string | always | Unique alias name; also the evidence file's basename |
| `kind` | enum | always | `native` \| `provider-native` \| `provider-router` |
| `config_dir` | string | `kind: native` | That account's Claude config directory |
| `base_url` | string | `kind: provider-native`, `provider-router` | The provider or router endpoint |
| `auth_token_env` | string | `kind: provider-native` | **Name** of the env var holding the token |
| `model` | string | never | Optional model id, forwarded as `--model` |
| `api_key_env` | string | never | Optional; forwarded as `--api-key-env` for `provider-router` when set |

Top-level keys: `llmsverifier_bin` (required), `aliases` (required, non-empty),
`timeout_seconds` (optional; a value `<= 0` is replaced by the default 60),
`sentinel_prefix` (optional; empty is replaced by the default).

**No secret is ever stored in this file** — only the *name* of the environment variable that holds
one (§11.4.10). That is why the keys are `auth_token_env` and `api_key_env` rather than
`auth_token` and `api_key`.

## 5. Config validation, in full

`parseConfig` returns an error — exit `2`, nothing probed, nothing written — on any of these. The
messages are quoted exactly:

| Condition | Error |
| --- | --- |
| YAML cannot be parsed | `parse config yaml: <err>` |
| `llmsverifier_bin` empty | `config: llmsverifier_bin is required` |
| `aliases` empty | `config: aliases must be non-empty` |
| `alias` empty | `config: aliases[<i>].alias is required` |
| duplicate `alias` | `config: duplicate alias "<name>" at aliases[<i>]` |
| unknown `kind` | `config: aliases[<i>] (<alias>): invalid kind "<k>" (must be native\|provider-native\|provider-router)` |
| `native` without `config_dir` | `config: aliases[<i>] (<alias>): kind=native requires config_dir` |
| `provider-native` without `base_url` | `config: aliases[<i>] (<alias>): kind=provider-native requires base_url` |
| `provider-native` without `auth_token_env` | `config: aliases[<i>] (<alias>): kind=provider-native requires auth_token_env` |
| `provider-router` without `base_url` | `config: aliases[<i>] (<alias>): kind=provider-router requires base_url` |

Note the asymmetry: `api_key_env` is accepted but **not** required for any kind. A `provider-router`
entry without it simply does not get an `--api-key-env` flag forwarded.

## 6. The status vocabulary

Closed set of five, and the fifth is the important one:

| Status | Produced when |
| --- | --- |
| `ok` | The bridge reported `verdict: "ok"` |
| `rate_limited` | The bridge reported `verdict: "rate_limited"` |
| `quota_exceeded` | The bridge reported `verdict: "quota_exceeded"` |
| `failed` | The bridge reported `verdict: "failed"` |
| `unknown` | **Anything else**: the bridge could not be run at all (missing binary, crash, timeout), its stdout could not be parsed as a report, or it reported a verdict string outside the closed set |

`unknown` is never conflated with `ok`. `statusFromBridge` returns `unknown` whenever `execErr != nil`
— before it even looks at the verdict — and also when the verdict is not one of the four accepted
strings. The source comment states the rule: a killed subprocess or a provider-down condition "must
be visibly distinguishable from a genuine content determination".

This matters for §11.4.196(B): a limit state derived from `unknown` is not a limit state. Only
`rate_limited` and `quota_exceeded` are real captured limit signals; `unknown` is the honest
"could not determine" that must be surfaced, not silently converted.

## 7. `health.json` and its ranking

The snapshot is a single JSON document, rewritten atomically (temp file then rename) so a reader
never sees a torn write (§11.4.116):

```json
{
  "generated_at": "2026-12-04T18:18:16Z",
  "aliases": [
    {
      "alias": "claude1",
      "kind": "native",
      "status": "ok",
      "latency_ms": 812,
      "model": "claude-opus-4-8",
      "checked_at": "2026-12-04T18:18:10Z",
      "evidence": "qa-results/.../claude1.json"
    }
  ]
}
```

`retry_after_s` appears only when the bridge supplied a retry-after value.

### 7.1 The ranking

`rankAliases` sorts in place, and the order is deterministic with three keys:

1. **status**, healthiest first: `ok` (0) → `rate_limited` (1) → `quota_exceeded` (2) → `failed` (3)
   → `unknown` (4);
2. **kind**, within equal status: `native` (0) → `provider-native` (1) → `provider-router` (2);
3. **alias name**, alphabetically, as the deterministic tie-break (§11.4.50).

The second key is the §11.4.196(A) priority expressed as data: a native account is the operator's own
paid seat, so among equally healthy aliases it comes first. This is a *structural* preference — a
native alias beating a provider is a property of the comparator, not of the order the config happens
to list them in.

## 8. Evidence and the event stream

Two artefacts per run, plus one file per alias.

**Per-alias evidence** — `<evidence-dir>/<alias>.json`, always attempted for every alias, including
the ones that failed:

```json
{
  "alias": "claude1",
  "kind": "native",
  "status": "ok",
  "checked_at": "2026-12-04T18:18:10Z",
  "report": { "verdict": "ok", "latency_ms": 812, "model": "claude-opus-4-8", "sentinel_matched": true },
  "exec_error": ""
}
```

`report` is present when the bridge answered; `exec_error` is present when it did not. An evidence
write that fails is **not** fatal — the engine prints
`llm-alias-health: WARNING: could not write evidence for alias "<alias>": <reason>` on stdout and
continues with the remaining aliases (§11.4.85: one bad alias must never take down the report for
every other alias).

**Event trail** — append-only JSONL at `-events-out`, one object per event:

| Field | Meaning |
| --- | --- |
| `ts` | timestamp |
| `alias` | the alias the event concerns |
| `event` | `probe_start`, `probe_result` or `probe_error` |
| `status` | the classified status (on result/error events) |
| `detail` | bridge detail or exec error text |
| `evidence` | path of the per-alias evidence file |

Event-append failures are ignored (`_ = appendEvent(...)`) — the trail is telemetry, never a reason
to lose the health snapshot.

## 9. The bridge protocol

Per alias, the engine execs `llmsverifier_bin` with:

| Flag | Sent when |
| --- | --- |
| `--kind <kind>` | always |
| `--sentinel <value>` | always — `sentinel_prefix` + 8 random hex characters, generated **per alias per run** |
| `--timeout <seconds>` | always — from `timeout_seconds` |
| `--model <id>` | when `model` is set |
| `--config-dir <dir>` | `kind: native` |
| `--base-url <url>` | `provider-native` and `provider-router` |
| `--auth-token-env <NAME>` | `kind: provider-native` |
| `--api-key-env <NAME>` | `provider-router`, when `api_key_env` is set |

The sentinel is the anti-replay measure: it is unique per alias per run, so a stale cached reply
from an earlier probe cannot be mistaken for a fresh one. The bridge is expected to echo it back as
`sentinel_matched: true`.

The bridge's expected JSON output shape (mirrored as a local struct, deliberately **not** imported):

| Field | Type | Notes |
| --- | --- | --- |
| `verdict` | string | one of the four accepted verdicts |
| `retry_after_seconds` | int | optional |
| `detail` | string | optional |
| `latency_ms` | int | |
| `model` | string | |
| `sentinel_matched` | bool | |
| `observed` | string | optional |

Schema drift between the two definitions is a real risk of the exec-decoupling choice; the paired
mutation test in `probe_mutation_test.go` exists to make a drift visible rather than silently
swallowed.

## 10. Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The sweep completed. **A per-alias probe failure is reflected in `health.json` and is not a command failure** |
| `2` | Config or usage error: bad flags, unparseable or invalid config, unwritable `-evidence-dir` |

There is no third code, and this is deliberate. The command's job is to *report* health, not to *be*
healthy; exiting non-zero because one alias is rate-limited would abort the report for every other
alias. Consumers must therefore read `health.json`, never the exit status, to learn anything about
an alias.

## 11. Build and test

```bash
cd scripts/llm-alias-health
go build -o bin/llm-alias-health ./cmd/llm-alias-health
go test -p 2 ./...
```

The default suite is hermetic: unit tests (config parsing, status mapping, ranking, atomic write),
a full-sweep end-to-end run against the controllable stub bridge in `testdata/stubbridge`, stress
(100-iteration latency percentiles, 10-way concurrency) and chaos (corrupted, empty, missing-binary,
hung-subprocess, unwritable-evidence-dir and pre-corrupted-events-file inputs — each must degrade
honestly and never fabricate an `ok`).

```bash
go test -p 2 -tags integration ./...
LLM_ALIAS_HEALTH_TEST_BRIDGE_BIN=<built-bridge-path> go test -p 2 -tags integration ./...
```

The integration tag drives the **real** LLMsVerifier bridge (one quota-minimal `claude -p` call via
`ccr`). Per §11.4.289 that is the only class of run that proves live behaviour; the hermetic suite
proves the engine's contract, not a provider's state.

## 12. Honest limits

1. **It does not decide anything.** The engine produces a ranked snapshot. Which alias a track
   actually receives is the ruler's decision (§11.4.187); this binary is an input to it, not the
   orchestrator.
2. **It does not start, stop or reconfigure any model.** Starting a local decision model is
   §11.4.291's capacity-aware placement, a different mechanism with its own verdicts.
3. **`unknown` is not a health verdict.** It means the probe could not determine anything. Counting
   `unknown` as a limit state, or as healthy, is a §11.4.6 violation.
4. **Ranking is a preference, not a guarantee.** A `provider-router` in `ok` state still sorts below
   any `ok` native; but nothing here verifies that the *bridge* reported `ok` truthfully. Bridge
   honesty is LLMsVerifier's obligation.
5. **The wire contract is maintained by hand.** Two independent struct definitions (this one and the
   bridge's) must stay compatible; only the mutation test stands between a silent drift and a silently
   mis-classified alias.
6. **No persistence of history.** `health.json` is a point-in-time snapshot, atomically replaced each
   run. The event trail is the only record of the past, and it is append-only JSONL — nothing rotates
   or compacts it.
7. **Concurrency:** the atomic write makes concurrent *readers* safe. Two concurrent *sweeps* writing
   the same `-health-out` are last-writer-wins; nothing in the engine coordinates that.
8. **No claim about live provider behaviour here.** This document describes the engine. Whether a
   given alias actually rate-limits at a given volume is a live-provider question (§11.4.289/§11.4.290),
   **UNCONFIRMED** from this document's vantage point.
