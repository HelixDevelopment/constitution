# OpenCode live matrix: round-5 structural re-scope

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09 |
| Status | hermetic legs pass on the stub binary (counts below); real-binary and live legs NOT RUN |
| Base | revision 4 at vehicle tip 104a4b8f (review round 4 NO-GO, R1-R6, F1-F6, P1-P3); revision 5 is the structural round: a linear scanner with a value grammar replaces the regex tower, the fence becomes default-deny with per-family parsing and file-mutation hooks, and every pinned table gets generated boundary controls |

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

Revision 5 runs (units, mutants, suite, RED) were made inside `bwrap --dev-bind / / --unshare-net --tmpfs <passwd home>
--tmpfs /tmp --clearenv` with only `PATH`, `LANG` and `TMPDIR` set: no network, the operator's real home is NOT visible (review
round 4 noted that revision 4 ran with the real home mounted), and HOME is never set. Revision 4 runs used `--unshare-net` only. The units and the mutants take the
driver and the fence from `OCM_DRV` and `OCM_FENCE` when set, so a mutant is always a COPY; the files in the tree are never
edited by a mutant run.

## Finding classes and what replaced them

| Class | Findings | Replacement |
| --- | --- | --- |
| A, target redirect | R5-I1, m5-3, m5-7, F2, F3, F9, F11, R4, R6, R17, G2, G3, G4, G6, N2, N5, N8 | The child environment is BUILT from an allowlist (`ENV_PASS`, `LC_*`, the four `XDG_*_HOME` and `XDG_RUNTIME_DIR`); every other ambient name (`XDG_CONFIG_DIRS` and `XDG_DATA_DIRS` included) is dropped and recorded by name. HOME is always set by the driver. With `OC_HOME` every `XDG_*_HOME` is pinned under the fixture home and `XDG_RUNTIME_DIR` is dropped (G6). A redirect (`live_evidence=false`) is: HOME different from the passwd home, a non-default `XDG_*_HOME` or `XDG_RUNTIME_DIR` (an EMPTY value counts as non-default: the conservative direction, N8), ANY `OPENCODE_*` name in the child environment, a target knob, a driver-side input (`LD_*`, `OPENSSL_*`, `SSL_CERT_*`, `SSLKEYLOGFILE`, resolver variables, `GCONV_PATH`, `PYTHON*` unless `-I`) recorded as `DRIVER_ENV:<name>`, or a per-test redirect such as OC-02C's host being a static `/etc/hosts` entry (`RESOLVER:/etc/hosts`, G2). An EMPTY value of `OC_BIN`, `OC_EXPECT_VERSION`, `OC_API_PATH`, `OC_CTL_PATH` or `OC_ENDPOINT_SERVER` is refused (exit 4). A project config in the child working directory or any ancestor is refused (exit 4) before the run, and is checked again after every iteration: a config that appears during the run makes the record BLIND (`project_config_appeared`, N5). The loopback health probe uses an opener with no proxy handler, so an ambient proxy is never used (G4). OC-02C records the sha256 of the TLS peer certificate, or `none (plain http)` (G3). Every child runs in a private working directory. |
| B, protocol parsing | R5-I2, m5-1, m5-2, R8, R14, F5, G7 | Responses are parsed (JSON body, or SSE event by event until the id-1 response) with bounds on events, bytes and each line. Media types are compared exactly. A read timeout after the headers is a FAIL, not an unreachable endpoint. A session the probe opened is ended with DELETE. |
| C, process lifetime | R5-I3, m5-6, F7, R1, R2, R3, R5, R7, R13, R18 | Every child carries a per-iteration token and runs in its own process group. After each iteration a canary carrying the token must be seen by the scan (positive control); then every token-carrying process of our uid is swept (TERM, then KILL), with the start time re-checked before each signal and never pid <= 1 or the driver. The startup sweep has the same control, and a failed startup sweep or a blind instrument makes every executed test BLIND (F7). |
| D, suite hermeticity | m5-5, n5-4, n5-5, F1, F8, G5, G9 | Units and suite install an audit-hook fence (`tests/opencode_live/fixtures/fence.py`), in the Python process only. What it refuses and logs is stated exactly in the next section. Every refusal branch has a positive control in the units (a probe that must raise `PermissionError` and log one line of the right kind) and a mutant that removes it. Unreachable endpoints use a closed loopback port, never a name lookup (F8). Real-binary legs need `OCMT_REAL_BINARY=1` and were not run. |
| credentials | F4, R16, G1, H1, R1-R6, P2 | Revision 5 replaces the regex tower with ONE linear scanner (`redaction_spans`) over a normalized text, described in "Round 5" below. `has_credential(s)` and `clean(s)` use the same scanner, so `has_credential(clean(s))` is False by construction; the units check it over a generated corpus. The tables the scanner reads (`KEY_WORDS`, `BOUNDARYLESS_KEY_WORDS`, `SPACE_KEY_EXCLUDED`, `SCHEME_WORDS`, `SCHEME_VALUE_WORDS`, `TOKEN_PREFIXES`, `AWS_PREFIXES`, `REDACT_BOUNDS`, `SHAPES`) are pinned in the units, and every bound is tested on both sides. |

