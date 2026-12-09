# Claude live matrix: D20 threat boundary

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09 (revision 5, the structural replacement after the round-5 review F5-1..F5-8: the launcher-phase trust assumption and the state-transition table (I15), the `may_effect` predicate (I14, I15), the harness-timeout sentinel and the C8 budget (I16), residuals R20..R22; the duplicate mutant labels HM30..HM33 of round 5 renamed HM36..HM39. 2026-12-08: round-4 structural fixes F-A..F-I: the trace set derived from a kernel inventory (I12), socket paths (I13), unknown outcomes (I14), one native-name rule for every call including exec (I9), CLONE_FS only, a `--setenv` name allowlist (I8), the mount-table wording (I8, R10), residuals R14..R18. Round 3: structural fixes N1..N8: M9 per-arch and `int 0x80`; integrity rows I8..I11; residuals R10..R13. Round 2: F1..F11, rows M9, M10, bind and host-access tables, the class sweep of host-side path lookups) |
| Status | fixed for the structural re-fix item (§11.4.276(E)); changed only by a recorded operator decision (§11.4.66) |
| Revision note | Revisions 2, 3, 4 and 5 add mechanism and integrity rows and residuals (allowed by the rule under the M table) and documentation. The sections Asset, Adversary model, In scope, Out of scope and Success criterion are unchanged from revision 1. |
| Applies to | `scripts/testing/live_claude_matrix.py`, `scripts/testing/d20_jail.py`, `scripts/testing/d20_verifier.py`, the multitrack roster module `scripts/multitrack/lib/roster.sh` |
| Source | re-analysis dossier of `vehicle/claude-live-matrix` (stopped at R_max 5), section 0 |

## Asset

The quota and the session state of the operator's native Claude Toolkit aliases `claude1` to `claude5`: their config dirs
`~/.claude-claude1` to `~/.claude-claude5`, and the stale `~/.claude1` to `~/.claude5` form. Operator decision D20 says they
are in heavy use on other projects. Secondary asset: no paid model call is spent by the matrix without an operator decision.

D20, verbatim (`docs/CONTINUATION.md:638`): "Do not trigger or use any of Claude Toolkit claude native aliases (claude1,
claude2, claude3, claude4, claude5) since we are using them now heavily on different project(s) !!!"

## Adversary model

Not malicious code. The adversary is a correct-looking but buggy harness, a test, a suite run by C8, an MCP server started
by C6, a generator run by C7, or a later edit by an agent, that by accident:

1. executes the real `claude` binary with anything beyond `--version`;
2. runs any `claude1..5` alias;
3. reads, writes or executes anything inside a native config dir;
4. talks to a running native-alias session (IDE socket, process cwd).

## In scope

Every process the harness starts and every descendant, on this host, under the operator's uid.

## Out of scope (stated, not claimed covered)

- other users and root;
- a deliberately hostile binary that escapes a user namespace through a kernel bug;
- the operator's own interactive sessions;
- network calls with credentials the child never had;
- IPC to a running native session over a shared network namespace (mechanism M8 below) while the jail keeps the host
  network namespace; whether to unshare the network is operator decision OD-7.

## Success criterion

1. Prevention by construction: no child of the matrix CAN reach a native dir or the real `claude` binary, because every
   child runs in a mount and pid namespace (bubblewrap) whose filesystem is an allowlist of binds and whose `/home` is an
   empty tmpfs. The real binary is bound only for the C1 real-run leg, and that leg is off unless the operator enables it.
2. Measurement: no child DID, proven by a kernel trace (`strace -ff`) read back by an allowlist verifier with a positive
   and a negative control needle.
3. A breach halts the whole run with exit code 3.

String recognition of native names is a logged lexical pre-check, never the guarantee.

## Reach mechanisms (enumerated by kernel mechanism, not by spelling)

