# Jev decision layer — live proof, 2026-12-04 (CON-643)

Revision: 1
Last modified: 2026-12-04T22:52:00Z

Operator report: *"We see no API use of Jev model (typesafe.ai) for our work as decision model for which we do have api
key in api_keys.sh. Decision model(s) MUST BE used during regular development from all coding agents!"*

This directory holds the captured evidence that (a) the report was **true**, (b) the cause was measured, and (c) a real
hosted Jev call now serves agent gate decisions.

## 1. The report was true — measured, not inferred

`~/.local/state/jev/decisions.jsonl`, last 20 000 rows before this change:

| endpoint | fallback | rows |
| --- | --- | --- |
| `jev-openrouter` | `endpoint_error` | 18 859 |
| `none` | `endpoint_error` | 1 133 |
| `jev-openrouter` | `timeout` | 7 |
| `jev-typesafe` | *(served)* | 1 |

Every row carried `confidence: 0`, `risky_p: 0`. So **18 859 of 18 866 decisions were not decisions at all** — the gate
failed open and logged a constant `allow`. The single `jev-typesafe` row (2026-12-02 08:26) proves the key and the
endpoint work; the working endpoint was simply never selected.

## 2. Root cause (one line)

`claude-providers sync-jev`, run **without** `CMA_JEV_LIVE=1`, writes every endpoint UNPROBED and orders the cache by a
hand-assigned `priority` literal (openrouter `30` < typesafe `40`). `cma_jev_env` in the toolkit's `lib.sh` then exports
`jev-endpoints.json .endpoints[0]` — i.e. **OpenRouter, the endpoint with no credit** — into every launched agent. The
selection was a guess, not a measurement (§11.4.6).

Red reproduction (run twice, identical both times):

```
$ claude-providers sync-jev --quiet          # what bootstrap.sh did before this change
$ jq -c '.endpoints[0] | {provider_id,priority,reason}' .../providers/jev-endpoints.json
{"provider_id":"jev-openrouter","priority":30,
 "reason":"$OPENROUTER_API_KEY present in keys file (endpoint not probed; set CMA_JEV_LIVE=1 to probe)"}
```

`scripts/jev/bootstrap.sh` stage 3 called exactly that unprobed command, so every bootstrap run **undoes** a correct
ranking.

## 3. Fix

`scripts/jev/bootstrap.sh` stage 3 now runs `env CMA_JEV_LIVE=1 claude-providers sync-jev --quiet`, under the same
`JEV_HOSTED_PROBE` policy switch it already used for its own hosted probe. With `CMA_JEV_LIVE=1` the toolkit sends one
minimal authenticated request per hosted pin (key on stdin, only the status class recorded) and drops endpoints that
answer non-2xx, so the exported order is a measured fact.

```
$ env CMA_JEV_LIVE=1 claude-providers sync-jev --quiet
$ jq -c '.endpoints[0] | {provider_id,base_url,model,reason}' .../providers/jev-endpoints.json
{"provider_id":"jev-typesafe","base_url":"https://api.typesafe.ai","model":"jev-latest",
 "reason":"live systemone probe ok at https://api.typesafe.ai/v1/systemone"}
```

## 4. Live evidence captured here

`live-proof.json` + `response-headers.redacted.txt` — a direct POST to `https://api.typesafe.ai/v1/systemone`:

- HTTP **200**, `curl` total **0.277788 s**
- `x-typesafe-request-id: req_01a24340609f7bf4a1c5e261c026dbdc`, `cf-ray: a64e5ea0ad67d29a-FRA`
- model requested `jev-latest`, model **reported by the provider: `jev-1.14.0`**
- `usage: {input_tokens: 407, output_tokens: 38}`
- decision: `gate → ask`, `confidence 0.26`, `probabilities {allow 0.47, ask 0.51, deny 0.02}`

`decision-log-row.json` — a real `jev-gate.sh` invocation through the fixed route:

```json
{"endpoint":"jev-typesafe","fallback":null,"answer":"allow","risky_p":0.07,"confidence":0.97,"latency_ms":208}
```

`fallback: null` with a non-zero confidence is the difference between a decision and the pre-fix constant.

The Cloudflare bot-management cookie is redacted. No API key value appears in this directory.

## 5. Regenerate detection (idempotent)

```
bash scripts/jev/bootstrap.sh --non-interactive
```

Safe without `--default-on`: it writes only the state/config/evidence dirs, installs and clones nothing.
`scripts/post_update_hook.sh` STEP 4e already calls it on every constitution pull when a Jev file changed or a real
decision key is present.

## 6. Still broken (honest)

- `submodules/claude_toolkit` is **empty** in this checkout; the probe used the managed clone at
  `~/.local/share/helix/claude_toolkit`. `jev-detection.json` correctly records `source=toolkit-cache` from that clone.
- `sync-jev` records a probe-ok only in the prose `reason` field; the cache entry carries **no** `reachable`/`usable`
  machine field (§11.4.262). Consumers must parse prose. Untouched — it is toolkit-owned.
- `claude-providers` warns at every run that the local `https://127.0.0.1:8095` TLS certificate is untrusted
  (`curl rc 60`, `CMA_JEV_CA_FILE` unset), so the LOCAL decision gateway stays unregistered and only the hosted endpoint
  is probed.
- `bootstrap.sh --non-interactive` without `--default-on` exits **rc 5** ("detected, not wired") because the `common`
  wiring step (gate copy, env file, bin links) awaits consent. Per-agent hooks and MCP entries already report `OK` in
  every `~/.claude*` home.
- No `docs/scripts/bootstrap.sh.md` exists, so the §11.4.18 external user guide for this script is owed (the in-source
  documentation block is current).
