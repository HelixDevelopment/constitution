# D20 jail and exec verifier (companion doc, §11.4.18)

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T23:05:10Z |

Files: `scripts/testing/d20_jail.py`, `scripts/testing/d20_verifier.py`, `scripts/testing/live_claude_matrix.py`,
`scripts/testing/summarize_matrix_run.py`, `scripts/multitrack/lib/roster.sh`.

Purpose: operator decision D20 (2026-12-03) forbids touching or running the native `claude1..claude5` aliases.
The matrix harness enforces it structurally: every child runs in a bubblewrap jail (`--clearenv`, `--unshare-pid`, an
allowlist of mounts; the native dirs and the real binary do not exist inside it), under `strace -ff`; the verifier reads
the kernel trace and raises a breach for any exec outside the allowlist or a real-claude run beyond `--version`.
Threat boundary, with the bind table, the host-access table and the residuals: `docs/qa/claude_live/THREAT_BOUNDARY.md`.

## How a run is measured

- strace runs OUTSIDE the jail and starts bwrap (`strace -ff --kill-on-exit -o <trace root>/t -- bwrap ...`). The trace
  root is a `cct.` temp dir that is never bound into a jail, so a child cannot delete or edit its own trace.
- The verifier is BLIND (never a pass) when: the trace holds no file; any traced process, the first one included, has no
  trace file or a trace file has no exit record; the root process does not start with the launcher exec; no exec
  succeeded beyond the launcher; or, with the real binary bound (C1), an exec under the scratch or the project cannot be
  identified through the bind table. Round 3 adds: a reused pid (strace runs with `-A`, so the file is appended, never
  truncated) or events after an exit record; a traced syscall that is not in the path table; an unparsable or unpaired
  `<unfinished ...>` / `<... resumed>` record; a successful call whose path argument cannot be resolved.
- Every path argument of every traced syscall is resolved before it is judged (round 3, N1): a relative path against
  the tracked cwd, a dirfd path against its `-y` decoration, a symlink target against the link's dir. The child's start
  directory is the `--chdir` value of its own jail argv, fixed at launch, never re-resolved on the host after the run.
- Round 4 (structural, F-A..F-H): the trace set is DERIVED from the running kernel by
  `scripts/testing/d20_syscall_inventory.py` (kernel syscall tables and prototypes, plus a live seccomp ENOSYS probe
  of every syscall number under strace), and `test_d20_verifier.py` I1..I3 FAIL when the verifier's tables, the live
  trace set and the inventory differ in either direction. The AF_UNIX socket calls (`bind`, `connect`, `sendto`,
  `sendmsg`, `sendmmsg`) are traced and their `sun_path` judged. ONE native-name rule applies to every traced call,
  `execve` and `execveat` included, on the raw join, its normalisation and every `-y` decoration; an unknown outcome
  (`= ?`) with a native or unresolvable name is BLIND; a child shares its parent's cwd only on `CLONE_FS`.
  Indirect carriers (`bpf`, `perf_event_open`, `fsconfig`, io_uring) are BLIND on success unless the decoded form shows
  no path. Inventory report: `python3 -I scripts/testing/d20_syscall_inventory.py report`.
- A verifier that fails (any exception) makes that command BLIND, never an untyped crash; any other exception during the
  run writes `index.json` with `aborted=internal_error` and exits 2. A BLIND trace is kept and named in
  `kept_trace_root` (round 3, N2/N6).
- Exec paths are judged lexically (cases E7: a symlink in an allowed dir is judged by its name; E8: `ld.so <file>` is
  an exec of the loader; E9: a copy made during the run is judged by its path). The jail closes those: the targets do
  not exist inside it, and copies of the real binary are caught by the harness copy check (B2-copy).