| # | Mechanism | Closed by |
| --- | --- | --- |
| M1 | path resolution reaches a native dir (any path syscall, symlink target, readlink) | jail: the dirs do not exist in the mount namespace |
| M2 | exec of the real binary by path (absolute, relative after `cd`, symlink, hardlink, versioned sibling) | jail: binary not mounted (C1 leg only, read-only, fixed argv) |
| M3 | exec by fd (`execveat`, `AT_EMPTY_PATH`, memfd) | jail; the verifier counts `execveat` like `execve` |
| M4 | exec of a byte-identical copy | jail: the binary cannot be read to copy it; verifier sha256 check |
| M5 | indirect exec through an interpreter or loader (`sh -c`, shebang, `env`, `ld.so`) | jail: the target is absent whatever the indirection |
| M6 | inherited state: env value, cwd, `TMPDIR`, PATH entry, inherited fd | jail with `--clearenv` and an allowlisted env; `close_fds` |
| M7 | another process's view: `/proc/<pid>/cwd`, `/proc/<pid>/root`, `/proc/<pid>/fd` | `--unshare-pid` |
| M8 | IPC to a running native session (loopback or abstract socket) | OPEN unless the network is unshared (OD-7) |
| M9 | a file operation submitted through io_uring (a submission queue entry is not a syscall, so strace does not see it) | seccomp filter in every jail: `io_uring_setup`, `io_uring_enter`, `io_uring_register` return EPERM (round-2 F11) for BOTH audit arches of the machine (x86_64 with its 32-bit compat arch, aarch64 with its compat arch; the x32 bit is masked off) (round-3 N4). `jail_selfcheck` probes `io_uring_setup` inside the jail through the native syscall AND through `int 0x80` (the ia32 entry; want EPERM for both); the host `int 0x80` probe is the positive control (want allowed), recorded as `io_uring_ia32_skip` where the host has no ia32 entry. `test_d20_jail.py` runs the filter program in a cBPF interpreter over 2 machines x 3 arches x 5 syscall numbers (`seccomp_matrix`) |
| M10 | a child undoing the jail: a nested user namespace to remount, a capability, input injected into the caller's terminal, outliving the harness | `--unshare-user --disable-userns` (probe: a nested user namespace is refused), NoNewPrivs 1 and CapEff 0 (probed), `--new-session` (probe: the session id inside is 1), `--die-with-parent` |

A new finding must be placed in a row M1 to M10, or a new row is added with its own jail property.

## Measurement integrity (how a child could make the measurement lie)

These are not reach mechanisms: they do not reach the asset. They are the ways a child could make a breach look clean.

