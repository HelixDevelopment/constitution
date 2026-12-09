# OpenCode live matrix: round-5 structural re-scope

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09 |
| Status | hermetic legs GREEN on the stub binary (counts below); real-binary and live legs NOT RUN |
| Base | revision 2 at vehicle tip 77064801 (review round 2 NO-GO); revision 3 answers findings G1-G7, G9 and N1-N9 |

This note records what the reviews found, how each finding class was enumerated and replaced, what is still owed, and what
is not claimed. Every number below was measured with the command named next to it, run from the repository root inside the
sandbox described below. "GREEN" means the hermetic suites pass against a stub binary; it says nothing about OpenCode
itself (§11.4.289).

## Commands (D1)

| Name | Command | What it proves |
| --- | --- | --- |
| units | `python3 -I tests/opencode_live/test_opencode_matrix_units.py` | driver logic per class, under the fence; fence refusals per branch |
| mutants | `python3 -I tests/opencode_live/unit_mutants.py` | every unit check fails when its guard is removed (driver and fence copies) |
| suite | `bash tests/opencode_live/test_opencode_live_matrix.sh` | end-to-end driver runs on the stub binary, under the fence; runs the units too |
| census | `python3 -I tests/opencode_live/ast_census.py [DRIVER]` | AST counts of spawn sites, cwd/env passing, knob reads, other spawn forms, `shell=True` |

All runs for this revision were made inside a `bwrap --unshare-net` sandbox with a tmpfs over the home directory and a canary
binary (exit 96, writes a marker) at each real binary path (opencode, pi, claude, kimi); the marker was absent after every
run. The units and the mutants take the driver and the fence from `OCM_DRV` and `OCM_FENCE` when set, so a mutant is always a
COPY; the files in the tree are never edited by a mutant run.

## Finding classes and what replaced them

| Class | Findings | Replacement |
| --- | --- | --- |
| A, target redirect | R5-I1, m5-3, m5-7, F2, F3, F9, F11, R4, R6, R17, G2, G3, G4, G6, N2, N5, N8 | The child environment is BUILT from an allowlist (`ENV_PASS`, `LC_*`, the four `XDG_*_HOME` and `XDG_RUNTIME_DIR`); every other ambient name (`XDG_CONFIG_DIRS` and `XDG_DATA_DIRS` included) is dropped and recorded by name. HOME is always set by the driver. With `OC_HOME` every `XDG_*_HOME` is pinned under the fixture home and `XDG_RUNTIME_DIR` is dropped (G6). A redirect (`live_evidence=false`) is: HOME different from the passwd home, a non-default `XDG_*_HOME` or `XDG_RUNTIME_DIR` (an EMPTY value counts as non-default: the conservative direction, N8), ANY `OPENCODE_*` name in the child environment, a target knob, a driver-side input (`LD_*`, `OPENSSL_*`, `SSL_CERT_*`, `SSLKEYLOGFILE`, resolver variables, `GCONV_PATH`, `PYTHON*` unless `-I`) recorded as `DRIVER_ENV:<name>`, or a per-test redirect such as OC-02C's host being a static `/etc/hosts` entry (`RESOLVER:/etc/hosts`, G2). An EMPTY value of `OC_BIN`, `OC_EXPECT_VERSION`, `OC_API_PATH`, `OC_CTL_PATH` or `OC_ENDPOINT_SERVER` is refused (exit 4). A project config in the child working directory or any ancestor is refused (exit 4) before the run, and is checked again after every iteration: a config that appears during the run makes the record BLIND (`project_config_appeared`, N5). The loopback health probe uses an opener with no proxy handler, so an ambient proxy is never used (G4). OC-02C records the sha256 of the TLS peer certificate, or `none (plain http)` (G3). Every child runs in a private working directory. |
| B, protocol parsing | R5-I2, m5-1, m5-2, R8, R14, F5, G7 | Responses are parsed (JSON body, or SSE event by event until the id-1 response) with bounds on events, bytes and each line. Media types are compared exactly. A read timeout after the headers is a FAIL, not an unreachable endpoint. A session the probe opened is ended with DELETE. |
| C, process lifetime | R5-I3, m5-6, F7, R1, R2, R3, R5, R7, R13, R18 | Every child carries a per-iteration token and runs in its own process group. After each iteration a canary carrying the token must be seen by the scan (positive control); then every token-carrying process of our uid is swept (TERM, then KILL), with the start time re-checked before each signal and never pid <= 1 or the driver. The startup sweep has the same control, and a failed startup sweep or a blind instrument makes every executed test BLIND (F7). |
| D, suite hermeticity | m5-5, n5-4, n5-5, F1, F8, G5, G9 | Units and suite install an audit-hook fence (`tests/opencode_live/fixtures/fence.py`), in the Python process only. What it refuses and logs is stated exactly in the next section. Every refusal branch has a positive control in the units (a probe that must raise `PermissionError` and log one line of the right kind) and a mutant that removes it. Unreachable endpoints use a closed loopback port, never a name lookup (F8). Real-binary legs need `OCMT_REAL_BINARY=1` and were not run. |
| credentials | F4, R16, G1 | One shape table (`CRED_SHAPES`, 14 rows) is used by both the detector (`has_credential`) and the redactor (`clean`). Each row has a positive sample and benign negatives; dropping any row is a mutant the units kill. Every rule of the previous redactor is a subset of the table: see the characterization corpus below. |

