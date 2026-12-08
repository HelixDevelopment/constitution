# Claude live matrix: D20 threat boundary

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-08 |
| Status | fixed for the structural re-fix item (§11.4.276(E)); changed only by a recorded operator decision (§11.4.66) |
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

A new finding must be placed in a row M1 to M8, or a new row is added with its own jail property.