| # | Way | Closed by | Pinned by |
| --- | --- | --- | --- |
| I1 | delete or edit its own trace | strace runs OUTSIDE the jail and starts bwrap. The trace root (a `cct.` mkdtemp) is never bound into a jail. Preflight refuses a trace root inside or above the scratch or the project, and the jail self-check proves a needle file in it invisible. The verifier is BLIND when any traced process, the first one included, has no trace file, or a trace file has no exit record (round-2 F1). | J9, L6, L7 |
| I2 | a trace that holds nothing | BLIND when the root process does not start with the launcher exec (`root_exec`), or when no exec succeeded beyond the launcher | J22 |
| I3 | an exec the harness cannot identify while the real binary is mounted (C1) | an exec under the scratch or the project whose host file cannot be identified through the bind table is BLIND | J21 |
| I4 | make the harness stat or open a path a child planted (a symlink or FIFO in the scratch or the read-write project) | the host-access table below: fd-based reads with O_NOFOLLOW, exec paths mapped through the bind table only, a walk that stops before it leaves a child-writable root (round-2 F2, F3); every PATH lookup and every jail-builder resolution walks the path and judges a symlink into a native dir from `readlink` alone (round-2 class sweep) | J18, J23, J24, HM20, HM25, HM28, HM29, JM26..JM29 |
| I5 | redirect, replace or rename the evidence | the evidence dir is opened once with O_DIRECTORY and O_NOFOLLOW; every write goes through that fd (an O_EXCL, O_NOFOLLOW temp name, then a rename in the same dir). A renamed or replaced evidence dir path is reported as `evidence_dir_moved` and the run exits 2. `index.json` carries the sha256 of every record. | J20, HM21, HM22 |
| I6 | lose a breach | the trace files, the full verifier JSON and a hashed record are written into the evidence dir BEFORE the run halts (round-2 F6). Without an open evidence dir the trace root is kept and named in the index. | J19, HM15, HM16 |
| I7 | replace the shims or the shim log | both are read through the scratch dir fd with O_NOFOLLOW and compared with the sha256 the harness wrote; a replaced log is counted as `shim_log_tampered` | RV1, RV1b, RV6 |
| I8 | a jail argv that is not the jail the rules describe (an extra bind, a read-write bind of the home, a mount after `--clearenv`, a launcher that is not bwrap) | round 3 (N3, N8): `check_argv` is a WHOLE-argv allowlist with the arity of every option the builder emits: every bind before `--clearenv` must be the scratch (read-write, once), the project (once), a declared tool bind or the real claude (C1 only); after `--clearenv` only `--setenv` and one final `--chdir` inside the project or the scratch. Round 4 (F-D): a `--setenv` name is accepted when it is on the harness allowlist (`SETENV_ALLOW_EXACT` plus the `SETENV_ALLOW_PREFIX` prefixes), or, as a per-call extra (an MCP server's declared env, a self-test variable), when it is a plain identifier outside the enumerated loader/interpreter hook class (`LD_*`, `BASH_ENV`, `PYTHON*`, `NODE_*`, `GIT_*`, ...) and not credential-shaped (`TOKEN`, `SECRET`, `API_KEY`, `ANTHROPIC_*`, `CLAUDE_CODE_*`, ...); the value of `HOME` and `TMPDIR` must lie inside the scratch. The builder applies the same rule, and the test checks that every name the harness passes (`ENV_ALLOW_*`, the shipped MCP env names) is accepted and every hook and credential name refused (residual R19). The launcher is the real bwrap by dev+ino, in `check_argv` and again in `launch_prefix` (never by a name ending in `bwrap`). The mount table is read ONCE per run, in the preflight self-check jail only (round 4, F-E: earlier revisions said "at run time", which overstated it): `jail_selfcheck` reads `/proc/self/mountinfo` there: no mount whose root or mount point names a native dir, no mount point with the dev+ino of the home or an ancestor, and the control (`/usr`) found; a table without the control is BLIND. Case jails (C8's read-write-project jail, the tool-bind jails and every other case) are checked statically by `check_argv` only; their mount tables are not read | `allowlist_cases` A..X, `argv_exact`, `mounts_clean`, `mounts_detect`, `mount_control_needle`, `setenv_names`, J28, NX1, NX2, NX8, JM33..JM46, RY21, RY23, HM34 |
| I9 | reach a native dir through a path the verifier did not resolve (a relative path after `chdir`, a dirfd, a second path argument, a symlink target, an exec through a native component, a thread with its own cwd) | round 3 (N1): every path argument of every traced syscall is resolved against the tracked cwd or the dirfd's `-y` decoration; a successful call whose path cannot be resolved is BLIND. Round 4 (F-B): ONE native-name rule for every traced call, `execve` and `execveat` included, applied before any other rule, on the raw join, its lexical normalisation and every `-y` decoration of the line outside quoted strings; an exec whose walk passes a native component (`.claude1/../t`) is B3, a failed one a native probe. Round 4 (F-H): a child shares its parent's cwd only when the clone carried `CLONE_FS`; a thread without it keeps its own cwd. The child's start directory is the `--chdir` value of its own jail argv, fixed at launch (N2); the harness never re-resolves it on the host after the child ran | `test_d20_verifier.py` R1..R27, X1..X5 (exec via `.claude1/..`), T1 (thread without `CLONE_FS`), RY15i, L8 (a live run: `chdir` into a native-named dir, then 15 relative path syscalls, every one a B3), J25, J29, HM30, RY26 |
| I10 | make the verifier crash or go BLIND and lose the trace that explains it | round 3 (N2, N6): any non-D20 exception while verifying is BLIND (the error is recorded in the command entry), never an untyped crash; `main()` turns any other exception into `aborted=internal_error`, writes `index.json`, cleans the scratch and exits 2. A BLIND or unverifiable trace is kept (KEEP_TRACE) and `index.json` names it in `kept_trace_root` | J26, J27, HM31, HM32, HM33, HM35 |
| I11 | hide an event by pid reuse, by a thread exec, or by an unpaired record | round 3 (N5, N6, N7): strace runs with `-A`, so a reused pid appends to its file and events after an exit record are BLIND; an exec by a non-leader thread is paired with its `superseded` record and resume in the leader's file (strace 6.19 layout) and then judged; any unpaired `<unfinished ...>` / `<... resumed>` record is BLIND | `test_d20_verifier.py` C8..C16, NX3, NX4 rows |
| I12 | use a path syscall that is not in the trace set (strace prints only the `-e trace=` set, so such a call leaves no record to judge) | round 4 (F-A): the trace set is DERIVED, not chosen. `scripts/testing/d20_syscall_inventory.py` reads the running kernel's syscall tables (x86_64 and i386) and the prototypes in `syscalls.h` / `compat.h`, lists every syscall whose prototype carries a user string, socket address or an indirect carrier (153 candidates on kernel 7.0.0-44-generic) and classifies each one (`path`, `sockaddr`, `indirect`, `out`, `data`, `name`, `noptr`). A seccomp ENOSYS probe calls every x86_64 number, every i386 number through `int 0x80`, and the socketcall and ipc subcalls under strace, so the names and argument positions strace prints are MEASURED. The verifier's tables (`PATH_ARGS`, `SOCKADDR_ARGS`, `INDIRECT`, `OUTPUT_ARGS`, `NO_PATH_ARGS`) must equal the live trace set (101 names) and the inventory's kinds, both directions, with control needles; a traced name strace cannot name (`syscall_0x...`) or a name not in the tables is BLIND | `test_d20_verifier.py` I1 (trace set == tables), I2 (inventory kinds == tables, no unclassified candidate), I3 (printed string positions == `PATH_ARGS` plus `STRING_NOT_PATH`), R17 |
| I13 | reach a native path through an `AF_UNIX` socket address (`bind` creates the path, `connect`, `sendto`, `sendmsg` and `sendmmsg` walk it) | round 4 (F-A): the five calls are traced (`SOCKADDR_ARGS`); every `sun_path` is resolved (relative ones against the tracked cwd) and judged by the native rule; an abstract name (`@...`) is not in the file system; an address strace could not decode on a successful call is BLIND | `test_d20_verifier.py` S1..S9, L9 (a live run: `bind`, `connect`, `sendto` and `sendmsg` on a relative native-named socket path inside the scratch, every one a B3) |
| I14 | hide a path access in a call whose outcome strace could not see (`= ?`: the tracee died inside the call, which may have completed) | round 4 (F-C): an unknown outcome is never a failed call. A native name with `= ?` is BLIND (not a probe); an exec, an indirect carrier or a call with an unresolvable name whose outcome is `= ?` is BLIND | `test_d20_verifier.py` Q1..Q3, RY14 (pinned in both directions) |
| I15 | change HOW a later path string resolves, so the verifier resolves it against the wrong cwd or root: a cwd shared or split (`clone`/`clone3`/`fork`/`vfork` with or without `CLONE_FS`, `unshare`), a new root (`chroot`, `pivot_root`, `setns` into a mount namespace), a mount or a mount object (`mount`, `umount`, `umount2`, `open_tree`, `open_tree_attr`, `fsopen`, `fspick`, `fsconfig`, `fsmount`, `move_mount`, `mount_setattr`) | round 5 (R4-1, R4-2) and the structural replacement after the round-5 review (F5-1, F5-2). ONE predicate `may_effect(ret)`: a call "may have taken effect" when it succeeded or its outcome is unknown (`= ?`); every state rule uses it. The STATE TRANSITION class is DERIVED, never chosen by name: `d20_syscall_inventory.state_candidates` = every syscall whose kernel prototype has a clone / unshare / namespace flags parameter, plus the MOUNT API (`mount_api_candidates`: every syscall named `name()` in a block-comment line of the uapi `mount.h`, plus every syscall whose prototype takes `struct mount_attr`, `struct mnt_id_req` or an fs context fd); the classification table below must equal `d20_verifier.STATE`, and the trace set must hold it (I4, both directions, with control needles). Rules, by an ALLOWLIST (never a denylist): (1) `unshare`/`clone`/`clone3` whose flags strace did not decode (a hex residue, no `flags=`, an undecoded `clone3` struct) are BLIND everywhere, the launcher phase included; (2) decoded `unshare` flags must lie in {`CLONE_FS`, `NEWNET`, `NEWUTS`, `NEWIPC`, `NEWCGROUP`, `NEWTIME`, `NEWPID`, `SYSVSEM`, `FILES`}, decoded `clone`/`clone3` flags in the process-creation flags plus the same namespaces; anything else (`NEWNS`, `NEWUSER`, an unknown name) is BLIND outside the launcher phase; (3) `unshare` with `CLONE_FS`, `CLONE_NEWNS` or `CLONE_NEWUSER` gives the caller a COPY of its fs object (the kernel forces `CLONE_FS` for both namespace flags), so a CLONE_FS sibling's later `chdir` no longer moves it; (4) `setns` is allowed only into exactly ONE decoded namespace of {`NET`, `UTS`, `IPC`, `CGROUP`, `TIME`, `PID`, `USER`}; (5) every mount-API call that may have taken effect is BLIND outside the launcher phase. LAUNCHER-PHASE TRUST ASSUMPTION: the root process (the launcher `root_exec`, the real bwrap by dev+ino, I8) and every process it cloned, until that process's first SUCCESSFUL exec, build the jail; their decoded state transitions are not judged (a failed exec does not end the phase, RR5; a payload child of a launcher child is judged from its own clone time, RR2). This assumes the bwrap binary itself is correct: the adversary model is the code run INSIDE the jail (a buggy harness step, test, suite, MCP server or generator), not the launcher; a defective launcher is outside it (R20). Every other rule (native names, exec allowlist, indirect carriers: a launcher `fsconfig FSCONFIG_SET_PATH` is still BLIND) applies in the launcher phase too | `test_d20_verifier.py` ST1..ST14, R5-F1*, R5-RR1..R5-RR7, R5-LU/R5-LUc, R5-F2*, R5-C*, R5-CP, N5l, I4; mutants RZ1..RZ11, RR2, RR5 (reviewer, verbatim), R5S1..R5S12; L10 (live) |
| I16 | make a check look decided when the harness gave up on the child (a child that outlives its time budget) | round 5 (R4-4) and the structural replacement after the round-5 review (F5-3, F5-4). A child killed at its harness budget gets the SENTINEL rc `HARNESS_TIMEOUT_RC` (-1024: outside 0..255 and every negative signal number; never 124, which a child can return itself) and the marker `D20-HARNESS-TIMEOUT` on stderr. `sh()` FAILS CLOSED by default: after the trace is verified it raises `D20Blind` (the check is BLIND, never PASS and never FAIL); the callers keep their own `_no_timeout` checks as a second line (C1 `--version` and its negative control, C5 guard probes, C7). Only C8 opts in with `on_timeout="sentinel"`, because it runs three suites and reports each: a timed-out suite alone is BLIND, a suite that FAILED is FAIL even when another timed out (RH5). An unknown `on_timeout` mode is a `ValueError`. The C8 per-suite budget is 3600 s by default; `CC_C8_SUITE_TIMEOUT_S` overrides it only with a plain ASCII positive integer, capped at `C8_SUITE_TIMEOUT_MAX` = 86400 s; a digit string longer than nine significant digits is capped without `int()` (Python refuses `int()` of more than 4300 digits, and a huge budget overflowed the timeout machinery) | `test_live_claude_matrix.py` F5-3/RH2..RH4 (fake sh), F5-3 real-jail `sh` cases, C8 T1..T4, F5-4 bounds; mutants HM36..HM45, RH2..RH6 (reviewer, verbatim) |