## What the fence refuses, exactly (G9)

In the Python process that installed it, the fence refuses (raises `PermissionError`) and logs:

- an `open`, `os.listdir` or `os.scandir` of a path whose resolved form lies under `~/.config/opencode`,
  `~/.local/share/opencode`, `~/.cache/opencode`, `~/.local/state/opencode`, `~/.opencode` or `~/.pi`, or under the resolved
  form of any of them (a state directory below a symlinked parent), or whose resolved form starts with `~/.claude` (the
  named or the resolved home); `~` is the passwd home, never `$HOME`;
- a process start through `subprocess.Popen`, `os.exec*` or `os.posix_spawn*` whose program resolves under `~/.opencode` or
  is named `opencode`, `pi` or `claude*`; when the program is a known wrapper (`env`, `timeout`, `nice`, `sudo`, ... ) or a
  shell given a command string (`sh -c`, `bash -lc`, `shell=True`), every word of every later argument is checked the same way
  (an over-approximation); when a shell runs a script file, only the script path is checked, because the script's own
  arguments are data (`bash constitution_ext.sh ... --agent opencode`, the OC-10 engine call, is allowed);
- an `os.system` call any of whose shell words is such a program;
- a `connect`, `connect_ex`, `sendto` or `sendmsg` of an IPv4 or IPv6 socket to an address that is not a loopback IP
  literal (`127.0.0.0/8`, `::1`, `::ffff:127.x`) or the name `localhost`;
- a `getaddrinfo`, `gethostbyname`, `gethostbyname_ex`, `gethostbyaddr` or `getnameinfo` of anything else; a NAME other than
  `localhost` is refused, never matched as text (`127.evil.example` is refused).

It does NOT see (honest boundary): the commands a shell reads from a script file or from stdin, a path opened relative to a
directory descriptor (`dir_fd`; the audit event does not carry
it), file access through a descriptor that is already open, native code and `ctypes`, and every process this one starts (a
stub script, a shell): those run without the fence. A NAME passed to `connect` or `sendto` is resolved by the C socket layer
before the audit event fires, so that lookup happens even though the call is then refused (`socket.create_connection` and
`urllib` resolve through `getaddrinfo` first, which is refused). A `~/.claude*` entry that is itself a symlink is matched by
its resolved target only when the target lies under `~/.claude*`. The re-entrancy guard is per thread. The external backstop
for everything above is the review sandbox (no network, tmpfs home, canary binaries), not the fence.

## Enumeration instruments (D3)

- AST census (`census` command), counted by AST node, never by text search. Control needles: one fixture source with one node
  of each counted kind must count 1 per counter, a second fixture with nine other spawn forms (`subprocess.run`,
  `check_output`, `os.system`, `os.popen`, `os.execv`, `os.spawnlp`, `os.posix_spawnp`, `pty.spawn`,
  `asyncio.create_subprocess_exec`) and one `shell=True` must count 9 and 1, and an empty source 0; all pass (`needles=ok`).
  The census now fails when the driver has any other spawn form or any `shell=True` (N7).