## What the fence refuses, exactly (G9, revision 5)

In the Python process that installed it, the fence refuses (raises `PermissionError`) and logs:

- every path-bearing file event in `_PATH_EVENTS` whose path resolves under `~/.config/opencode`, `~/.local/share/opencode`,
  `~/.cache/opencode`, `~/.local/state/opencode`, `~/.opencode` or `~/.pi`, under the resolved form of any of them, or under
  `~/.claude*`. `~` is the passwd home, never `$HOME`. The events are `open`, `os.listdir`, `os.scandir`, `os.walk`,
  `glob.glob`, `os.chdir`, xattr reads and writes, and the round-4 F4 mutation class: `os.remove`, `os.rmdir`, `os.mkdir`,
  `os.chmod`, `os.chown`, `os.utime`, `os.truncate`, `os.chflags`, `os.rename`, `os.link`, `os.symlink`, and shutil
  copy/move/rmtree/archive. Both paths of a two-path event are checked;
- a process start (`subprocess.Popen`, `os.exec*`, `os.posix_spawn*`, `os.system`), DEFAULT-DENY. The program is resolved through
  `shutil.which` with the PATH the child will get (the `env` argument of Popen or exec, F5) and then through `realpath`. A program
  named `opencode`, `pi` or `claude*`, or resolving under `~/.opencode`, is refused. For every other program, EVERY argument is
  checked: the word itself, its `=` and `:` parts, its shell words and its name-like tokens, with `~` and `$HOME` read as the
  passwd home. There is no wrapper list. So `bwrap`, `systemd-run`, `firejail`, `setpriv`, `prlimit`, `faketime`, `xvfb-run`,
  `dbus-run-session`, `tmux`, `valgrind`, `chroot`, `catchsegv`, `busybox`, and any unknown or renamed wrapper are fully checked
  (F3). Only four families are parsed, because their later arguments are data:
  - a shell running a SCRIPT FILE: its option values and the script path are checked, and the script's arguments are data. A
    single-dash cluster holding `c` switches to command mode, where every word is checked;
  - `python*`: clusters, attached and `=` values, `-W`/`-X` values, and the code, module or script;
  - `node`/`nodejs`/`deno`/`bun`: code options in every form, value options, the script, and deno subcommands;
  - package managers (`npm`, `pnpm`, `yarn`, `bun`, `npx`, `bunx`, `pnpx`): a subcommand in `_PKG_INERT` (install, add, ls ...)
    leaves its package names as data, and every other subcommand is checked in full (F1, F2);
- network: unchanged from revision 4 (F6: no finding).

It does NOT see (honest boundary): a RENAMED COPY of the binary. A copy, as opposed to a symlink, has no name and no path that
ties it to OpenCode, so `cp opencode /tmp/x; /tmp/x` is allowed; only content hashing could catch it, and that is not built.
It also does not see: a program name built at run time inside launcher code; commands a shell reads from a script file or from
stdin; file state read by `os.stat` or `os.access` (they raise no audit event); a path relative to a `dir_fd`; access through an
already-open descriptor; native code and `ctypes`; and every process this one starts. A NAME passed to `connect` is resolved by
the C layer before the event. Over-approximations, recorded on purpose: `busybox` is checked in full like any unknown program,
and node value options are checked (`node --title opencode app.js` is refused). The external backstop remains the review
sandbox.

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

## Round 5: the redactor grammar

`normalize` and the views:
- `normalize` removes every terminal escape sequence (CSI with any parameter bytes, OSC, DCS/SOS/PM/APC, 8-bit CSI, truncated
  sequences), every other C0/C1 control except TAB/LF/CR, and every Unicode format character, then applies NFKC (fullwidth `：`
  becomes `:`).