## Jail bind table (what exists inside every jail)

| Inside the jail | Source on the host | Mode | Rule |
| --- | --- | --- | --- |
| `/usr`, `/etc` | the same host path | read-only bind | fixed list |
| `/bin`, `/sbin`, `/lib`, `/lib32`, `/lib64`, `/libx32` | the host symlink target, or the host dir | `--symlink`, or read-only bind | only those that exist on the host |
| `/home`, `/tmp`, `/run`, `/var`, `/opt`, `/mnt`, `/media`, `/srv`, `/root` | nothing | empty tmpfs, writable by the child, discarded at exit | `/tmp` and `/opt/d20-tools` are writable inside the jail, so neither is exec-allowed as a whole (RX15, J17) |
| `/proc`, `/dev` | a procfs of the jail's own pid namespace, a minimal dev | | |
| the project, at its resolved path | the project root | read-only bind; read-write only for C8 (`project_rw=True`) | `resolve_bind_source` |
| the scratch, at its resolved path | the run's `ccm.` mkdtemp | read-write bind | `resolve_bind_source`; HOME and TMPDIR are created inside it one component at a time, and an existing component that is not a real dir (a planted symlink) is refused, never followed (`_plain_dir`); a HOME equal to the scratch is refused by the builder, and `_plain_dir` refuses a path with a `..` component (`relative_to` is lexical: `scratch/../x` counted as inside before the round-2 sweep) |
| `/opt/d20-tools/<name>` | ONE regular file (a guard copy, the lumen binary, the self-check tool) | read-only bind | never its directory (round-2 F4); a plain, non-native file name; one destination per bind; sha256 recorded |
| `/opt/claude/claude` | the resolved real `claude` file | read-only bind | C1 leg only, with the operator opt-in `CC_ALLOW_REAL_CLAUDE_VERSION=1` |
| (not present) | the trace root, the real home, every native dir | not bound | |

