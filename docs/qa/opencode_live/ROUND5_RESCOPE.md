# OpenCode live matrix: round-5 structural re-scope

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-08 |
| Last modified | 2026-12-18 |
| Status | hermetic legs GREEN on the stub binary (counts below); real-binary and live legs NOT RUN |
| Base | revision 1 at vehicle tip 5e4c41c2 (review round 1 NO-GO); revision 2 answers findings F1-F11 and D1-D6 |

This note records what the reviews found, how each finding class was enumerated and replaced, what is still owed, and what
is not claimed. Every number below was measured on 2026-12-08 with the command named next to it, run from the repository
root. "GREEN" means the hermetic suites pass against a stub binary; it says nothing about OpenCode itself (§11.4.289).

## Commands (D1)

| Name | Command | What it proves |
| --- | --- | --- |
| units | `python3 -I tests/opencode_live/test_opencode_matrix_units.py` | driver logic per class, under the fence |
| mutants | `python3 -I tests/opencode_live/unit_mutants.py` | every unit check fails when its guard is removed |
| suite | `bash tests/opencode_live/test_opencode_live_matrix.sh` | end-to-end driver runs on the stub binary, under the fence |
| census | `python3 -I tests/opencode_live/fixtures/ast_census.py [DRIVER]` | AST counts of spawn sites, cwd/env passing, knob reads |

All runs for this revision were made inside a `bwrap --unshare-net` sandbox with a tmpfs over every OpenCode state directory
and a canary binary (exit 96, writes a marker) at the real binary path; the marker was absent after every run.

## Finding classes and what replaced them

| Class | Findings | Replacement |
| --- | --- | --- |
| A, target redirect | R5-I1, m5-3, m5-7, F2, F3, F9, F11, R4, R6, R17 | The child environment is BUILT from an allowlist (`ENV_PASS`, `LC_*`, `XDG_*`); every other ambient name is dropped and recorded by name. HOME is always set by the driver. With `OC_HOME` every `XDG_*_HOME` is pinned under the fixture home. A redirect (`live_evidence=false`) is: HOME different from the passwd home, a non-default `XDG_*`, ANY `OPENCODE_*` name in the child environment (the allowlist never passes one, so presence means it was bypassed), a target knob, or a driver-side input (`LD_*`, `OPENSSL_*`, `SSL_CERT_*`, `SSLKEYLOGFILE`, resolver variables, `GCONV_PATH`, `PYTHON*` unless `-I`), recorded as `DRIVER_ENV:<name>`. An EMPTY value of `OC_BIN`, `OC_EXPECT_VERSION`, `OC_API_PATH`, `OC_CTL_PATH` or `OC_ENDPOINT_SERVER` is refused (exit 4). A project config in the child working directory or any ancestor is refused (exit 4). Every child runs in a private working directory. |
| B, protocol parsing | R5-I2, m5-1, m5-2, R8, R14, F5 | Responses are parsed (JSON body, or SSE event by event until the id-1 response) with bounds on events, bytes and each line (`readline` is bounded, F5). Media types are compared exactly. A read timeout after the headers is a FAIL, not an unreachable endpoint. A session the probe opened is ended with DELETE. |
| C, process lifetime | R5-I3, m5-6, F7, R1, R2, R3, R5, R7, R13, R18 | Every child carries a per-iteration token and runs in its own process group. After each iteration a canary carrying the token must be seen by the scan (positive control); then every token-carrying process of our uid is swept (TERM, then KILL), with the start time re-checked before each signal and never pid <= 1 or the driver. The startup sweep has the same control, and a failed startup sweep or a blind instrument makes every executed test BLIND (F7). |
| D, suite hermeticity | m5-5, n5-4, n5-5, F1, F8 | Units and suite install an audit-hook fence (`tests/opencode_live/fixtures/fence.py`) that refuses and logs any open or listing under the real OpenCode, Pi or Claude state directories, any spawn of those binaries, and any non-loopback connect or name lookup. A positive control (a needle path the fence must refuse) is checked; at the end the fence log must hold only the needle. Unreachable endpoints use a closed loopback port, never a name lookup (F8). Real-binary legs need `OCMT_REAL_BINARY=1` and were not run. |
| credentials | F4, R16 | One shape table (`CRED_SHAPES`, 11 rows) is used by both the detector (`has_credential`) and the redactor (`clean`). Each row has a positive sample and benign negatives; dropping any row is a mutant the units kill. |