- A TWO-BYTE escape (`ESC 7`, `ESC M`, `ESC ( B`) consumes its final byte on a terminal. Neither reading is safe on its own:
  - read as a terminal reads it, `pass ESC w ord=V` becomes `passord=V`. This leak was found in this round while writing the
    control-byte witnesses;
  - read the other way, `password ESC 7 =V` becomes `password7=V`.
  So the scanner reads BOTH views (`_views`, both are deletions of one marked string, linear), maps EAT-view spans onto the KEEP
  view, and `clean()` returns the KEEP view. Over-retention, recorded: `ok ESC 7 fine` becomes `ok 7 fine`.

The scanner (`redaction_spans`) is linear. It scans identifiers once, classifies each in Python, and resumes every value scan
after the value. The grammar is:
- KEY [closing quote] [ws] [`is`|`was`] [ws] [OPERATOR] [ws] VALUE.
- OPERATOR is the whole run of `= : ! < > ~` and `->`, so `=>`, `:=`, `==`, `->` and `is:` are all consumed (R1).
- VALUE is a quoted string up to its UNESCAPED closing quote, or the whole non-space run.
- A KEY is an identifier whose SEGMENTS contain a key word: segments are split on `_ . -`, camelCase, PascalCase and acronym
  boundaries, and adjacent segments are joined, so suffixes, prefixes and `DB_PASSWORD_PROD`, `ClientSecret`, `DBSecret` and
  `clientSECRET` all count (R2, R3). An identifier that ENDS with a key word also counts (`mysecret=`).

Separate shapes:
- PEM private keys, URL userinfo (password up to the LAST `@`; `host:PORT/..@` is a port), bare `user:V@host`, `Cookie:` headers,
  `Authorization: <scheme> V`, `Basic V` standing alone, `IDENTIFIED BY V`, `<key>V</key>`, `sshpass -p V`, `-pV`;
- known token prefixes, AWS key ids, JWTs and 40-character tokens. Every length bound is in `REDACT_BOUNDS` (R4).

`clean()` repeats until the text is stable, at most 8 passes.

Over-redaction, kept on purpose and pinned by unit checks both ways:
- `PASSWORD_FILE=/p`, `token_count=3`, `token count 5`, `--password-file /p` lose their value.
- `auth` is the one key word kept out of the space form (`auth failed`).
- `max_tokens=100` (a plural segment) is untouched.

Honest boundaries:
- A URL password that is all digits and followed by `/` (`https://u:8443/pw@h`) is read as a port and kept.
- A secret with no key, no known prefix and fewer than 40 characters is not detectable by shape.
- Revision 5 drops redundant table members (P2: the `.` separator member no longer exists, since segments are split on `.`).

## Round 5: generated controls and instruments (R6, P3)

The units hold a pinned copy of every table the redactor or the fence reads. Controls are generated from the UNION of pin and
code, so a dropped member keeps its controls and fails. `_PROGS` and `_PKG_NAMES` are now pinned (P3). For every bound in
`REDACT_BOUNDS` the units test the value exactly at the bound (redacted) and one below (kept). This covers token lengths, JWT
segments, scheme values and the AWS tail, and kills RV4_02 to RV4_05.

Value-length controls:
- XML values of increasing length (RV4_10);
- the multi-`@` URL userinfo (`rsplit`, the URL side of RV4_13);
- `+O`/`-o` value options of every shell (RV4_12);
- the multi-`@` package spec (RV4_13);
- every code-token spelling of a state path (RV4_14).

Key grammar grid: each key word × 16 spellings × 21 operators × 6 value forms.

Every class member gets one control:
- each C0 control byte and DEL inside a key;
- each two-byte escape form;
- every shell (including the positional-program form `bash -lc 'exec "$0"' opencode`, which killed the surviving
  `FN_shell_c_cluster_missed`);
- every deno subcommand;
- 40 wrapper names with default-deny positives and negatives;
- every file-mutation event against every state dir.

Instruments:
- Invariant corpus: 4000 generated texts (seed 20261209, ANSI and escape families included). For each, `has_credential(clean(t))`
  is False and `clean` is idempotent.
- Linear-time probe: 657 generated repetition patterns, each at N=4000 and 4N, timed in a child process RELATIVE to the same host's
  rate on benign text. Bound: t(4N)/t(N) <= 8 and t(4N) <= 60 × the benign rate × 4N; a suspect is re-measured at 16N before it is
  called non-linear. A confirmed non-linear pattern ends the probe. Control needle (corrected in the resume run, see below): the
  units run the SAME probe on a copy of the driver whose identifier scan re-reads the whole text at every identifier (quadratic,
  every result unchanged) with the single pattern `a ` at N=250, and require it to be flagged, and the same run on the real
  driver to be clean (`R5_linear_probe_control_needle_flags_quadratic_copy`). Measured once by hand: ratio 4N/N 20.1 for the
  quadratic copy, 4.54 for the real driver, 17 s.