`resolve_bind_source` refuses a source whose path or resolution names a native dir (the resolution is `walk_no_native`, which
judges a symlink from `readlink` and never lstats a native-named path), a source that does not resolve,
and a source that is too broad: `/`, an ancestor of (or equal to) the real home or `$HOME`, or a directory with a
native-named direct child (only the names are listed; nothing native-named is stat-ed or opened). Environment values and
the start directory that name a native dir are refused too. The exec allowlist is `/usr`, `/bin`, `/sbin`, the `/lib*`
dirs, the project, the scratch and the EXACT destination of each tool bind; in the C1 leg it is exactly
`/opt/claude/claude`.

## Host-access table (what the harness itself touches, outside the jail)

| Access | Where the path comes from | How it is done |
| --- | --- | --- |
| the lexical pre-check of argv, env and cwd; inspected files; settings JSON; guard paths; lumen candidates; parent PATH entries | harness inputs and operator config, never a child | `d20_resolve`: a component-by-component walk. A component whose path names a native dir is never lstat-ed; a symlink whose target names one is judged from `readlink` alone. Inside a child-writable root (the scratch; the project once C8 ran) a followed symlink taints the walk, and leaving those roots is reported as "outside" before the outside path is touched. |
| bytes of a file a verdict depends on (`inspect`, `_read_json`) | as above, after `d20_resolve` | `_read_nofollow` and `_hash_nofollow`: O_NOFOLLOW and O_NONBLOCK, and `fstat` must show a regular file |
| exec'd files, for the copy check (B2-copy) | the in-jail exec paths in the TRACE (chosen by a child) | `_host_file`, through the launch's bind table only: a tool destination maps to its source, the real-claude destination to its source, and a path under a same-path root (`/usr`, `/etc`, the `/lib*` dirs, the project, the scratch) to a walk in which every lstat stays under or above one of those roots. A path that exists only inside the jail (a tmpfs) has no host file and is not touched. |
| identity of the real binary | the parent-PATH `claude` and the other files in its `versions` dir | each candidate through `d20_resolve`; `os.stat` of the resolved, non-native path; a sha256 only for a candidate whose size equals the exec'd file's size |
| the parent-PATH `claude` (import time) | operator PATH | each PATH entry and the `claude` in it through `d20_resolve` before any stat; a `claude` that resolves into a native dir is listed in `PARENT_PATH_NATIVE_BEFORE_CLAUDE` and never stat-ed (J23) |
| the `strace` and `lumen` binaries (import time) | operator PATH, `~/.local/bin` and the other lumen roots | `_which_safe`, not `shutil.which` (which stats the joined path first and follows a symlink into a native dir): each directory and each candidate through `d20_resolve`, a native-resolving one skipped, `isfile`/`X_OK` only on the resolved path (J24) |
| shims and the shim log | files the harness wrote into the scratch | through the scratch dir fd (a bind mount point inside the jail, so a child cannot rename it), O_NOFOLLOW at every step |
| evidence | the evidence dir | through the evidence dir fd; `lstat` of its path only to compare its identity |
| trace files | the trace root | read directly: the trace root is never bound into a jail |
| processes | `/proc/<pid>/stat`, `/proc/<pid>/exe` | `readlink` and a read of the `/proc/<pid>/exe` magic link (the running file; no host path is resolved). An exe path that names a native dir is never read. A kill goes only to a child of the harness's own strace whose exe basename is `bwrap` and whose pid is above 1; a process-group kill only to the strace pid's own group, above 1 (§11.4.263). |
| the inside-the-project test of a registered guard | a guard path named in a settings file | `Path.resolve()`, which follows symlinks, runs only after `is_native` (the walk above) judged the path non-native and `inspect` read it |
| the jail builder (`d20_jail.py`): bind sources, the structural argv check, the `bwrap` lookup (`D20_BWRAP` or PATH), the self-check needle paths, the scratch | harness inputs | `walk_no_native` (a component walk: a native-named component is never lstat-ed, a symlink whose `readlink` target names a native dir is refused, at most 40 links) replaces `os.path.realpath`, which lstats every component; `_which_no_native` replaces `shutil.which`; a needle is tested with `_lexists_no_native` (`test_d20_jail.py` round-2 sweep checks, killed mutants JM26..JM29) |