## Enumeration instruments (D3)

- AST census (`census` command), counted by AST node, never by text search. Control needles: a fixture source with one
  node of each kind must count 1 per counter, an empty source 0; both pass (`needles=ok`). On the new driver:
  `subprocess.Popen` calls 5 (one inside `run()`), calls of `run()` 8, so 12 spawn call sites plus the `run()` definition;
  `cwd=` passed by 5 of 5 `Popen` calls, `env=` by 5 of 5; `OC_*` reads 7 with an `or` fallback and 9 without. On the
  old tip 5e4c41c2 the same census gives `cwd=` on 4 of 5 (the R17 gap) and 10 reads without a fallback.
  Revision 1 said 14 and 15 spawn sites; that hand count is withdrawn. The reviewer's 12 and 13 match this census.
- The revision-1 enumeration of 55 `OPENCODE_*` names read from the binary's bytes is REMOVED. It is no longer needed:
  the child receives no `OPENCODE_*` name at all, so the rule does not depend on which names the binary reads.
- The units hold a knob census: every `OC_*` name the driver source mentions is registered as a target or a scope knob, so
  `run_context` records it.

## What the record holds: values versus names (D4)

| Recorded as VALUE (after `clean()`) | Recorded as NAME only | Recorded as digest |
| --- | --- | --- |
| `OC_*` knobs that are set (empty included), the child's HOME and `XDG_*`, argv, project-config paths | dropped ambient names, driver-side inputs, `OPENCODE_*` names, servers with a credential on their command line | PATH: sha256 and entry count |

## Evidence counts (this revision)

| Run | units passed/failed | mutants killed/total | suite passed/failed |
| --- | --- | --- | --- |
| baseline (review round 1, old tip) | 59 / 0 | 23 / 23 | 182 / 0 |
| new units against the old driver (RED) | 41 / 87 | | |
| run 1 | 128 / 0 | 62 / 62 | 194 / 0 |
| run 2 | 128 / 0 | 62 / 62 | 194 / 0 |
| run 3 | 128 / 0 | 62 / 62 | 194 / 0 |

The three suite runs produced byte-identical PASS lists (sha256 `cc1ef08f…`); 41 of the suite checks are driver mutants
killed. Two failures were found and fixed before these runs: the fence refused a test that named its missing binary
`/nonexistent/opencode` (the test now uses a path the fence does not match, so the fence is not what makes it BLIND), and
a single-site R14 mutant became equivalent once F5 bounded each line (either bound alone caps the total at max_bytes+1);
R14 now removes the whole byte bound and F5 removes only the per-line bound. Every fenced leg writes its own fence log,
and a control leg proves that attribution path can see a refusal.

## Owed items (D5)

No tracker item exists yet for any of these; no id was minted in this change, because the tracker could not be fetched
first and a locally minted id might collide. Each needs an item filed by the conductor.

- The `cloudflare-docs` MCP endpoint answers HTTP 410. OC-02C reports this as a FAIL, which is correct. Removing the server
  from the operator's config is an operator decision (§11.4.122); this change never modifies the config.
- One declared local MCP server carries a database password on its command line, visible in `/proc/<pid>/cmdline` while it
  runs. The driver records the server NAME only. Moving the credential is owed operator work.
- The real binary is identified by version string only; no pinned digest is checked (review A-m7).
- Process sweep residual races: the start-time re-check catches a pid reused between scan and signal, but no pidfd is
  used, and a process-group id can be reused (review F10).

## Honest boundaries (D2, D6)

- Status: the hermetic suites pass on a stub binary. Nothing here is a claim about OpenCode's behaviour.
- The real-binary legs and every live leg were NOT RUN: live model calls and network were out of scope.
- A child that clears its whole environment is not found by the token sweep. The same holds for a process started outside
  our process tree with a fresh environment: `env -i`, `sudo`, `systemd-run`, and services started by D-Bus or systemd
  activation. Whether OpenCode starts its local MCP servers with a filtered environment is UNCONFIRMED; if it does, the
  token does not reach them and only the descendant count observes them.
- The `--standalone` and daemon observations from earlier rounds are unchanged and still rest on the round-3 measurements.