- Counts (method: `subprocess.Popen` calls, `run()` calls, other spawn forms; the spawn call sites are the `Popen` calls plus
  the `run()` calls minus the one `Popen` inside `run()`):

| Driver | `Popen` | `run()` calls | other spawn forms | `shell=True` | `cwd=` on `Popen` | spawn call sites |
| --- | --- | --- | --- | --- | --- | --- |
| this tip | 5 | 8 | 0 | 0 | 5 of 5 | 12 |
| round-2 tip 77064801 | 5 | 8 | 0 | 0 | 5 of 5 | 12 |
| old tip 5e4c41c2 | 5 | 8 | 0 | 0 | 4 of 5 (the R17 gap) | 12 |
| base 3b639a65 | 3 | 7 | 2 (`subprocess.run`) | 0 | 3 of 3 | 9 + 2 = 11 |

  `OC_*` reads on this tip: 7 with an `or` fallback, 9 without. Revision 2 said "the reviewer's 12 and 13 match this
  census"; that sentence is withdrawn (N1). The round-1 reviewer counted with a different method (it included the two
  `subprocess.run` calls of the base, which the old census did not count, and it did not subtract the `Popen` inside
  `run()`), so the numbers coincided while the methods did not. The widened census above counts the base's two
  `subprocess.run` calls, which is also its positive control on real code.
- The units hold a knob census: every `OC_*` name the driver source mentions is registered as a target or a scope knob, so
  `run_context` records it.

## Credential table: characterization corpus (G1)

