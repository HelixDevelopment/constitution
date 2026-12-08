# Kimi matrix fixtures: provenance (finding F15)

These files are the ground truth the oracles in `scripts/testing/kimi_matrix/oracles.py` are tested against.
Each one is real kimi output or a real kimi session wire. They were committed in 1d059bd2 (round 1). The capture command and kimi
version of each are taken from the file name and its content (for example `v291_version.out` holds `2.9.1`,
`v290_p_no_model.err` names `kimi version 2.9.0`); the exact capture commands were not kept, so the "Source"
column is that reading, not a re-run. Some were edited by hand to remove identifiers. The
table below says which ones, and what was changed. A file marked "no" contains none of the edit markers
(`SCRUBBED`, `<HOME>`, `<SCRATCH>`); that it is byte-identical to the original capture is UNCONFIRMED (originals not kept).

Version scope: `oracles.SHAPES_VALIDATED` records, per check, which kimi versions these shapes come from. K4 and
K5 (completed turn, quota records) come from pre-2.9.1 captures only, so no version is listed for them and a
PASS there is never claimable.

| File | Source | Hand-edited | What was changed |
| --- | --- | --- | --- |
| `v291_version.out` | kimi 2.9.1 `--version`, offline sandbox | no | |
| `v291_doctor_host_snapshot.out` | kimi 2.9.1 `doctor`, fixture home = redacted host config snapshot, offline | **yes** | 2 home paths replaced by `<HOME>` |
| `v291_doctor_empty_home.out` | kimi 2.9.1 `doctor`, empty fixture home, offline | **yes** | 2 home paths replaced by `<HOME>` |
| `v291_provider_list_host_snapshot.out` | kimi 2.9.1 `provider list`, host snapshot, offline | no | |
| `v291_provider_list_empty_home.out` | kimi 2.9.1 `provider list`, empty home, offline | no | |
| `v291_acp_initialize.out` | kimi 2.9.1 `acp`, one `initialize` request, offline | **yes** | 1 home path replaced by `<HOME>` |
| `v291_p_no_credential.out`, `.err` | kimi 2.9.1 `-p`, host snapshot without credential, offline (no model call possible) | **yes** (`.err`) | 1 home path in `.err` replaced by `<HOME>` |
| `v291_p_empty_home.err` | kimi 2.9.1 `-p`, empty home, offline | **yes** | 1 home path replaced by `<HOME>` |
| `v290_p_no_model.err` | kimi 2.9.0 `-p`, no model configured, offline | **yes** | 1 scratch path replaced by `<SCRATCH>` |
| `v291_wire_zero_call_host_snapshot.jsonl` | kimi 2.9.1 session wire of a zero-call `-p` run, offline | **yes** | the `mcp.tools_discovered` record's `hash` value replaced by `SCRUBBED` |
| `v290_wire_zero_call_cancelled.jsonl` | kimi 2.9.0 session wire, zero-call run, offline | **yes** | `hash` replaced by `SCRUBBED`; two `promptId` values replaced by `SCRUBBED_promptId` |
| `real_wire_completed_turn_r3c1.jsonl` | session wire of the earlier real turn (incident R3-C1, before 2.9.1) | **yes** | `hash`, `promptId` and two `requestId` values replaced by `SCRUBBED`, `SCRUBBED_promptId`, `SCRUBBED_requestId` |
| `real_p_completed_r3c1.out` | stdout of that same turn | no | |
| `real_wire_turn_failures_census.jsonl` | read-only census of real wire failure records (403, 429, 500) from earlier sessions | **yes** | `traceId` and `requestId` values replaced by `SCRUBBED_traceId`, `SCRUBBED_requestId` |

The oracles key on record `type`, `serverName`, status codes, error names and message text; none of them reads a
`hash`, `promptId`, `requestId` or `traceId` value. The `<HOME>` and `<SCRATCH>` placeholders stand in for absolute
paths. The oracle tests pass on the edited files; whether any verdict would differ on the unedited originals is
UNCONFIRMED, because the originals were not kept.

## The `canary_tool` name

`v291_wire_zero_call_host_snapshot.jsonl` and `v290_wire_zero_call_cancelled.jsonl` list `"enabledNames":
["canary_tool"]`. The canary MCP server the harness ships now (`cli.CANARY_MCP_SCRIPT`) exports a tool named
`kmcanary_tool`. So these wires were captured with an earlier canary script. That script is not kept, so
whether anything else in it differed is UNKNOWN. The K7 oracle matches on `serverName`, not on tool names, so
the tool name does not affect any verdict.

## Rules for new fixtures

- Capture with the harness sandbox: no network, no credential.
- Record here the kimi version, the command, the fixture-home contents, and every hand edit.
- Never put a credential, a token, a key or an account name in a fixture.