- The R1-R4 leak table, which includes every ESC family.
- Reviewer witnesses: the 16 witnesses of RV4_01..16 are unit checks, copied verbatim. RED for them: each reviewer mutant, applied
  byte for byte with the reviewer's own `rv_mutants.py` anchors to the 104a4b8f driver or fence, makes its witness check fail for
  15 of 16 (RV4_01 to RV4_08 and RV4_10 to RV4_16). RV4_09 is caught either way, which matches the reviewer's equivalence finding. RV4_09 is the reviewer's own equivalent and
  is kept as a witness. The 16 reviewer MUTANTS edit regexes that no longer exist, so they cannot be applied to this tip. Each is
  RETIRED in `unit_mutants.py` with the round-5 mutant that covers its class: the bound mutants, the per-shape filters and the
  table-member removals.

P1, the revision-4 RED count, is corrected. The committed revision-4 units against the round-3 driver and fence gave 381/108, as
review round 4 measured, not the 370/81 that revision 4 stated: that run used an intermediate unit file. Revision 5's RED and
GREEN runs below were each made twice on the FINAL unit file, and the verdict-list hashes are given.

F5: covered by the `shutil.which` + `realpath` resolution above, with symlink-alias unit controls. F6: no change (no finding).

## Mutants (revision 5)

`unit_mutants.py` applies each mutant to a COPY of the driver and/or the fence. Every anchor must occur exactly once.
- Mutant set: @@MUT_TOTAL@@ mutants, 0 anchor errors. They are the round-1 to round-4 mutants still anchored in this code, plus the
  round-5 mutants: normalize, views, key classification, value grammar, URL, tokens, the quadratic-scanner control needle, and
  fence wiring and parsing.
- Each of the 18 shapes is turned off by its own filter.
- Generated table-member mutants (ast-located): each member removed, and each bound ±1.
- 38 obsolete mutants are RETIRED, each mapped to its replacement.
- `_NODE_VALUE_OPTS` and `_PKG_INERT` member removals are not generated. Removing a member makes the fence STRICTER (equivalent by
  design).

A first full run on an intermediate tree left five survivors. Each got a witness that only its branch catches, and each was
confirmed killed:
- `FN_shell_c_cluster_missed`: the positional-program form;
- `R5_ctrl_kept`: control bytes inside a key;
- `R5_segments_no_camel`: `clientSECRET V`;
- `R5_segments_no_acronym`: `DBSecret V`;
- `R5_end_words_off`: `mysecret=V`.

While testing the ESC handling a real leak was found: a two-byte ESC form (`ESC 7`, `ESC w`) inside a key either eats a key letter
(`pass ESC w ord=V`, leaked when the final byte is kept) or must keep it (`password ESC 7 =V`, leaked when it is dropped). One
reading cannot cover both, so `clean()` and `has_credential()` now scan BOTH views (final byte kept, final byte dropped) and
redact the union, mapped back onto the kept view. Four mutants guard it (`R5_eat_view_off`, `R5_keep_view_drops_final`,
`R5_clean_skips_dual_view`, `R5_esc_two_byte_removed_whole`).

The first fixer's full run on the final driver and fence (before the resume) left nine survivors. The unit file was then changed by ADDING tests only (no test
removed or weakened; the driver and fence were not changed), and the nine were rerun with `OCM_ONLY_MUTANTS` on the final tree:
all nine killed (killed=9 survived=0). Witnesses:
- `R5_clean_one_pass_only`: a fixpoint witness that needs a second `clean()` pass;
- `R5_value_quote_stops_at_space`, `R5_value_quote_off`: quoted values holding a space (`"ab V"`, `'ab V'`, `` `ab V` ``);
- `R5_url_slash_before_colon_admitted`: negative controls `https://example.com/wiki/User:Bob@host` and `https://h.example/a:b@c/d`;
- `R5_long_token_before_known`: a 40-character `ghp_` piece is labelled only `long_token`, a 20-character one only `known_token`;
- `R5F_word_eq_split_off`, `R5F_word_shell_words_off`, `R5F_token_no_slash`: each layer of the argument check gets an input that
  only that layer turns into the state-dir path `~/.pi` (an `=` value, a quoted shell word, a slash token inside `x,~/.pi`), each
  with a `~/.pj` negative control; checked first on copies with each mutant applied (each breaks only its own witness);
- `R5F_pkg_scheme_kept`: `_pkg_forbidden("npm:opencode-ai")` and `jsr:claude-x` refused, `npm:left-pad` allowed.

