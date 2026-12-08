# OpenCode live matrix: round-5 structural re-scope

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-08 |
| Status | hermetic legs proven; live legs NOT RUN |
| Base | vehicle tip 3b639a65 (held at R_max NO-GO), re-scoped with a fresh budget |

This note records what the round-5 review found, how each finding class was enumerated and replaced, what is still owed,
and what is not claimed. Every number below was measured in this session; the commands are named next to them.

## Finding classes and what replaced them

| Class | Review findings | Replacement |
| --- | --- | --- |
| A, target redirect | R5-I1, m5-3, m5-7 | `live_evidence` is derived from the resolved target: OC_* target knobs, HOME different from the passwd home, a non-default XDG_*_HOME, any OPENCODE_* name the binary itself contains, a project config in the child working directory or any ancestor. Only names are recorded, never values. |
| B, protocol parsing | R5-I2, m5-1, m5-2 | Responses are parsed (JSON body, or SSE read event by event until the id-1 response). Media types are compared exactly. A read timeout after the headers is a FAIL (`initialize_result=no`), not an unreachable endpoint. A session the probe opened is ended with DELETE. |
| C, process lifetime | R5-I3, m5-6 | Every child carries a per-iteration token and runs in its own process group. After each iteration a canary carrying the token must be seen by the scan (positive control), and then every token-carrying process is swept (TERM, then KILL), with start time re-checked before each signal and never pid <= 1 or itself. |
| D, suite hermeticity | m5-5, n5-4, n5-5 | The default is a stub binary and an empty fixture home. Real-binary legs need `OCMT_REAL_BINARY=1`. Markers are unique per run. |

## Enumeration instruments (control-needled)

- `OPENCODE_*` names in the binary: 55 names found by reading its bytes. Positive needle `OPENCODE_CONFIG` was found; negative
  needle `OPENCODE_ZZQX_ABSENT` was not. A blind enumeration counts as a redirect (`ENV_ENUMERATION_BLIND`).
- AST census of the base driver: 14 process-spawn sites, 6 response-read sites, 12 substring decisions, 18 environment reads.
  On the re-scoped driver: 15 spawn sites (the new one is the cleanup control canary), each running with `child_env()`
  (directly or through `run()`); 3 substring checks remain, none on a protocol response: our own wiring tool's output, a
  marker in a file we write, and argv. The last protocol-level one (t08's control-route media type) was found by this
  census after the first GREEN run and replaced by `is_json_media`.

## Owed items (recorded, not resolved here)

- The `cloudflare-docs` MCP endpoint answers HTTP 410. OC-02C reports this as a FAIL, which is correct. Removing the server
  from the operator's config is an operator decision (§11.4.122); this change never modifies the config.
- One declared local MCP server carries a database password on its command line, which is visible in /proc/<pid>/cmdline
  while it runs. The driver records the server NAME under `config_findings.cmdline_credential_servers` and never the value.
  Moving the credential to the environment or to a private store is owed work for the operator.

## Honest boundaries

- A child that clears its whole environment is not found by the token sweep.
- The real-binary legs and every live leg were NOT RUN in this round: live model calls and network were out of scope.
  The hermetic stubs prove the driver's logic, never OpenCode's behaviour (§11.4.289).
- The `--standalone` and daemon observations from earlier rounds are unchanged and still rest on the round-3 measurements.