- The harness never stats or opens a path a child chose: exec paths from the trace are mapped through the bind table,
  files are read through fds with O_NOFOLLOW, and the evidence dir is written through its fd. Nor does it follow a
  symlink into a native dir while looking something up: the parent-PATH `claude`, `strace` and `lumen` are found with
  `_which_safe` (each candidate resolved by `d20_resolve` before it is stat-ed), and the jail builder resolves bind
  sources, the `bwrap` binary and the self-check needles with `walk_no_native` (the symlink judged from `readlink`), never
  `os.path.realpath` or `shutil.which`, which lstat or stat the path first. On a breach the trace,
  the full verifier JSON and a hashed record are saved before the run halts.
- Every jail has a seccomp filter that makes `io_uring_setup`, `io_uring_enter` and `io_uring_register` fail with EPERM
  (io_uring file operations are not syscalls, so strace would not see them), for the machine's native arch and its
  32-bit compat arch (x86_64 and aarch64; the x32 bit masked). `jail_selfcheck` probes it inside the jail through the
  native syscall and through `int 0x80` (the host `int 0x80` probe is the positive control; a host without the ia32 entry
  is recorded as `io_uring_ia32_skip`), reads `/proc/self/mountinfo` inside the jail (no native-named mount, no mount
  point equal to the home or an ancestor, the `/usr` control found; a table without the control is BLIND). The mount
  table is read only in this preflight self-check jail, once per run; case jails are checked statically by
  `check_argv` (round 4, F-E),
  together with the hardening flags (a nested user namespace refused, NoNewPrivs 1, CapEff 0, session id 1) and a
  needle file with a made-up random name that it creates under the real home and that must be invisible inside the
  jail; `test_d20_jail.py` runs the host-side positive control (io_uring allowed outside the jail).
- `check_argv` is a whole-argv allowlist (round 3, N3): every option the builder may emit has a fixed arity; every
  bind before `--clearenv` must be the scratch, the project, a declared tool bind or (C1) the real claude; after it only
  `--setenv` and one final `--chdir` inside the project or the scratch. The launcher is the real bwrap by dev+ino, never
  by a name ending in `bwrap` (N8). A `--setenv` name must be on `SETENV_ALLOW_EXACT`, start with a
  `SETENV_ALLOW_PREFIX`, or be a plain identifier outside the loader/interpreter hook class and not credential-shaped
  (a per-call extra, such as an MCP server's declared env); `HOME` and `TMPDIR` must point inside the scratch (round
  4, F-D; the per-call tier is a denylist, residual R19).
- Tool binds are single files, read-only, at `/opt/d20-tools/<name>`, never their directory. A bind source that names
  a native dir, does not resolve, or is too broad (`/`, an ancestor of the home, a dir with a native-named entry) is
  refused.

## Run (host self-tests, fake binaries only, no model call)

Use a synthetic `CLAUDE_CONFIG_DIR` (the runners refuse or ignore a native-classed value):

    export CLAUDE_CONFIG_DIR=/nonexistent/synthetic/.claude-prov-review
    python3 -I -B scripts/testing/test_d20_verifier.py
    python3 -I -B scripts/testing/test_d20_jail.py
    python3 -I -B scripts/testing/test_live_claude_matrix_jail.py      # J1..J29
    bash scripts/multitrack/test_multitrack_roster_d20_mutations.sh    # reviewer roster mutants RX17, RX18
    python3 -I -B scripts/testing/test_live_claude_matrix.py
    python3 -I -B scripts/testing/test_live_claude_matrix_mutations.py --selftest   # the runner's own F9 rules only
    python3 -I -B scripts/testing/test_live_claude_matrix_mutations.py   # paired mutants; about 55 minutes
    python3 -I -B scripts/testing/summarize_matrix_run.py [--mutations-output FILE]  # the numbers to quote

The mutation runner (round-2 F9): every mutant runs under the fixed synthetic value `MUTANT_AMBIENT`, never the value of
the calling process; the runner refuses to start (exit 2, `REFUSED (F9)`) when the calling `CLAUDE_CONFIG_DIR` is
native-classed (`.claude`, `.claude1..5`, `.claude-claude1..5`, also through a symlink); its self-test runs first on
every run, and a mutant is reported KILLED only by an assertion line (a crash is `KILLED-BY-CRASH`).