These four fence survivors existed because the layers of `_word_forbidden` overlap: the composed check still refused every earlier
input with one layer removed. The new witnesses test each layer on its own input.

## Resume after the host reset (2026-12-09)

The first revision-5 fixer was stopped by a host hardware reset before its final mutant run. The resume checked every changed
file first (no NUL byte, each file compiles, each ends at its last statement), matched the five files to the hashes the first
fixer recorded before its last runs (`sha256sum -c`, all OK), and then re-ran everything. Three things changed:

1. The linear probe's control needle was too weak. The old needle mutant only copied the text at every identifier. The real
   redactor costs about 2 us per character of Python work, so the copy did not move the 4N/N ratio. A run on this tree with
   `OCM_ONLY_MUTANTS=R5_quadratic_scanner` reported it SURVIVED. The first fixer's "KILLED" depended on host load. The needle is
   now inside the units (see "Instruments" above) and the mutant uses the same quadratic edit.
2. `C_double_fork_found_by_token_and_reaped` waited a fixed 1.0 s for a grandchild fork. Under host load (load average above 40)
   the second RED run reported it FAIL while the first reported PASS. A standalone reproduction with a 1.5 s delay before the
   first fork sees 1 process after the fixed wait and 2 after a polled wait. The grandchild now prints `ready` and the check
   waits for it (30 s deadline). A new check (`C_ready_handshake_waits_slow_child_and_refuses_silent`) shows the wait waits for a
   slow child and reports a silent one as not ready. No other unit waits a fixed time for a child to fork: the two other
   `time.sleep` calls follow `Popen`, which returns after exec.
3. `unit_mutants.py` keeps each mutant's FAIL lines. A kill whose every FAIL line is load-dependent (`linear_time`,
   `linear_probe`, `TimeoutExpired`) is printed as `KILLED_TIMING_ONLY` and counted in `timing_only=` in the summary. Such a kill
   is not proof on its own; each one is listed below.

Independent probes run in the resume, outside the unit file, on the final tree and on the 104a4b8f parent as control:
- the 18 leak rows of review round 4 (R1 to R4), with a 10-character canary: 0 leak on this tree, 18 of 18 leak on the parent;
- review R5 inputs: under 0.05 s each on this tree; the parent did not finish the set in 200 s;
- 29 bypass commands of review F1 to F3 plus RV4_12 and RV4_13: 0 allowed on this tree, 27 allowed on the parent (the parent
  refused 2); 6 ordinary commands are still allowed on this tree;
- review F4: 8 mutating calls on files under each of `~/.claude`, `~/.pi` and `~/.config/opencode` (a tmpfs home in the
  sandbox): 24 of 24 refused; removing a file under `/tmp` is allowed.

## Evidence counts (revision 5)

All runs below were made by the resume, on the tree whose hashes are listed after the table, in the sandbox described above.

| Run | units passed/failed | mutants killed/total | suite passed/failed |
| --- | --- | --- | --- |
| baseline (review round 4, tip 104a4b8f) | 489 / 0 | 139 / 139 | 194 / 0 |
@@ROWS@@

@@HASHES@@

## Convergence assessment (§11.4.276(E))

Round 4 found the same shape again: members were added one at a time while the surrounding forms stayed untested. Round 5
replaced the mechanism rather than adding members:
- the redactor is a grammar, not patterns;
- the fence is default-deny, not a wrapper list;
- controls are generated from tables, not per member.

What is closed by construction:
- unknown wrappers (default-deny);
- multi-character operators and value forms (the operator run is consumed whole);
- key spellings (segment classification);
- backtracking (no regex with overlapping repetition; measured by the linear probe with a control needle);
- the `clean`/`has_credential` divergence (one scanner, invariant corpus).

Classes NOT closed, for an operator decision:
1. The renamed-copy class in the fence. Evidence: a copied binary has no name or path in common with OpenCode. Closing it needs
   content hashing of every started program against the real binary's digest. That digest is not pinned (see owed items), and the
   suite never runs the real binary.
2. Shape-free secrets: a value with no key word, no known prefix and fewer than 40 characters. No grammar can catch it. The
   alternative is redacting all non-dictionary words, which would make the evidence unreadable.
3. Over-redaction choices (the segment rule, `token count 5`, the keep view after a two-byte escape). These are a policy, not a
   defect, and are recorded above so the operator can choose differently.
4. Fence gaps that need a mount namespace, not an audit hook: `os.stat`, `dir_fd`, open descriptors, native code, and child
   processes.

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