The previous redactor (rules of 3b639a65 / 5e4c41c2: `password\s+\S+`, `bearer\s+\S+`,
`(api-key|token|secret|authorization)[=:]\S+`, URL userinfo, `sk-`/`ghp_`/`xox` and 40-character tokens, plus ANSI removal)
is embedded verbatim in the units. From 42 key prefixes and 11 value forms (462 strings, the reviewer's samples included),
the 363 strings whose value the old redactor removed are checked: each output character is traced to the input character it
came from, and every value character the old redactor removed must also be removed by `clean()`. Result: 363 of 363, no
survivor; the corpus size is pinned, so a shrinking corpus fails. Positive controls: the tracer must report a value as NOT
removed when a redactor removes only part of it, and when the old redactor leaves it; both hold. Round 2 had lost the `password <value>` rule; three
rows were added (`bearer_value`, `key_space_value`, `identified_by`), and the units hold 16 more reviewer samples (`password
X`, `Password X`, `using password X`, `DB_PASSWORD X`, `pass X`, `pwd X`, `client_secret = X`, `x-api-key: X`,
`IDENTIFIED BY 'X'`, ...) and four benign negatives. The table over-redacts on purpose: a word such as `pass` or `secret`
followed by a word is removed even in prose (`pass 2` becomes `pass [REDACTED]`).

## What the record holds: values versus names (D4)

| Recorded as VALUE (after `clean()`) | Recorded as NAME only | Recorded as digest |
| --- | --- | --- |
| `OC_*` knobs that are set (empty included), the child's HOME and `XDG_*`, argv, project-config paths | dropped ambient names, driver-side inputs, `OPENCODE_*` names, servers with a credential on their command line | PATH: sha256 and entry count; TLS peer certificate: sha256 |

## Mutants (this revision)

`unit_mutants.py` applies each mutant to a copy of the driver and/or the fence; every anchor must occur exactly once in its
file, otherwise the run reports `ANCHOR_ERROR`. 99 mutants: 53 driver mutants, 14 shape rows (one per `CRED_SHAPES` row
removed), the reviewer's 12 mutants RM1-RM12 with their edits copied verbatim from the reviewer's applier, and 20 fence
mutants (one per refusal branch, the wrapper list, the shell command-string and script-path rules, the name-is-not-an-address
rule, the per-thread guard and the two symlink forms). The suite runs the units and has a check that the units exit 0, so a mutant the units kill also fails
the suite.

## Evidence counts (this revision)

| Run | units passed/failed | mutants killed/total | suite passed/failed |
| --- | --- | --- | --- |
| baseline (review round 2, tip 77064801) | 128 / 0 | 62 / 62 | 194 / 0 |
| new units against the round-2 tip driver and fence (RED) | 174 / 33 | | |
| run 1 | 207 / 0 | 99 / 99, 0 anchor errors | 194 / 0 |
| run 2 | 207 / 0 | 99 / 99, 0 anchor errors | 194 / 0 |

Two problems were found by this revision's own runs and fixed before the counted runs. (1) The first suite run was made on a
snapshot that held only the driver and the test directory; OC-10 and OC-11 read the repository root (`Constitution.md`,
`scripts/constitution_ext`, `skills`, the extension fixture), so four checks failed. Every counted suite run below uses a
copy of the whole tree. (2) The second suite run failed four checks (`base_oc10`, `n3_1_force_neg_zero_is_off`,
`S3_neg_control_blind`, `fence_log_empty`): the first round-3 fence treated every argument of a shell as a possible command,
so it refused OC-10's `bash constitution_ext.sh ... wire --agent opencode`. The shell rule now checks words only in a command
string; a script run has only its script path checked. A unit negative control with that exact call shape fails on the
earlier fence (205 / 2) and passes on the fixed one, and four mutants pin the new rule.

Both unit runs gave the same verdict list (sha256 of the PASS/FAIL lines sorted in byte order, `LC_ALL=C sort`,
`77dff079…`; another locale's sort gives a different hash). Both mutant runs gave the same verdict for every mutant
(`4bad0c0c…` for the KILLED lines sorted the same way; each run about 34 minutes). Both suite runs gave the same PASS list
(sha256 of the PASS lines sorted the same way, `56674b22…`, 194 lines, 41 of them driver mutants the suite kills; the real-binary legs printed NOTRUN). Suite
run 1 and mutant run 1 used a snapshot that differs from the committed tree only in comment lines of the suite header
and in this document. Reviewer mutants RM4 (driver) and RM12 (fence) were also run through the whole suite, each on its
own tree: both fail (193 / 1: `units_rc`, with the specific unit checks named in the output). The other ten reviewer
mutants were not run through the whole suite one by one; the suite's `units_rc` check runs the same unit file on the same
driver and fence, so a mutant the units kill fails that check.

## Owed items (D5)

No tracker item exists yet for any of these (N6); no id was minted in this change, because the tracker could not be fetched
first and a locally minted id might collide. Each needs an item filed by the conductor.

- The `cloudflare-docs` MCP endpoint answers HTTP 410. OC-02C reports this as a FAIL, which is correct. Removing the server
  from the operator's config is an operator decision (§11.4.122); this change never modifies the config.
- One declared local MCP server carries a database password on its command line, visible in `/proc/<pid>/cmdline` while it
  runs. The driver records the server NAME only. Moving the credential is owed operator work.
- The real binary is identified by version string only; no pinned digest is checked (review A-m7).
- Process sweep residual races: the start-time re-check catches a pid reused between scan and signal, but no pidfd is
  used, and a process-group id can be reused (review F10).
- The suite's gated legs use a fixed leftover path `"$FIX/mcp_probe.py"`, not a run-unique one (D-m4, N3). It only affects
  the real-binary legs, which were not run.
- Project-config check (N5): the check runs before the run and again after every iteration, so a config that appears is
  reported, but the window between the last check and the child's own read of the directory is not closed. Closing it
  needs a directory the child cannot be redirected out of (for example a private mount namespace), which is not built.
- Fence gaps listed above (`dir_fd`, open descriptors, native code, child processes, name resolution inside `connect`).
- The evidence copies under the fixer's scratch `ev/` directory from round 2 are stale (N9) and are not cited here; every
  number in this revision comes from the runs named in the table above.

## Honest boundaries (D2, D6)

- Status: the hermetic suites pass on a stub binary. Nothing here is a claim about OpenCode's behaviour.
- The real-binary legs and every live leg were NOT RUN: live model calls and network were out of scope.
- A child that clears its whole environment is not found by the token sweep. The same holds for a process started outside
  our process tree with a fresh environment: `env -i`, `sudo`, `systemd-run`, and services started by D-Bus or systemd
  activation. Whether OpenCode starts its local MCP servers with a filtered environment is UNCONFIRMED; if it does, the
  token does not reach them and only the descendant count observes them.
- The `--standalone` and daemon observations from earlier rounds are unchanged and still rest on the round-3 measurements.
- The units' TLS check makes a throwaway certificate with `openssl` in the scratch directory; where `openssl` is absent that
  check FAILs (the units then exit non-zero), never PASS.
