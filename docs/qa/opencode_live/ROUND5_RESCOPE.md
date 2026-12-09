# OpenCode live matrix: round-5 structural re-scope

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09 |
| Status | hermetic legs pass on the stub binary (counts below); real-binary and live legs NOT RUN |
| Base | revision 3 at vehicle tip 29a30619 (review round 3 NO-GO); revision 4 answers findings H1-H6 by generating the tests from the same tables the code reads |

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

Revision 4 runs (units, mutants, suite) were made inside `bwrap --dev-bind / / --unshare-net`: no network (a control
connect from inside the sandbox fails with `Network is unreachable`), HOME not changed, no tmpfs over the home directory and
no canary binaries. They were NOT made in the reviewer's sandbox script (which sets HOME). The units and the mutants take the
driver and the fence from `OCM_DRV` and `OCM_FENCE` when set, so a mutant is always a COPY; the files in the tree are never
edited by a mutant run.

## Finding classes and what replaced them

| Class | Findings | Replacement |
| --- | --- | --- |
| A, target redirect | R5-I1, m5-3, m5-7, F2, F3, F9, F11, R4, R6, R17, G2, G3, G4, G6, N2, N5, N8 | The child environment is BUILT from an allowlist (`ENV_PASS`, `LC_*`, the four `XDG_*_HOME` and `XDG_RUNTIME_DIR`); every other ambient name (`XDG_CONFIG_DIRS` and `XDG_DATA_DIRS` included) is dropped and recorded by name. HOME is always set by the driver. With `OC_HOME` every `XDG_*_HOME` is pinned under the fixture home and `XDG_RUNTIME_DIR` is dropped (G6). A redirect (`live_evidence=false`) is: HOME different from the passwd home, a non-default `XDG_*_HOME` or `XDG_RUNTIME_DIR` (an EMPTY value counts as non-default: the conservative direction, N8), ANY `OPENCODE_*` name in the child environment, a target knob, a driver-side input (`LD_*`, `OPENSSL_*`, `SSL_CERT_*`, `SSLKEYLOGFILE`, resolver variables, `GCONV_PATH`, `PYTHON*` unless `-I`) recorded as `DRIVER_ENV:<name>`, or a per-test redirect such as OC-02C's host being a static `/etc/hosts` entry (`RESOLVER:/etc/hosts`, G2). An EMPTY value of `OC_BIN`, `OC_EXPECT_VERSION`, `OC_API_PATH`, `OC_CTL_PATH` or `OC_ENDPOINT_SERVER` is refused (exit 4). A project config in the child working directory or any ancestor is refused (exit 4) before the run, and is checked again after every iteration: a config that appears during the run makes the record BLIND (`project_config_appeared`, N5). The loopback health probe uses an opener with no proxy handler, so an ambient proxy is never used (G4). OC-02C records the sha256 of the TLS peer certificate, or `none (plain http)` (G3). Every child runs in a private working directory. |
| B, protocol parsing | R5-I2, m5-1, m5-2, R8, R14, F5, G7 | Responses are parsed (JSON body, or SSE event by event until the id-1 response) with bounds on events, bytes and each line. Media types are compared exactly. A read timeout after the headers is a FAIL, not an unreachable endpoint. A session the probe opened is ended with DELETE. |
| C, process lifetime | R5-I3, m5-6, F7, R1, R2, R3, R5, R7, R13, R18 | Every child carries a per-iteration token and runs in its own process group. After each iteration a canary carrying the token must be seen by the scan (positive control); then every token-carrying process of our uid is swept (TERM, then KILL), with the start time re-checked before each signal and never pid <= 1 or the driver. The startup sweep has the same control, and a failed startup sweep or a blind instrument makes every executed test BLIND (F7). |
| D, suite hermeticity | m5-5, n5-4, n5-5, F1, F8, G5, G9 | Units and suite install an audit-hook fence (`tests/opencode_live/fixtures/fence.py`), in the Python process only. What it refuses and logs is stated exactly in the next section. Every refusal branch has a positive control in the units (a probe that must raise `PermissionError` and log one line of the right kind) and a mutant that removes it. Unreachable endpoints use a closed loopback port, never a name lookup (F8). Real-binary legs need `OCMT_REAL_BINARY=1` and were not run. |
| credentials | F4, R16, G1 | One shape table (`CRED_SHAPES`, 17 rows) is used by both the detector (`has_credential`) and the redactor (`clean`). The key words are tables too (`KEY_WORDS`, `BOUNDARYLESS_KEY_WORDS`, `SPACE_KEY_EXCLUDED`), and `_KEYS` / `_SPACE_KEYS` are built from them. The units hold pinned copies of every table and check them equal to the code; the controls iterate the union of pin and code, so a dropped member keeps its controls and they fail. Per row the units generate cases in three value forms (bare, double-quoted with a space, single-quoted with a space) and per-row near misses; per key word one space-form positive and one near miss. Dropping any row is a mutant the units kill. Every rule of the previous redactor is a subset of the table: see the characterization corpus below. |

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
- an interpreter launcher whose code or package names such a program: a script launcher (`node`, `nodejs`, `bun`, `deno`,
  `python`, `python3`, `pythonN.M`) given a code option (`-c`, `-e`, `--eval`, `-p`, `--print`) whose code tokens name one,
  given `-m` with such a module, or given such a script path as its first positional; a package launcher (`npx`, `bunx`,
  `pnpx`) with such a package among its positionals (scope and `@version` stripped; `opencode`, `opencode-ai`, `pi`,
  `pi-coding-agent`, `claude*`); a subcommand launcher (`bun x`, `npm exec`, `npm x`, `pnpm dlx`, `pnpm exec`,
  `yarn dlx`) the same way. The rule applies directly, after a wrapper, in a shell command string and in `os.system`;