Jail-wiring cases added in round 2: J17 (a copy run from the jail's `/tmp` tmpfs is B1), J18 (an exec through a project
symlink to a host path outside the binds is never stat-ed by the harness), J19 (a breach with no evidence dir keeps its
trace), J20 (an evidence dir replaced during the run: exit 2, `evidence_dir_moved`, files only in the original dir), J21
(an unidentified exec in C1 is BLIND), J22 (a trace in which bwrap could not exec the child is BLIND), J23 (a parent-PATH
`claude` that is a symlink into a native dir is never stat-ed and is listed as native), J24 (a `strace` or `lumen` on PATH
that is a symlink into a native dir is never stat-ed).

Layer isolation: where two layers refuse the same thing (the harness guard and the jail builder), each test asserts the
layer it names by the refusal's reason (§11.4.201(5)): P5 requires the guard's `cwd` channel; the jail's native tool
destination check requires the word `native` in the refusal; J1 requires the no-jail check's own message ("returned no
jail"), and J1c gives that check a case only it can see (an argv that passes the structural check but is not started by
bwrap); the HOME containment has one case per layer (a HOME outside the scratch is refused by the builder's own check
by name, a HOME equal to the scratch only that check sees, and `_plain_dir` is called directly with an absolute outside
path and with a `..` path). Without that, a mutant that removes one layer survives because the other layer still refuses
(author mutants D-cwd and HM2, reviewer mutants RX10 and RX13).

Exit codes of `live_claude_matrix.py`: 0 clean, 1 a FAIL, 2 BLIND or preflight failure, 3 D20 breach (run halted).
Running the real matrix runs `claude --version` (C1) and needs the conductor or operator (OD-4); it is not part of the
self-tests. C2..C4 stay SKIP(needs_operator_approval) until OD-1/OD-2 are decided.

## Roster names (round-2 F5)

`mt_roster_is_d20_name` trims blanks around a name and treats a name containing `/` as D20 (fail closed). The balancer
checks the name part of every operable route against `[A-Za-z0-9._-]+` and rejects a `/` in it even with
`MT_ALLOW_NATIVE_CLAUDE_ALIASES=1`. Tests: `scripts/multitrack/test_multitrack_roster_module.sh`,
`scripts/multitrack/test_multitrack_balance_roster.sh`.

Honest boundary: no `--unshare-net` (OD-7); reads through fds inherited from outside the jail are not seen; the
remaining residuals are listed in the threat boundary.

Jail-wiring cases added in round 3: J25 (a C8 child that makes a native-named project dir is a B3 breach, exit 3, with
the index written), J26 (a verifier exception is BLIND with exit 2 and the trace kept; any other exception is
`aborted=internal_error`, exit 2), J27 (a BLIND trace is kept), J28 (a launcher named `bwrap` that is not the real bwrap
is refused before anything runs).

Jail-wiring case added in round 4: J29 (the verifier's start directory is the jail's `--chdir`, a scratch subdir, never
the project; kills the reviewer mutant RY26).

Revision 4 (2026-12-08): round-4 structural fixes F-A..F-I (the derived trace set and its inventory tests, socket
paths, one native-name rule including exec, `= ?` BLIND, `CLONE_FS` only, the `--setenv` allowlist, the mount-table
wording, J29, the reviewer mutants RY10, RY12, RY14, RY15, RY21, RY23 and RY26 adopted as committed rows).

Revision 3 (2026-12-08): round-3 structural fixes N1..N8 (path resolution of every syscall argument, typed verifier
errors, the whole-argv allowlist and the mount-table scan, the per-arch seccomp test and the `int 0x80` probe, `-A`,
launcher identity, the reviewer mutants adopted as committed rows).

Revision 2 (2026-12-08): round-2 fixes F1..F11 (measurement section, run commands with `-I -B`, mutation-runner rules,
J17..J24, the class sweep of host-side lookups, layer isolation, roster names).
