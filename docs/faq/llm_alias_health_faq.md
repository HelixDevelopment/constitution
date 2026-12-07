# llm-alias-health FAQ

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:26:44Z |
| Status | active |
| Status summary | Short answers to the questions people actually ask about `scripts/llm-alias-health/`, each tied to the source file or anchor that settles it. |
| Authority | The Go source governs. §11.4.196(A)/(B), §11.4.187, §11.4.28(C), §11.4.69, §11.4.116, §11.4.10. |
| Scope | Universal (§11.4.17). |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

## Table of contents

- [Contents](#contents)
- [Concepts](#concepts)
  - [What problem does this solve that a cooldown does not?](#what-problem-does-this-solve-that-a-cooldown-does-not)
  - [Is it part of the multitrack ruler?](#is-it-part-of-the-multitrack-ruler)
  - [Why does it shell out instead of calling the provider itself?](#why-does-it-shell-out-instead-of-calling-the-provider-itself)
  - [Where does the alias list come from?](#where-does-the-alias-list-come-from)
  - [Does it handle a provider that has no config_dir?](#does-it-handle-a-provider-that-has-no-config_dir)
- [Config](#config)
  - [`config error: -config is required` — but I passed a config](#config-error--config-is-required-but-i-passed-a-config)
  - [Can I put the API key directly in the YAML?](#can-i-put-the-api-key-directly-in-the-yaml)
  - [Why is `api_key_env` optional when `auth_token_env` is required?](#why-is-api_key_env-optional-when-auth_token_env-is-required)
  - [What happens if `timeout_seconds` is `0` or negative?](#what-happens-if-timeout_seconds-is-0-or-negative)
  - [Two aliases with the same name — which wins?](#two-aliases-with-the-same-name-which-wins)
- [Statuses](#statuses)
  - [Why is `unknown` separate from `failed`?](#why-is-unknown-separate-from-failed)
  - [My alias is `unknown`. Should I rebind away from it?](#my-alias-is-unknown-should-i-rebind-away-from-it)
  - [Which statuses are real limit signals?](#which-statuses-are-real-limit-signals)
  - [Does a lower-case or differently spelled verdict work?](#does-a-lower-case-or-differently-spelled-verdict-work)
- [The bridge](#the-bridge)
  - [How do I know the bridge is the problem and not the alias?](#how-do-i-know-the-bridge-is-the-problem-and-not-the-alias)
  - [What is the sentinel for?](#what-is-the-sentinel-for)
  - [Does the engine verify `sentinel_matched`?](#does-the-engine-verify-sentinel_matched)
  - [The bridge changed a field name and now everything is `unknown`. Why no warning?](#the-bridge-changed-a-field-name-and-now-everything-is-unknown-why-no-warning)
  - [Can I use a different bridge?](#can-i-use-a-different-bridge)
- [The snapshot and the ranking](#the-snapshot-and-the-ranking)
  - [Is it safe to read `health.json` while a sweep is running?](#is-it-safe-to-read-healthjson-while-a-sweep-is-running)
  - [Two sweeps at once — what happens?](#two-sweeps-at-once-what-happens)
  - [Why is my provider alias above another native alias?](#why-is-my-provider-alias-above-another-native-alias)
  - [Can I change the ranking?](#can-i-change-the-ranking)
  - [What does `retry_after_s` mean?](#what-does-retry_after_s-mean)
- [Operation](#operation)
  - [Exit 0 with a `rate_limited` alias — is that a bug?](#exit-0-with-a-rate_limited-alias-is-that-a-bug)
  - [What creates the evidence directory?](#what-creates-the-evidence-directory)
  - [Is a failed evidence write fatal?](#is-a-failed-evidence-write-fatal)
  - [Does the event trail rotate?](#does-the-event-trail-rotate)
  - [Can I run it in CI?](#can-i-run-it-in-ci)
- [What it does *not* do](#what-it-does-not-do)
  - [Does it fix a rate-limited alias?](#does-it-fix-a-rate-limited-alias)
  - [Does it start or stop local models?](#does-it-start-or-stop-local-models)
  - [Does it prove an alias actually works for a real task?](#does-it-prove-an-alias-actually-works-for-a-real-task)
  - [Does a good `health.json` mean the fleet is healthy?](#does-a-good-healthjson-mean-the-fleet-is-healthy)


Related: [alias health manual](../manuals/llm_alias_health_manual.md) · [alias health guide](../guides/llm_alias_health_guide.md)

## Contents

- [Concepts](#concepts)
- [Config](#config)
- [Statuses](#statuses)
- [The bridge](#the-bridge)
- [The snapshot and the ranking](#the-snapshot-and-the-ranking)
- [Operation](#operation)
- [What it does *not* do](#what-it-does-not-do)

## Concepts

### What problem does this solve that a cooldown does not?

A cooldown rotation learns an alias is dead when a dispatch fails: the failure is the signal, and
work is lost to it. This engine asks first, out of band, and writes the answer to a snapshot a
dispatcher can read before choosing. That is the difference between reactive and proactive rotation,
and it is the whole reason the binary exists.

### Is it part of the multitrack ruler?

No. It is an input to it. The engine produces a ranked snapshot; which track gets which alias is the
ruler's decision (§11.4.187). Keeping the two separate is what lets the health probe run on its own
schedule without touching track state.

### Why does it shell out instead of calling the provider itself?

Exec-decoupling (§11.4.28(C)): this binary does not import LLMsVerifier as a Go dependency, so either
side can be re-pinned or replaced without a module-graph tangle. The cost is a hand-maintained wire
contract, which is why a mutation test guards against silent drift.

### Where does the alias list come from?

From the consumer's YAML config — never from the binary, never from an environment variable, never
from a hardcoded path. That is what makes it project-agnostic; every consumer supplies its own list
as DATA.

### Does it handle a provider that has no config_dir?

Yes — `config_dir` is required only for `kind: native`. A `provider-native` needs `base_url` and
`auth_token_env`; a `provider-router` needs `base_url`.

## Config

### `config error: -config is required` — but I passed a config

You passed it to something else, or the flag name is misspelled. There is no positional argument and
no default path; it must be `-config <path>`. Both `-config` and `-evidence-dir` are mandatory.

### Can I put the API key directly in the YAML?

No. `auth_token_env` takes the **name** of the environment variable, and §11.4.10 forbids the secret
being in the file. The engine forwards the name; the bridge reads the value.

### Why is `api_key_env` optional when `auth_token_env` is required?

Because the validation switch requires it only for `kind: provider-native`. For `provider-router`,
`api_key_env` is forwarded as `--api-key-env` when set and simply omitted when not. A router
typically holds its own upstream credentials.

### What happens if `timeout_seconds` is `0` or negative?

It is replaced by the default of 60 rather than treated as an error. The same applies to an empty
`sentinel_prefix`, which falls back to `LLM_ALIAS_HEALTH_`. A missing value is a default, not a
failure.

### Two aliases with the same name — which wins?

Neither. A duplicate is a hard config error naming both the alias and the index, before anything is
probed. Names are also evidence-file basenames, so a duplicate would have collided on disk anyway.

## Statuses

### Why is `unknown` separate from `failed`?

`failed` is the bridge's own verdict: it reached the provider and the probe failed. `unknown` means the
engine could not obtain a verdict at all — missing binary, crash, timeout, unparseable stdout, or a
verdict string outside the closed set. Collapsing them would make a broken instrument look like a
broken provider.

### My alias is `unknown`. Should I rebind away from it?

Not on that basis alone. §11.4.196(B) requires a real captured signal before treating an alias as
unusable, and `unknown` is the absence of one. Investigate the `exec_error` first; an alias that has
merely stopped answering your probe is not the same as one that is rate-limited.

### Which statuses are real limit signals?

`rate_limited` and `quota_exceeded`. Those two come from the bridge having actually observed a limit.
`unknown` is never a limit signal and must not be recorded as one.

### Does a lower-case or differently spelled verdict work?

No. The accepted set is exactly `ok`, `rate_limited`, `quota_exceeded`, `failed`. Anything else —
including `error`, `OK`, or `rate-limited` with a hyphen — degrades to `unknown`.

## The bridge

### How do I know the bridge is the problem and not the alias?

Read the per-alias evidence file. `exec_error` is populated when the bridge could not be run or its
output could not be parsed; `report` is populated when it answered. If every alias carries an
`exec_error`, the bridge is the problem, not the aliases.

### What is the sentinel for?

It is an anti-replay token: `sentinel_prefix` plus 8 random hex characters, generated per alias per
run. A reply that does not echo it cannot be a fresh answer, so a stale cached reply from an earlier
probe cannot be mistaken for a current one.

### Does the engine verify `sentinel_matched`?

It records it. The bridge's report is copied into the evidence file, so a `sentinel_matched: false`
is visible to a reader — but the engine does not change the classified status because of it. A
consumer relying on freshness should read that field.

### The bridge changed a field name and now everything is `unknown`. Why no warning?

Because the honest degradation *is* the design: an unparseable payload is reported as undetermined
rather than guessed. The protection against silent drift is the mutation test in
`probe_mutation_test.go`, not a runtime warning. If you change either side of the contract, run it.

### Can I use a different bridge?

Anything that speaks the flags and JSON shape in
[manual §9](../manuals/llm_alias_health_manual.md#9-the-bridge-protocol). The engine has no other
integration point.

## The snapshot and the ranking

### Is it safe to read `health.json` while a sweep is running?

Yes. It is written temp-file-then-rename, so a reader sees either the old document or the new one,
never a partial one.

### Two sweeps at once — what happens?

Last writer wins on `-health-out`, and the event trail interleaves. Nothing coordinates concurrent
sweeps; if you need one at a time, that is your scheduler's job.

### Why is my provider alias above another native alias?

Check the statuses first. Within equal status, `native` sorts before `provider-native` before
`provider-router`. A native alias that is `rate_limited` correctly sits *below* a provider alias that
is `ok` — state outranks kind. If two `ok` native aliases appear in unexpected order, the tie-break is
alphabetical by alias name.

### Can I change the ranking?

Only by changing the source tables `statusRank` and `kindRank`. They exist to encode the §11.4.196(A)
priority structurally; re-sorting downstream overrides the rule silently, which is why the manual
tells you not to.

### What does `retry_after_s` mean?

The bridge's `retry_after_seconds`, surfaced for the consumer. The engine does not act on it — it is
information for whoever decides how long to cool the alias.

## Operation

### Exit 0 with a `rate_limited` alias — is that a bug?

No, it is the contract. The command reports health; it does not *be* healthy. Exiting non-zero because
one alias is limited would abort the report for every other alias, which is the opposite of the point.
Consumers read `health.json`, never the exit status, for per-alias facts.

### What creates the evidence directory?

The run does, with `os.MkdirAll`. If it cannot, that is a config error at exit 2 and nothing is probed.

### Is a failed evidence write fatal?

No. A warning goes to stdout and the sweep continues. Losing one alias's evidence must not lose the
health report for the rest.

### Does the event trail rotate?

No. It is append-only JSONL; rotation and capping are the consumer's responsibility. On a two-minute
sweep that file grows indefinitely.

### Can I run it in CI?

Yes, as a hermetic check — but be clear about class. `go test -p 2 ./...` with the stub bridge proves
the engine's contract; the `integration` tag with `LLM_ALIAS_HEALTH_TEST_BRIDGE_BIN` set is what
touches a real provider, and per §11.4.289 only that class proves live behaviour.

## What it does *not* do

### Does it fix a rate-limited alias?

No. It reports. Rebinding, cooldowns and quota windows are the ruler's business.

### Does it start or stop local models?

No. That is §11.4.291's capacity-aware placement, a different mechanism with its own verdict
vocabulary (`fits`, `does_not_fit`, `undetermined`). The two must not be conflated: `unknown` here is
not `undetermined` there.

### Does it prove an alias actually works for a real task?

No. It proves the bridge's probe answered with a verdict. A probe that succeeds and a long generation
that gets cut off mid-stream are different events; the second is discovered by the work, not here.

### Does a good `health.json` mean the fleet is healthy?

It means every alias the config lists was classified, at the moment of the sweep. Aliases absent from
the config are not covered, and nothing about track, device or quota state is included.