- a `connect`, `connect_ex`, `sendto` or `sendmsg` of an IPv4 or IPv6 socket to an address that is not a loopback IP
  literal (`127.0.0.0/8`, `::1`, `::ffff:127.x`) or the name `localhost`;
- a `getaddrinfo`, `gethostbyname`, `gethostbyname_ex`, `gethostbyaddr` or `getnameinfo` of anything else; a NAME other than
  `localhost` is refused, never matched as text (`127.evil.example` is refused).

It does NOT see (honest boundary): option VALUES of a launcher are not modelled per launcher (an option that takes a value can make a value look like a positional, or hide one), launchers outside the tables above, program names built at run time, the commands a shell reads from a script file or from stdin, a path opened relative to a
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
followed by a word is removed even in prose (`pass 2` becomes `pass [REDACTED]`). Revision 4 adds `token` to the space form, so
`token count 5` becomes `token [REDACTED] 5` (a unit check pins this on purpose); `auth` is the one key word kept out of the
space form, because it is too common in prose (`--auth V`, `auth=V`, `<auth>V</auth>` and `x-auth-token V` are still removed).

Revision 4 (H1) makes the corpus per rule: each of the five old rules (`password_space`, `bearer_space`, `key_assign`,
`url_userinfo`, `long_token`) gets its own family, including URL userinfo with `/`, `:` and `%` in the password
(`https://u:pa/V@h`), and every corpus string is attributed to the old rule that removes it (the old redactor without that
rule leaves the value). The per-rule counts are pinned (77, 66, 220, 96, 30); every removed value must also be removed by
`clean()`.

## What the record holds: values versus names (D4)

| Recorded as VALUE (after `clean()`) | Recorded as NAME only | Recorded as digest |
| --- | --- | --- |
| `OC_*` knobs that are set (empty included), the child's HOME and `XDG_*`, argv, project-config paths | dropped ambient names, driver-side inputs, `OPENCODE_*` names, servers with a credential on their command line | PATH: sha256 and entry count; TLS peer certificate: sha256 |

## Mutants (this revision)

`unit_mutants.py` applies each mutant to a copy of the driver and/or the fence; every anchor must occur exactly once in its
file, otherwise the run reports `ANCHOR_ERROR`. 139 mutants: the 99 of revision 3, three more shape rows (17 rows now), the
reviewer's 12 round-3 mutants (RN3, 4, 6, 9, 10, 14, 17, 18, 19, 27, 28, 31) with their edits copied byte for byte from the
reviewer's applier (diff checked identical), and 25 own round-4 mutants (key-word table, space-form exclusion, camel-case
head, `is`/`was` form, quoted flag value, userinfo, xml element, launcher wiring, code options, package names, scope and
version stripping, module spelling, package options, subcommands, script path, every positional). A unit run that does not
finish within 900 s counts as failed and the mutant is reported `KILLED (unit run timed out)`; one mutant
(`R4_camel_case_insensitive`, exponential backtracking) is killed that way. A unit check
(`R4_space_keys_no_catastrophic_backtracking`) runs `clean()` and `has_credential()` on adversarial words in a child process
with a 60 s bound, so this class is a named FAIL; the unit run still times out under that mutant because other checks call
`clean()` in-process. The suite runs the units and has a check that the units exit 0, so a mutant the units kill also fails
the suite.

Four of the own mutants first survived (`R4_pkg_claude_prefix_off`, `R4_module_opt_off`, `R4_pkg_only_first_positional`,
`R4_code_tokens_not_pkg`): each control's input was already caught by a broader rule. Discriminating controls were added
(inputs that `forbidden_prog` alone does not match, checked by a unit), and two real gaps found on the way were fixed RED
first: `-m opencode_ai` was not matched (a Python module spelling; `_` is now read as `-`), and `--package=opencode-ai` was
not matched while `-p` was matched only by accident through the code-option path (`_PKG_OPTS` is now its own table).

## Evidence counts (this revision)

| Run | units passed/failed | mutants killed/total | suite passed/failed |
| --- | --- | --- | --- |
| baseline (review round 3, tip 29a30619) | 207 / 0 | 99 / 99 | 194 / 0 |
| new units against the round-3 tip driver and fence (RED) | 370 / 81 | | |
| final tree, run 1 | 489 / 0 | 139 / 139, 0 anchor errors | 194 / 0 |
| final tree, run 2 | 489 / 0 | | 194 / 0 |

Both final unit runs gave the same verdict list (sha256 of the PASS/FAIL lines sorted with `LC_ALL=C sort`, `e3a4ec70…`).
The mutant run's KILLED lines sorted the same way hash to `d6d78ab3…` (one full run on the final tree; an earlier full run on
an intermediate tree gave 132 / 136 with the four survivors named above).
Both final suite runs gave the same PASS list (`56674b22…`, 194 lines, the same hash as revision 3; the real-binary legs
printed NOTRUN).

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
- H7: the earlier statement that a run used "a snapshot that differs from the committed tree only in comments" cannot be
  reproduced now; revision 4 runs were all made on the worktree as committed (no snapshot).
- Over-redaction side effects of the wider key words (for example `token count 5`, and `user:V@host` forms inside
  `mailto:`-like text) are intended; no measurement of how often real OpenCode output hits them exists.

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