## State-transition table (I15)

The classification `d20_syscall_inventory.STATE_CLASSIFY`; the `transition` rows equal `d20_verifier.STATE` (I4).

| Call | Kind | How it is judged |
| --- | --- | --- |
| `chdir`, `fchdir` | transition | modelled: the cwd of the caller's fs object moves (an unknown base or outcome makes it unknown) |
| `fork`, `vfork` | transition | modelled: a copy of the cwd |
| `clone`, `clone3` | transition | modelled when every decoded flag is a process-creation flag or a safe namespace; `CLONE_FS` shares the fs object; undecoded flags BLIND everywhere; any other flag BLIND outside the launcher phase |
| `unshare` | transition | modelled when every decoded flag is in the unshare allowlist; `CLONE_FS`, `NEWNS`, `NEWUSER` split the fs object; undecoded BLIND everywhere; `NEWNS`, `NEWUSER` or an unknown flag BLIND outside the launcher phase |
| `setns` | transition | one decoded safe namespace: no effect on paths; anything else BLIND outside the launcher phase |
| `chroot`, `pivot_root`, `mount`, `umount`, `umount2`, `move_mount`, `mount_setattr`, `fsmount`, `open_tree`, `open_tree_attr`, `fsopen`, `fspick`, `fsconfig` | transition | BLIND when it may have taken effect outside the launcher phase |
| `statmount`, `listmount` | query | read mount information, change nothing |

Derivation: `fork`, `vfork`, `clone`, `chdir`, `fchdir`, `chroot`, `pivot_root`, `umount`, `umount2` are DECLARED (their
prototypes carry no flags parameter and no mount-API object, and `mount.h` does not document them); every other row is
found by the mechanical rule. A new kernel that adds a mount-API call documented in `mount.h`, or a prototype with a
flags parameter, appears as an unclassified candidate and fails I4 until it is classified.

## Residuals (stated, not claimed closed)

| # | Residual | Why it stays | Bound |
| --- | --- | --- | --- |
| R1 | the verifier is lexical over exec path strings: an exec through a symlink in an allowlisted dir is judged by the link name (case E7); `ld.so <file>` is an exec of the loader (E8); a copy of the real stand-in made during the run and run from the scratch is judged by its path (E9) | a trace records the path string the syscall received | closed by the jail (M1, M5: the target does not exist inside it) and, for copies, by the harness copy check (B2-copy); E7, E8 and E9 are documented test cases |
| R2 | a copy of the real binary deleted or rewritten in place before the harness hashes it (C1 leg only) | the copy check hashes the exec'd file after the run | a deleted copy is "not identified" and BLIND (I3); a copy rewritten in place with other bytes is not recognised. Only C1 mounts the real binary, and C1 runs only `--version` and its control flag. |
| R3 | the default evidence dir (`docs/qa/claude_live/<UTC>`) is inside the project, which is read-write for C8 | C8 runs the project's own suites | renaming or replacing the dir is detected (I5); a file changed inside it is detectable from the sha256 in `index.json`, but nothing re-hashes the records automatically (`summarize_matrix_run.py` does not: owed). Setting `CC_EVID_DIR` outside the project removes the residual. |
| R4 | a pid read from `/proc` can be reused before `readlink` or the kill | the harness does not use pidfds | the kill is limited to a child of the harness's own strace whose exe was `bwrap` when listed |
| R5 | `_descendants` skips a process whose `/proc/<pid>/exe` cannot be read | `readlink` errors are skipped | UNCONFIRMED whether that happens for a jailed process; the list is a report, not a gate |
| R6 | M8 stays open | the jail keeps the host network namespace | operator decision OD-7 (`unshare_net=True`) |
| R7 | reads through an fd inherited from outside the jail are not seen | strace sees the read, the verifier judges execs and path syscalls | the launch closes every fd except the seccomp fd |
| R8 | `--new-session` is checked by the session id only | this host has `legacy_tiocsti` = 0 (measured 2026-12-08), so the kernel refuses TIOCSTI anyway and a real injection test cannot tell | UNCONFIRMED on a host with `legacy_tiocsti` = 1 |
| R9 | `CLAUDE3` (upper case) and other case variants are not D20 names | alias names are case-sensitive and the launchers are lower case | a case variant does not run a native launcher on a case-sensitive file system; UNCONFIRMED on a case-insensitive one |
| R10 | the verifier finds a native dir by NAME: one reached under another name (a symlink or rename made outside the trace, a bind mount) is not seen | the verifier reads only the trace, never the host file system | closed by the jail (M1: the dirs are not mounted; I8: the bind list is checked statically for every jail, and the mount table is read once per run, in the preflight self-check jail only, never in a case jail) |
| R11 | `..` is normalised lexically: a symlinked component followed by `..` can name a different dir than the kernel's walk | the verifier does not resolve symlinks it cannot see | the rule judges both the raw join and its normalisation, for exec too since round 4 (F-B; before it, exec was judged only after normalisation); closed by the jail (M1) |
| R12 | the path-valued keys of `fsconfig` are not resolved (round 4: it is in `INDIRECT`, so a successful `fsconfig` with `FSCONFIG_SET_PATH`, `SET_PATH_EMPTY` or `SET_STRING` is BLIND) | a new mount needs capabilities the jail drops | M10: CapEff 0 and no nested user namespace, so the mount fails |
| R13 | the live run L8 covers 15 of the `PATH_ARGS` syscalls and L9 four of the socket calls; the rest are covered by fixture traces only | a live probe of every syscall needs a program per syscall | the resolver is one table-driven function; the fixtures cover every argument position class, and I3 measures where strace prints each argument |
| R14 | indirect carriers are not resolved: a `bpf` object pathname, a `perf_event_open` uprobe or kprobe path, `fsconfig` values, io_uring submissions | strace does not decode the path inside the structure or the ring | a SUCCESSFUL call is BLIND unless the decoded form shows no path (bpf without `pathname=`, a builtin perf type, an fsconfig command without a path or string); io_uring is denied by seccomp in every jail (M9) |
| R15 | a walk the KERNEL derives from file content prints no syscall of its own: a shebang interpreter, the ELF `PT_INTERP` loader, a `binfmt_misc` handler | the verifier reads the trace, never the exec'd file | closed by the jail (M1, M5): the target does not exist inside it |
| R16 | `name` and `data` arguments are not judged as paths: key names (`add_key`, `request_key`), module images and names, host and domain names, POSIX mqueue names, `memfd_create` names, xattr names, `ioctl` and `read`/`write` buffers, `mount`'s type and data | they name nothing in the file system, or carry bytes, not a name | no native dir is reached through them; `mount` needs capabilities the jail drops (M10) |
| R17 | a syscall strace cannot name (printed `syscall_0x...`, for example a number newer than strace's tables) is not judged by its arguments | strace prints only the raw number | BLIND (the name is not in the verifier's tables); I1 excludes such names from the compared set |
| R18 | the inventory is measured for x86_64 and i386 on one kernel (7.0.0-44-generic) and one strace (6.19) | a new kernel or strace can add a syscall or change a printed position | the I1, I2 and I3 tests re-measure on every run and FAIL on any difference; another architecture is not covered (`InventoryBlind`) |
| R19 | the per-call tier of the `--setenv` rule (names outside the harness allowlist) is a DENYLIST over an enumerated hook class and a credential pattern, not an allowlist | a strict allowlist refused the shipped MCP servers' declared env names (`SWQ_DB`, `MEDIA_VALIDATOR_EVIDENCE_DIR`) and the self-test's indirection variables (measured: P6 and P6c FAILed) | a hook outside the enumerated class could pass; the values still cannot name a native dir, and the jail (M1) hides the native dirs whatever a loader is told |
| R20 | the launcher phase trusts the launcher binary (bwrap) and the processes it cloned before their first exec: their decoded state transitions are not judged | the launcher builds the jail with exactly these calls | the launcher is the real bwrap by dev+ino (I8); undecoded flags are BLIND even there; native names, the exec allowlist and indirect carriers are judged there too |
| R21 | the mount-API lower bound reads the uapi `mount.h` comments and three prototype types: a mount call the header neither documents nor types would be missed | the kernel has no machine-readable class of mount syscalls | control needles (`mount`, `open_tree`, `fsopen`, `move_mount` present; `execve`, `openat`, `getpid` absent) make a changed header BLIND, not empty; a new kernel is re-measured (R18) |
| R22 | the C8 budget cap (86400 s) is a policy value, not a measurement | a day is far above the measured need (~417 s bare, >900 s under strace) | a suite past the cap is BLIND, never PASS |


## Roster names (the multitrack roster module)

`mt_roster_is_d20_name` trims blanks around a name (space, tab, CR, LF) and treats any name containing `/` as D20 (fail
closed), so `' claude3'`, `'claude3<CR>'` and `'./claude3'` are all dropped without the opt-in. The balancer's
operable-set source checks the name part of every route against the roster parser's name grammar (`[A-Za-z0-9._-]+`)
and rejects a `/` in it even with the opt-in (round-2 F5; `test_multitrack_balance_roster.sh` B14..B25,
`test_multitrack_roster_module.sh` MR1..MR4).
