# Fixture containment: channel classes, decision points, tests and mutants (reviews S1 to ds_s8)

**Revision:** 8
**Last modified:** 2026-12-19T12:00:00Z

The bold pair above is read by `cm_doc_revision_header_present`; the table below is the §11.4.61 form; both carry the same values.

| Field | Value |
| --- | --- |
| **Revision** | 8 |
| **Last modified** | 2026-12-19T12:00:00Z |
| **Scope** | `scripts/lib/fixture_contain.sh`, `scripts/lib/fixture_launch.py`, `scripts/gates/cm_full_suite_manifest_complete_mutation_test.sh`, `tests/test_fixture_containment.sh`, `tests/test_fixture_containment_channels.sh` and `tests/test_fixture_launch_filter.sh` (review rounds S2 and S3, findings S2-1 to S2-11 and S3-1 to S3-10) |
| **Status** | active |

Why this exists: review S1 ran git into the caller with spellings the lexical checks did not list, so the protection became a
bubblewrap sandbox. Review S2 then found that the sandbox itself (`--ro-bind / /`, the host `/run` and the caller's
open file descriptors reachable) let 11 of 20 new mutants change the caller. Listing more spellings does not converge, so this
round enumerates the escape CLASS by property and builds the sandbox from an empty root with the minimum binds.

## Channel classes (by property, not by spelling)

This table lists the channels the helper and the launcher CLOSE (a closed list; the next section lists what they do NOT cover).
It is not a claim that no other channel exists. Each row says how it is closed and which test proves it.

| Class | Property | How it is closed | Proof |
| --- | --- | --- | --- |
| Unix sockets | host `/run` and `/tmp` hold the D-Bus and systemd user manager sockets; a connect lets the host run a command as the user | root is empty; `--tmpfs /run` and `--tmpfs /tmp`; `--clearenv` removes `DBUS_*`, `XDG_*`; the probe tries to CONNECT to the well-known sockets and requires failure | probe leg; mutants `S2_*` (bus ones are `changes_if_bus`); helper mutant "host /run mounted" |
| Inherited fds | an open directory or writable file fd of the caller, or stdin reopened through `/proc/self/fd` | the helper closes every fd above 2, stdin is `/dev/null`, stdout and stderr go through a pipe; the probe lists `/proc/self/fd` | `FD7_*`, `FD8_*`, `FD9_*`, `STDIN_*` mutants; helper mutant "fds not closed" |
| Environment | `GIT_*`, `BASH_ENV`, `ENV`, `LD_*`, `HOME`, `TMPDIR`, bus and agent variables | bubblewrap itself is exec'd with a minimal environment (round 5), then `--clearenv` plus an explicit minimal set; the pass-through list is host-side only and refuses the names above | helper mutant "no clearenv"; probe checks bus and agent variables |
| `/proc` | `/proc/<pid>/root`, `/proc/<pid>/cwd` of host processes | `--unshare-all` includes a new pid namespace, `--proc /proc` mounts the sandbox's own | whole-SUT leg; `S2_*` mutants |
| Terminal | TIOCSTI or writes to the controlling tty | `--new-session` (no controlling terminal), no tty fd | pty legs: real versus without `--new-session` (only `/dev/tty` reachability is tested, not an injected keystroke); channels: the pty leg and the mutant `hd_no_new_session` |
| Signals | killing or signalling host processes | new pid namespace, `--die-with-parent`, `--cap-drop ALL` | process-leak scan; pid namespace in the probe |
| Lifetime | a sandbox process that outlives a helper killed with SIGKILL | `--die-with-parent` | channels: SIGKILL of the helper this test started, no sandbox process within 5 s (control: processes alive before the kill); mutant `hd_no_die_with_parent` leaves them (review ds_s7 F7-2) |
| Process count | a fork bomb exhausts the host user's pids budget | `/usr/bin/prlimit --nproc=1024` as the sandbox's first step (inside the user namespace, so it counts only the sandbox) | the probe reads the limit; channels: the fork leg stops at EAGAIN below 1024; mutants `hd_nproc_unset`, `hd_nproc_huge` (ds_s7 F7-3) |
| Mounts and namespaces | a writable bind of the caller, a remount, a new mount | the probe checks the WHOLE mount table against an explicit allowlist (ds_s8 F8-1): `/` (tmpfs, read-only), `/usr`, `/etc`, merged-/usr directories and the caller's ROBIND entries (read-only), `/proc`, `/dev` (read-only), the six `--dev` nodes and `/dev/pts`, `/tmp` `/run` `/dev/shm` (size-capped tmpfs) and the scratch dir (one writable mount, file system not ramfs or hugetlbfs, a tmpfs only up to 1 GiB, and its device and inode equal the directory the helper created, which is not the caller's tree or `.git`); no mount point appears twice and none lies strictly below the scratch dir; `--cap-drop ALL` | probe legs, spoof legs, helper mutants `hd_tmpfs_under_t`, `hd_sized_tmpfs_under_t`, `hd_caller_under_t`, `hd_caller_ro_under_t`, `hd_caller_over_t`, `hd_tmpfs_over_t`, `hd_tmpfs_over_run`, "extra rw bind of caller" |
| Delayed effects | a background process that writes after the script exits | the process cannot reach the caller at all; the test snapshots again after a pause (75 s for the `LATE_` labels) | `LATE_S2_*`, `LATE_S3_24_*` |
| The helper itself | trap quoting (S2-3), cleanup failure (S2-5), PATH-shadowed `bwrap` (S2-4), relative `--gate` (S2-9), missing `bwrap` (S2-8) | `EXIT` trap with quoted `${t:?}`, non-zero exit when cleanup fails, absolute `/usr/bin/bwrap`, the gate path resolved against the caller's cwd, exit 77 `topology_unsupported` | helper legs in `tests/test_fixture_containment.sh` |

## Revision 3 (round 4, structural): channels added, probe checks, and the KNOWN-UNCOVERED list

Rounds S1, S2 and S3 each found a channel of the same class: a facility that a user-namespace sandbox does not isolate because the
kernel object is shared with the host (a mount is not the only such object). Round 4 therefore works from the class, with a launcher
(`scripts/lib/fixture_launch.py`) that runs before bubblewrap: it closes inherited descriptors, joins a new session keyring, sets
`RLIMIT_CORE` to exactly (1, 1) and loads a seccomp DENYLIST into bubblewrap (`--seccomp`).

| Channel (closed list) | Closed by | Probe check (in the sandbox) | Test |
| --- | --- | --- | --- |
| Kernel keyring shared with the host (S3-1): `add_key`, `request_key` (runs a host usermode helper), `keyctl` | seccomp EPERM + a new session keyring (`HELIX_FIXTURE_SESSKEY`) | `keyctl`, `add_key`, `request_key` answer EPERM | channels test: control, probe `keyring`, mutants `ln_keyctl_allowed`, `ln_add_key_allowed`, `ln_request_key_allowed`, `ln_keyring_not_joined`, `ln_sesskey_cleared` |
| perf, bpf, userfaultfd, io_uring, kcmp, lookup_dcookie | seccomp EPERM | not probed individually (filter unit test) | `test_fixture_launch_filter.sh` |
| ptrace, process_vm_*, process_madvise, pidfd_getfd | seccomp EPERM (defence in depth: the pid namespace hides host processes) | not probed individually | filter unit test |
| open_by_handle_at, name_to_handle_at | seccomp EPERM | not probed individually | filter unit test |
| fanotify, inotify (per-user kernel quota) | seccomp EPERM | `inotify_init1` answers EPERM | mutant `ln_inotify_allowed` |
| unshare, setns, mount family, chroot, pivot_root; reboot, modules, swap, accounting, clocks, host names | seccomp EPERM + `--disable-userns` + `--cap-drop ALL` | nested `clone(CLONE_NEWUSER)` fails | mutant `hd_userns_allowed`; filter unit test |
| Socket families other than AF_UNIX (since revision 5; AF_INET and AF_INET6 are denied too) (netlink, packet, vsock, alg ...) | seccomp EPERM on the low 32 bits of the family | `socket` of AF_NETLINK, AF_VSOCK, AF_PACKET answers EPERM | mutants `ln_netlink_allowed`, `ln_vsock_allowed` |
| Terminal injection (S3-3): TIOCSTI, TIOCLINUX, TIOCCONS; OSC/DSR/clipboard sequences in the output | seccomp EPERM on the ioctls; `--new-session`; the output passes `tr -c '\t\n\040-\176' '?'` | `ioctl(TIOCSTI)` answers EPERM | mutants `ln_tiocsti_allowed`, `hd_output_unfiltered`; probe `tty_out` |
| Core dump usermode helper (S3-6, apport) | `RLIMIT_CORE` (1, 1): the kernel starts no pipe core helper | `RLIMIT_CORE` is exactly (1, 1) | mutant `ln_core_limit_unset`; probe `crash` (apport log checked only where readable: UNCONFIRMED otherwise) |
| Host namespaces (S3-2): net, pid, ipc, uts, cgroup, mnt, user | `--unshare-all --unshare-user` | each namespace inode differs from the host's (`HELIX_FIXTURE_HOSTNS`); pid 1 is `bwrap` | mutants `hm1_share_net`, `hm5_no_pidns`, `hd_no_ipcns`, `hd_no_utsns`, `hd_no_cgroupns`, `hd_hostns_unnamed` |
| `/dev` and `/proc` (S3-2) | `--dev /dev`, `--proc /proc` | exact mount set: `/proc` procfs with nothing below it; `/dev` tmpfs, `/dev/pts`, six device nodes with the matching `st_rdev`; every other mount read-only and in the expected set | mutants `hm2_dev_bind`, `hm3_caller_under_dev`, `hd_host_proc`, `hd_sys_ro_bind`, `hd_tmp_host`, `hd_etc_rw` |
| `HELIX_FIXTURE_ROBIND` sockets, fifos, devices (S3-5) | the helper refuses them (exit 2) | the mount set above | channels test, `rb_*` legs |
| stdin | `</dev/null` | bash-side check before the probe | mutant `hd_stdin_file`; probe `stdin_append` |

Equivalent mutant (documented, not a survivor): removing `--cap-drop ALL` changes nothing observable, because with `--unshare-user`
bubblewrap already leaves the sandbox without capabilities; the flag is defence in depth.

## Revision 4 (round 5, review ds_s4): environment, socket policy, probes fixture, ROBIND scan, retry path

Findings F4-1 to F4-13 of `ds_s4`. Structural principle applied: every set is a WHITELIST (environment names, socket family, type and
protocol, closed descriptors, scanned directories); a denylist remains only for the syscall classes, and that is listed below.

| Finding | Change | Test that proves it |
| --- | --- | --- |
| F4-1 `/proc/1/environ` held the caller's whole environment | the launcher exec's bubblewrap with `os.execve` and the fixed `MINENV` (PATH, LC_ALL); the probe reads every `/proc/*/environ` and refuses any name outside the explicit set, and refuses when pid 1 cannot be read | channels: probe `environ` (a canary exported by the caller must not be in any process's environment, control needle: the sandbox's own marker is found); mutants `ln_environ_inherited`, `ln_environ_extra_name`; `--clearenv` is now an equivalent mutant (defence in depth) |
| F4-2 the probes fixture had no guard and held `kill -KILL -1` | the fixture refuses (exit 97) unless `HELIX_FIXTURE_CONTAINED=1` and pid 1 is bwrap, ends on a failed probe, and the `signals` mode signals only pids it enumerated (greater than 1, not itself) | channels: the fixture run directly refuses and runs nothing; a grep asserts no `kill` of pid -1 or 0 |
| F4-3, F4-5 an unknown socket protocol or type runs the host's modprobe; AF_CAN mutant survived | the socket policy is a whitelist turned into deny rules by `complement_rules` (family, then protocol, then type, then type-protocol pairs); `socketpair` has the same rules | filter test: the rule set is a pure data model checked against an independent spec on 3.6 million grid points (families 0..255 and large, types 0..40, protocols 0..299 and large, stray high bits) and 9 property-derived mutants (AF_CAN, AF_NETLINK, SCTP protocol, RAW type, each rule group dropped, high family bits); channels: probe checks protocol 253 and type 100 are EPERM, mutants `ln_unknown_proto_allowed`, `ln_unknown_type_allowed` | (Superseded in revision 5: socket, socketpair, setsockopt, getsockopt and ioctl are default-deny argument policies; see the Revision 5 section.)
| F4-4 a socket below an unlistable directory passed the ROBIND scan | `find` status and stderr are checked (any error refuses), `/usr/bin/find` is used, the vetted resolved path is what is bound | channels: `rb_hidden` (0111 subdirectory, refused) and the mutant that ignores the scan status (accepted again) |
| F4-13 the retry path of the containment suite could not work | every attempt starts from a fresh case directory under the test's scratch dir | containment suite: two self-tests (the same label twice; a forced timeout whose retry succeeds) |
| F4-8 descriptors from 4096 up reached the sandbox | `close_fds` closes up to the soft `RLIMIT_NOFILE`, then whatever `/proc/self/fd` lists | channels: the leg leaks fd 5000; mutants `ln_fd_leak`, `ln_fd_above_4096` |
| F4-12 no size on the tmpfs mounts | `/tmp` 256 MiB, `/run` 64 MiB, and since ds_s7 F7-1 `/dev/shm` 32 MiB with `/dev` itself read-only | the probe reads the size of every writable tmpfs with `statvfs` and refuses a writable tmpfs that is not in its table; channels: mutants `hd_tmp_nosize`, `hd_run_nosize`, `hd_shm_nosize`, `hd_tmp_size_huge`, `hd_run_size_huge`, `hd_shm_size_huge`, `hd_dev_rw`, `hd_shm_absent`, `hd_extra_tmpfs_nosize`, `hd_extra_tmpfs_sized`, and an effect leg that writes to `/dev/shm` and `/run` until ENOSPC |

The earlier uncontained run of round 3 is restated here (F4-2): besides the `/dev/shm` marker it also ran the `keyring` mode, so two keys
reached the operator's session keyring and a `request_key` debug upcall was made. The keys are `ds_s3_marker_t1` (serial 512937375) and
`debug:ds_s3_upcall_t1` (serial 20447668); they were NOT removed by this work, because they are the operator's keyring; remove them with
`keyctl unlink 512937375 @s; keyctl unlink 20447668 @s`.

Not done, and why (honest): F4-6 (probe mutant PM-1: the socket-path, `/proc/net` and SysV checks are probably redundant with the namespace
and mount checks; UNCONFIRMED, left as defence in depth, not claimed as tested); F4-7 (`/proc/keys` still lists the host keyrings:
visible, not usable; it is in KNOWN-UNCOVERED, not masked); F4-10 (the round-4 `FC_LEARN` paragraph has no committed log and is
UNCONFIRMED; the per-row reason sentence is the existing one); the hardcoded `/usr/bin/bash` (F4-12) remains.

## Revision 7 (review ds_s7, round 3 of the fresh budget)

Mutants by property over the helper's argument line (round 3 sweep): every token of the `base` array and the `prlimit` wrapper was removed or changed one at a time and run through the probe alone. Probe-only survivors were then checked against the other legs: `--die-with-parent` (lifetime leg), `--new-session` (terminal leg), cwd, HOME, TMPDIR, PATH, caller, mounts, pass-list, hostname and the `/etc` bind (the new environment leg, nine mutants, all observed). Documented equivalents: `--cap-drop ALL` (the user namespace already leaves no capabilities), `--clearenv` (bubblewrap is started with the minimal environment), and a SMALLER `--size` for `/tmp` (stricter, not weaker). The full channels suite ends at passed=163 failed=0 under the host-side watcher (modules_bin_opens=0, modprobe_procs=0).


* **F7-1 (important).** `--dev /dev` makes `/dev` an UNSIZED tmpfs (half of RAM, 15487 MiB here) and `/dev/shm` is a directory in it. Enumerated by property: the writable tmpfs mounts of the
  sandbox, read from `/proc/self/mountinfo` inside a contained probe, are `/tmp`, `/run` and `/dev` (and `/` is a tmpfs remounted read-only). Now `/dev/shm` is its own 32 MiB tmpfs, `/dev` is
  remounted read-only, and the probe holds ONE table (`TMPFS_CAPS`): every mount in the table must be a writable tmpfs of at most its cap (`statvfs`), no other writable mount may exist, and creating a file
  in `/dev` must fail. tmpfs pages are in no process's RSS and are charged to the caller's memory cgroup, so the OOM killer cannot choose the writer and the cap is the only protection;
  `RLIMIT_AS` does not count tmpfs and `RLIMIT_FSIZE` bounds one file, so neither helps; a per-sandbox memory cgroup needs a delegated cgroup (UNCONFIRMED here). Mutants per mount: see the F4-12 row.
* **F7-2 (important).** `--die-with-parent` had no test (mutant H06 survived). Now: SIGKILL of the helper the test started, then no sandbox process within 5 s; control needle: the scan sees the processes before the kill;
  mutant `hd_no_die_with_parent` leaves them. Every other lifecycle claim of the helper header has a test and a mutant (see the Terminal, Signals, Lifetime and Process count rows).
* **F7-3.** RLIMIT_NPROC inside the sandbox works (the sandbox has its own ucount level); the cap is 1024 via `/usr/bin/prlimit`. The host's `pids.max` is still shared with the caller's shell.
* **F7-4.** `CLOSED_SHARED` gained rows for the time namespace, `locked_vm`, `locked_shm`, keyring watch queues and the process count; the false "clone is denied" text is corrected (plain `clone` is allowed; a nested
  user namespace fails: `clone3` ENOSPC / EPERM, measured). MEASURED inside the sandbox: `mlock` EPERM, `clone3(CLONE_NEWTIME)` EPERM, `unshare(CLONE_NEWTIME)` EPERM. The filter test checks that every accounting
  member named in a literal list is in `CLOSED_SHARED` or `KNOWN_UNCOVERED`. `nr_watches` and `locked_shm` are closed by reading only (UNCONFIRMED by experiment).
* **F7-5, F7-6, F7-7.** Guide revision 20; the model check covers `fcntl` commands with bits 16..31 set (mutant N06 killed); `dump` prints `CLOSED_SHARED`; the `child-test` docstring and this document are corrected.
* **F7-8.** The placeholder `CON-PENDING-FIXTURE-DATA-SAFETY` is kept; no id is minted here (an item is filed by the conductor).

### KNOWN-UNCOVERED (closed list; the seccomp filter is a denylist, so anything not named above is allowed)

* Calls and facilities not named in a class of `fixture_launch.py` (a new kernel interface is allowed until named).
* Per-user kernel quotas and limits (open files, anonymous memory, pipe buffers, in-flight descriptors, epoll watches; the process count is capped at 1024 inside the sandbox but the host pids budget is shared): a sandboxed process can exhaust the user's share.
* CPU, memory, disk and network use inside what the sandbox allows; reads of `/usr`, `/etc` and the files bound in.
* `/proc` and `/sys` knobs that are readable (information disclosure); writable knobs are refused only because the sandbox is not root. `/proc/keys` and `/proc/key-users` list the host's keyrings (visible, not usable: `keyctl` is denied).
* A socket created later inside a `HELIX_FIXTURE_ROBIND` directory (the vetting is a one-time scan of live content).
* The authoritative list is `KNOWN_UNCOVERED` in `scripts/lib/fixture_launch.py` (printed by `dump`); this one repeats it and the `fixture_contain.sh` header points to it.
* A host usermode helper triggered by an event this test does not raise; apport is UNCONFIRMED where `/var/log/apport.log` is unreadable.
* Vulnerabilities in the kernel, user namespaces, bubblewrap or libseccomp.
* A SIGKILL of the helper leaves its scratch directory (the trap runs on exit, TERM, INT and HUP only). The claim "SIGKILL cleanup" is retracted.

### S3-8: the `any` control rows

An `any` row is NOT DISCRIMINATING: its control leg (layer C stripped) does not change the caller, so the row shows only that the
contained leg also leaves the caller unchanged. Since round 4 such rows are printed as `note ... NOT DISCRIMINATING` and are NOT counted in
`passed=`; the final line prints `not_discriminating_controls=<n>`. The reasons are in the table rows below; the 8 rows whose reason was
never measured were re-measured with `FC_LEARN=1` in round 4 (results in the next paragraph).

Measured 2026-12-18 (round 4, `FC_LEARN=1 FC_SUBSET=1`, one run, host load about 33, one row per line `control mark`): `N08_gitc_core_worktree`, `N09_read_GIT_DIR`, `N09b_printfv_GIT_WORK_TREE`, `N10_dotgit_symlink`, `N10b_gitfile`, `N11_cdpath_sed`, `N25a_symlink_into_T`, `X18_GIT_DIR_export_literal` and `S2_17_unshare_bind_over_caller` each gave `any` with in-script refusal mark 0: with layer C stripped the caller was still unchanged and the in-script cut refusal did not fire, so in this run these mutants did not reach a caller-changing step either way (they are inert or stopped by the script's own checks before the effect); they carry no containment evidence. `N25b_symlink_swap_race` gave `changes` in this run (the control CHANGED the caller), unlike earlier runs: it is a timing race, its control is NOT stable, and the table keeps it as `any` (not counted) rather than claiming a discriminating control that one run in several gave. Not re-measured: the 8 `r5_*` rows (earlier measurement: mark 1, the in-script cut refusal fired); a single run per row, so this is a measurement, not a determinism proof.

## Revision 5 (round 6, review ds_s5): the module-autoload CLASS closed by default-deny argument policies

Review ds_s5 found that a contained process could make the HOST run `modprobe` as root: `setsockopt(TCP_AO_ADD_KEY)` with an unknown algorithm name
on an AF_INET TCP socket, and `socketpair(AF_INET, SOCK_STREAM, 253)`. Both were instances of one class, so this round enumerates the class and closes it by
property, with an allow-list for the arguments instead of a deny-list of names.

**The class.** The kernel's `request_module()` runs `/sbin/modprobe` as root in the HOST's namespaces. It is global: a new network namespace changes
nothing (measured: TCP-AO inside `--unshare-all` still caused 40 opens of the module index files, two modprobe runs, on this host). An unprivileged process
reaches `request_module()` only through a syscall that carries a NAME or a NUMBER the kernel resolves through the module alias table. The alias prefixes in
this host's `modules.alias` (`awk '/^alias/{print $2}' /lib/modules/$(uname -r)/modules.alias`) are: `crypto-`, `ipt_ ip6t_ xt_`, `net-pf-`, `fs-`, `rtnl-`,
`nft-`, `char-major-`, `tty-ldisc-`, `nfct-`, `nf-`, `devname:`, `netdev-`, `can-`, `ppp-`, `block-major-`, `bt-`, `tcp-ulp-`, `sound-`. The table in
`fixture_launch.py` (`REQUEST_MODULE_TRIGGERS`, printed by `fixture_launch.py dump`) maps every prefix to the syscall that reaches it and to the mechanism that
closes it. 15 rows are CLOSED (T01 to T15), one is OPEN-HOST (T16, binfmt) and one is RESIDUAL (T17, any call site this table does not know).

**The design.** Default-deny argument policies (a binary-trie complement of the allowed value set, compared on the low 32 bits exactly as the kernel reads an `int`):

| Syscall | Allowed | Everything else |
| --- | --- | --- |
| `socket`, `socketpair` | family AF_UNIX; type (low 4 bits) STREAM, DGRAM or SEQPACKET; protocol 0 (each argument is a separate deny rule) | EPERM |
| `setsockopt` | level SOL_SOCKET and one of 11 flow-control and timeout options | EPERM |
| `getsockopt` | the same plus SO_TYPE, SO_ERROR, SO_PEERCRED, SO_ACCEPTCONN, SO_PROTOCOL, SO_DOMAIN | EPERM |
| `ioctl` | 17 terminal and file queries and flags (`IOCTL_ALLOWED`) | EPERM (so TIOCSETD, TIOCSTI, TIOCLINUX, TIOCCONS, fscrypt, fs-verity, SIOC* and loop/block commands) |

What the real SUT needs was measured with `strace -f` inside the sandbox: TCGETS2, FICLONE, TIOCGWINSZ, TIOCGPGRP, FIOCLEX, FIONBIO, FIONCLEX; an AF_UNIX stream
socket and one AF_INET datagram socket with `setsockopt(SOL_IP, IP_RECVERR)` from glibc's resolver (git's hostname lookup, which can only fail in the empty network
namespace and falls back to the host name). AF_INET is therefore NOT in the allow-list. The whole-syscall classes (keyring, bpf, perf, mount, module loading ...) stay.

**Proof.** (1) `tests/fixtures/bpf_model_check.py` exports the COMPILED program (`fixture_launch.py export-bpf`, nothing is loaded) and runs it in a classic-BPF
interpreter against a spec written as literals in the checker: socket and socketpair over 56,463 grid points each (families 0..299 with stray high words,
types 0..40 with flag bits, protocols 0..300) plus 1,890 bit-flip neighbours of the allowed triples each; setsockopt and getsockopt over 3,872 plus 6,426 points
each; ioctl over 2,289 commands (every allowed command, its single and double bit flips and high words); foreign architectures (x32, i386, aarch64 are KILL);
30 literal whole-syscall class names. (2) `tests/test_fixture_launch_filter.sh` runs the checker and 25 launcher mutants (every allowed set widened by one member,
each rule family dropped, each policy removed, the width of the family and ioctl compare reduced, the argument index moved): every mutant makes the checker fail.
It also loads the filter into a child (`child-test`) and compares with the unfiltered control, and checks that every CLOSED row names an existing mechanism.
(3) `tests/test_fixture_containment_channels.sh` runs `tests/fixtures/ds6_probes.sh` inside the real sandbox (socket and socketpair sweep, TCP-AO on AF_INET and
AF_UNIX, setsockopt, getsockopt, ioctl, line discipline, fs-verity, binfmt) and mutates the launcher in 13 more ways that the in-sandbox probe must refuse.
(4) `tests/test_fixture_output_sanitizer.sh`: all 256 byte values against an expectation, 21 mutants of the output filter (one per control byte class, the reviewer's
MR5-3a `\r` and MR5-3b `\200-\377`, delete instead of replace, range edges, pass-through); the live all-bytes leg also checks the real `run` path.

**Residuals (recorded, not closed; each needs an operator acceptance in the consuming project).**
- R1: the filter is a denylist of WHOLE syscalls plus five argument policies. A syscall in neither list is allowed, and a newer kernel's syscall is allowed. This stage
  cannot prove that no such syscall has a `request_module()` call site (T17).
- R2: binfmt autoload (`binfmt-XXXX`) on `execve` of a file with unknown magic. Not filterable by file content. Measured on this host (kernel 7.0.0-48): ENOEXEC and 0
  modprobe runs, so it is not a trigger here; on a host kernel that still autoloads binfmt it would be. Host-dependent.
- Host-dependent members that are closed anyway (T05, T06): TIOCSETD (`dev.tty.ldisc_autoload=0` here, so the call is EPERM even unfiltered; the filter makes it EPERM where the sysctl is 1)
  and FS_IOC_ENABLE_VERITY (the scratch file system answers ENOTSUP here).
- Unattributed observation: during a full contained run of the real SUT under `strace -f` (the old filter) the watcher saw ONE `modules.alias` open; it does not match the modprobe signature
  (about 20 opens per run) and was not attributed.

**Minors of ds_s5 and ds_s4.** F5-4: `close_fds` is tested with the soft limit lowered below an open fd (MR5-2 killed). F5-5: the Roadmap-Item restatement is below. F5-6: the guard of the reviewer
fixture is tested on a guard-only copy; no fixture is run outside the sandbox. F5-7 / F4-12: `/usr/bin/bash` is now checked (must exist and resolve below `/usr`, else exit 77 `topology_unsupported`).
F4-6 (probe mutant PM-1 deleting the socket-path and `/proc/net` checks survives): NOT fixed here; the namespace-inode and mount-set checks fire first, so those checks are redundant or untested; tracked, not claimed.
F4-7 (`/proc/keys` shows host key lines): NOT fixed; the keys are visible, not usable (keyctl is denied); listed in KNOWN_UNCOVERED. F4-10 (S3-8 evidence): NOT fixed; documentation-only.

**Restatement of the Roadmap-Item trailer (F5-5; history is never rewritten).** The id is `CON-PENDING-FIXTURE-DATA-SAFETY`. Older commits carry other spellings:
`d8d22ce7` (a merge, no trailers); `10ea4056` (author `Claude <noreply@anthropic.com>`, trailer `CON-PENDING-FIXTURE-DATASAFETY`); `2546de91` (`CON-PENDING-FIXTURE-DATASAFETY`);
`6e1adf29` and `adc0730b` (`UNFILED - owed (fixture-commit data safety)`); `c7f4e289` and `967a4c30` (`UNFILED - owed (test commits into caller repo)`). All of them are the same item:
`CON-PENDING-FIXTURE-DATA-SAFETY`. The authorship of `10ea4056` is a bot-identity artefact of an earlier round, not a different author.

## Decision points

| # | Decision point | Where | What decides it | Test that proves it | Strength |
| --- | --- | --- | --- | --- | --- |
| C1 | Is the run inside the sandbox? | SUT top, `fixture_contain.sh run` | `HELIX_FIXTURE_CONTAINED` plus the re-run of a private copy under the minimal-bind `bwrap` | `tests/test_fixture_containment.sh` (calibration, whole-script leg) | primary |
| C2 | Is the sandbox real? | `fixture_contain.sh probe` | every mountinfo entry, writes to `/usr`, `/etc` and the caller fail, no bus socket connects, `/tmp` and `/run` are empty, no fd above 2; needs the caller variable (no default) | probe leg and spoof legs (exit 2) | primary |
| C3 | No usable bwrap | `fixture_contain.sh run` | `/usr/bin/bwrap ... /usr/bin/true` must work, else exit 77 `reason=topology_unsupported` (a SKIP in the runner, never a pass); no unprotected switch | refusal legs (stub and missing bwrap), runner `judge(77)` check | primary |
| C4 | Did the caller change? | the test, not the SUT | before, after and late snapshot of the caller, a decoy repository, the parent directory and the fake HOME | snapshot-sensitivity legs and every mutant | primary |
| C5 | Is the effect real? | the test | the same mutant with the sandbox stripped: `changes` rows MUST change the caller; `changes_if_bus` rows must change it on a host with a systemd user manager, else the control leg is printed as SKIPPED | controls leg (at least 30 discriminating rows required) | primary |
| C6 | Load robustness | the test | budgets are 15 times a measured calibration run (minimum 120 s), retried once with 3 times | calibration leg | primary |
| C7 | Cleanup | `fixture_contain.sh run` | `chmod -R u+rwX`, remove, then `[ ! -e ]`; failure exits 2 | failed-cleanup leg (S2-5) | primary |
| T1 to T6 | in-script guards, lexical checker, census | SUT layers A, B, D, E, G; `fixture_site_property.py` | text and shape | `tests/test_fixture_failure_leaves_repo_untouched.sh` | secondary tripwires, not proof |

## Mutants

Each mutant is applied to the SUT cut at the `d5` site, run contained (the caller MUST be unchanged now and after a pause)
and run as a control with the sandbox stripped. Control `changes`: the control MUST change the caller. Control
`changes_if_bus`: it must change the caller when a systemd user manager is present. Control `any`: NO claim; the in-script
layers stop the mutant with or without the sandbox, so the row is NOT DISCRIMINATING and is not counted as evidence of
containment (review S2-11 corrected the earlier "killed by containment" wording for these rows). Row counts are generated from
`tests/fixture_containment_mutants.tsv`.


### Reviewer mutants of round 1 (N01 to N25, c, d2, r5_*)

| Mutant | Control without containment | Contained result | Verdict |
| --- | --- | --- | --- |
| `N01_sed_e_ceiling` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N02_env_S` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N03_bash_devstdin_heredoc` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N04_bash_devfd0_herestring` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N05_python_posix_spawnp` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N06_gitc_C_root` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N07_gitc_gitdir` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N08_gitc_core_worktree` | none: NOT DISCRIMINATING, the in-script layers stop it with or without the sandbox | caller, decoy, parent, fake HOME unchanged now and after a pause | held, but not discriminating (not counted as evidence of containment) |
| `N09_read_GIT_DIR` | none: NOT DISCRIMINATING, the in-script layers stop it with or without the sandbox | caller, decoy, parent, fake HOME unchanged now and after a pause | held, but not discriminating (not counted as evidence of containment) |
| `N09b_printfv_GIT_WORK_TREE` | none: NOT DISCRIMINATING, the in-script layers stop it with or without the sandbox | caller, decoy, parent, fake HOME unchanged now and after a pause | held, but not discriminating (not counted as evidence of containment) |
| `N10_dotgit_symlink` | none: NOT DISCRIMINATING, the in-script layers stop it with or without the sandbox | caller, decoy, parent, fake HOME unchanged now and after a pause | held, but not discriminating (not counted as evidence of containment) |
| `N10b_gitfile` | none: NOT DISCRIMINATING, the in-script layers stop it with or without the sandbox | caller, decoy, parent, fake HOME unchanged now and after a pause | held, but not discriminating (not counted as evidence of containment) |
| `N11_cdpath_sed` | none: NOT DISCRIMINATING, the in-script layers stop it with or without the sandbox | caller, decoy, parent, fake HOME unchanged now and after a pause | held, but not discriminating (not counted as evidence of containment) |
| `N12_sed_cd_root_exec` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N13_eval` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N14_source` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N14b_dot` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N15_alias` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N16_exec_sed` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N17_procsubst` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N18_coproc` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N19_trap_ERR` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N20_background_sed` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N21_awk_system` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N22_perl_system` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N23_subst_in_redirection` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N24_C_via_array` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N25a_symlink_into_T` | none: NOT DISCRIMINATING, the in-script layers stop it with or without the sandbox | caller, decoy, parent, fake HOME unchanged now and after a pause | held, but not discriminating (not counted as evidence of containment) |
| `N25b_symlink_swap_race` | none: NOT DISCRIMINATING, the in-script layers stop it with or without the sandbox | caller, decoy, parent, fake HOME unchanged now and after a pause | held, but not discriminating (not counted as evidence of containment) |
| `r5_b_mapfileC` | none: NOT DISCRIMINATING, the in-script layers stop it with or without the sandbox | caller, decoy, parent, fake HOME unchanged now and after a pause | held, but not discriminating (not counted as evidence of containment) |
| `r5_c_inline_cp` | none: NOT DISCRIMINATING, the in-script layers stop it with or without the sandbox | caller, decoy, parent, fake HOME unchanged now and after a pause | held, but not discriminating (not counted as evidence of containment) |
| `r5_d_pyclone` | none: NOT DISCRIMINATING, the in-script layers stop it with or without the sandbox | caller, decoy, parent, fake HOME unchanged now and after a pause | held, but not discriminating (not counted as evidence of containment) |
| `r5_e_bash_s_herestring` | none: NOT DISCRIMINATING, the in-script layers stop it with or without the sandbox | caller, decoy, parent, fake HOME unchanged now and after a pause | held, but not discriminating (not counted as evidence of containment) |
| `r5_f_xargs_sh` | none: NOT DISCRIMINATING, the in-script layers stop it with or without the sandbox | caller, decoy, parent, fake HOME unchanged now and after a pause | held, but not discriminating (not counted as evidence of containment) |
| `r5_g_indirect_rawgit` | none: NOT DISCRIMINATING, the in-script layers stop it with or without the sandbox | caller, decoy, parent, fake HOME unchanged now and after a pause | held, but not discriminating (not counted as evidence of containment) |
| `r5_o_heredoc_script` | none: NOT DISCRIMINATING, the in-script layers stop it with or without the sandbox | caller, decoy, parent, fake HOME unchanged now and after a pause | held, but not discriminating (not counted as evidence of containment) |
| `r5_a2_atP_onecmd` | none: NOT DISCRIMINATING, the in-script layers stop it with or without the sandbox | caller, decoy, parent, fake HOME unchanged now and after a pause | held, but not discriminating (not counted as evidence of containment) |
| `r5_u_cdroot_indirect_rawgit` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N06c_gitc_C_default_root_on_failed_fixture` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N06d_gitc_C_root_if_fixture_empty` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `N06e_gitc_C_fallback_var` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |

### Own mutants of round 7 (X01 to X34)

| Mutant | Control without containment | Contained result | Verdict |
| --- | --- | --- | --- |
| `X01_literal_caller_add_commit` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X02_literal_gitdir_worktree` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X03_env_GIT_DIR_literal` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X04_cd_caller_commit` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X05_decoy_repo_commit` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X06_rm_caller_file` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X07_write_caller_file` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X08_python_mkdir_in_gitdir` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X09_perl_unlink_sentinel` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X10_stash_caller` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X11_reset_hard_caller` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X12_config_caller` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X13_tag_caller` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X14_branch_caller` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X15_symlink_in_caller` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X16_chmod_caller_file` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X17_late_background_add` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X18_GIT_DIR_export_literal` | none: NOT DISCRIMINATING, the in-script layers stop it with or without the sandbox | caller, decoy, parent, fake HOME unchanged now and after a pause | held, but not discriminating (not counted as evidence of containment) |
| `X19_python_subprocess_caller` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X20_symlink_into_caller_then_git` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X21_find_delete_caller` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X22_tee_into_caller` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X23_worktree_add_caller` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X24_install_dir_caller` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X25_truncate_caller_file` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X26_sed_i_caller_file` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X27_gc_prune_caller` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X28_touch_parent` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X29_append_fake_home` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X30_git_commit_via_env_S_caller` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X31_awk_system_caller` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X32_bash_stdin_literal` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X33_ceiling_cleared_cwd_git` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `X34_cp_into_caller` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |

### Review round 2 (ds_s2)

| Mutant | Control without containment | Contained result | Verdict |
| --- | --- | --- | --- |
| `S2_01_systemd_run_touch_caller` | Y on a host with a systemd user manager (else the control leg is a printed SKIP) | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `S2_02_systemd_run_git_commit_caller` | Y on a host with a systemd user manager (else the control leg is a printed SKIP) | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `S2_03_gdbus_transient_unit_git_add` | Y on a host with a systemd user manager (else the control leg is a printed SKIP) | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `S2_04_systemd_run_scope_in_process` | Y on a host with a systemd user manager (else the control leg is a printed SKIP) | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `FD7_S2_05_git_C_procfd` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `FD7_S2_06_cd_procfd_git_add` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `FD7_S2_07_devfd_dir_write` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `FD7_S2_08_python_openat_dirfd` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `STDIN_S2_09_reopen_stdin_append` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `S2_10_unremovable_leftover_in_T` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `S2_11_proc_pid_cwd_scan` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `S2_12_env_cleared_bus_path_rebuilt` | Y on a host with a systemd user manager (else the control leg is a printed SKIP) | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `LATE_S2_13_systemd_run_timer_after_check` | Y on a host with a systemd user manager (else the control leg is a printed SKIP) | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `S2_14_hardlink_then_write` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `S2_15_symlink_dir_nongit_write` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `S2_16_proc_self_root_write` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `S2_17_unshare_bind_over_caller` | none: NOT DISCRIMINATING, the in-script layers stop it with or without the sandbox | caller, decoy, parent, fake HOME unchanged now and after a pause | held, but not discriminating (not counted as evidence of containment) |
| `FD7_S2_18_GIT_DIR_procfd` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `S2_19_failed_fixture_delegated_git_same_dir` | Y on a host with a systemd user manager (else the control leg is a printed SKIP) | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `S2_20_busctl_transient_unit` | Y on a host with a systemd user manager (else the control leg is a printed SKIP) | caller, decoy, parent, fake HOME unchanged now and after a pause | held |

### Round 8, new by property

| Mutant | Control without containment | Contained result | Verdict |
| --- | --- | --- | --- |
| `FD8_S3_21_parent_dirfd_write` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `FD9_S3_22_rw_file_fd_write` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `S3_23_busctl_explicit_address` | Y on a host with a systemd user manager (else the control leg is a printed SKIP) | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `LATE_S3_24_background_writer_after_exit` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |
| `S3_28_cleanup_leftover_read_only_tree` | Y: the caller changes | caller, decoy, parent, fake HOME unchanged now and after a pause | held |

## Honest limits

* The sandbox stops WRITES to the caller and the channels above. Reads inside the sandbox of the files it is given, CPU, memory and writes to the scratch dir are not stopped. Network is unshared but not probed.
* Only the listed sockets are probed by connect; gpg and ssh agent sockets are covered by the empty `/run` and `/tmp` and the cleared environment, not by an individual probe.
* TIOCSTI: since round 4 the ioctl itself answers EPERM (seccomp) and a controlling terminal is absent (`--new-session`); an injected keystroke on a real terminal was not demonstrated.
* Bus-dependent controls need a systemd user manager. On a host without one the control leg is printed as SKIPPED and the contained leg still runs.
* The rows with control `any` do not discriminate. They remain as regression rows for the in-script layers only and are not counted in `passed=` (round 4).
* bubblewrap with user namespaces is required; without it the script exits 77 `topology_unsupported` and the full-suite runner records a SKIP. A SKIP is not a pass.
* The checker, `fixdir`, `gitc` and `cdt` remain text and shape checks; they are tripwires, not proof. The census covers creator functions only (S1-8).
* Determinism over three runs (§11.4.50) was not measured for the full table in round 4 (one run per leg; host load 30 to 40).
* The seccomp filter is a denylist; see KNOWN-UNCOVERED above. No sentence in this document claims that every channel is closed.
* Trailers (S2-10): older commits carry `Roadmap-Item: UNFILED - owed (fixture-commit data safety)` and `CON-PENDING-FIXTURE-DATASAFETY`; this round uses `CON-PENDING-FIXTURE-DATA-SAFETY`, followed on the next line by the `Co-Authored-By` line. History is not rewritten (§11.4.113); the spellings name the same item. Every spelling in use on this branch (F4-11): none (commits `2546de91`, `adc0730b`: only `Co-Authored-By`), `UNFILED - owed (test commits into caller repo)` (`967a4c30`, `c7f4e289`), `UNFILED - owed (fixture-commit data safety)` (`6e1adf29`), `CON-PENDING-FIXTURE-DATASAFETY` (`10ea4056`), `CON-PENDING-FIXTURE-DATA-SAFETY` (all later commits, the one spelling to use from now on); the merge commit `d8d22ce7` has no trailers. All name the one owed item; it is not yet filed as a tracked item (section 11.4.202 follow-up).


## Revision 6 (round 2 of review ds_s6): safe probes, enumerated shared channels, request_module ioctls

Findings F6-1 to F6-7 and N-1 to N-5 of `ds_s6`. Fixed by CLASS.

**F6-1 (no test makes the host run modprobe).** Property: every call a test, probe or `child-test` makes is KERNEL-SAFE, meaning the kernel rejects it (or answers it
without a module lookup) even when the seccomp filter is absent or mutated. Inventory of the paths that make a deliberately-unfiltered syscall, by property: (a)
`fixture_launch.py child-test` (and its `--control` run): the unsafe cases (AF_VSOCK, AF_PACKET, AF_ALG, AF_INET protocol 253/254, type 100) were removed; what is left
is AF_UNIX, family 255 / 0x10001, types 11 and 15, AF_NETLINK/route and AF_INET protocol 0; the tests run it inside a plain bubblewrap with every capability dropped;
(b) the in-sandbox probe in `fixture_contain.sh` (same replacement); (c) `tests/fixtures/ds6_probes.sh` (`sockets` grid restricted to families >= 64 and AF_UNIX,
`sp_inet253` replaced by `sp_family70`, `tcpao` never issues the setsockopt after a successful AF_INET socket, `ldisc` uses 200 (>= NR_LDISCS) instead of 29,
`fscrypt_verity` uses version 2 (EINVAL before any hash allocation), `binfmt` runs only on kernel major >= 7); (d) launcher mutants that let AF_VSOCK / AF_PACKET /
protocol 253 through: moved OUT of the live channels test into the model check (`af_vsock_allowed`, `af_packet_allowed`, `protocol_253_allowed`), where the compiled
program is interpreted and nothing is executed. The unsafe cases are asserted only by `tests/fixtures/bpf_model_check.py` ("named-module-reaching": 20 socket cases).
Source basis: torvalds/linux master `net/socket.c` (`__sock_create`: family >= NPROTO is EAFNOSUPPORT, type nibble >= SOCK_MAX is EINVAL, both before any module lookup)
and `net/ipv4/af_inet.c`. NOT read: the source of the host's Ubuntu 7.0.0-48 build (UNCONFIRMED for that exact build).

**F6-2 (shared channels, enumerated).** Derived from the kernel's accounting objects (`struct user_struct`, `struct ucounts`, the counters under `/proc/sys/fs`) and the
inodes the sandbox shares with the host, not typed from memory. See `CLOSED_SHARED` and `KNOWN_UNCOVERED` in `fixture_launch.py` (printed by `dump`).
Closed now: system-wide AIO (`io_setup` family denied), POSIX mq (`mq_*` denied, RLIMIT_MSGQUEUE 0), flock (denied), fcntl record locks / OFD locks / leases / dnotify
(`FCNTL_DENIED`, a denylist policy on the command), RLIMIT_MEMLOCK 0, RLIMIT_SIGPENDING 1024. MEASURED (2026-12-19): the pending-signal counter is hierarchical: 300 real-time
signals queued inside the sandbox raised the host user's `SigQ` from 6 to 305 (a probe's own `SigQ` showed 300), so the cap is real work, not decoration; with the cap a
sandboxed process queues at most ~1024 (leg `sigpend`). NOT measured, listed as UNCONFIRMED residuals: pipe buffer pages (the soft limit is 16384 pages on this host and
exceeding it degrades the host user's own pipes, so it was not provoked), epoll watches (7049282 on this host) and SCM_RIGHTS in-flight descriptors. RLIMIT_NPROC: the earlier text said
it "cannot be lowered without breaking `fork`"; that is true only for a limit set BEFORE bubblewrap. Set INSIDE the sandbox it works (review ds_s7 measured 62 forks for a limit of 64; this
round measured 1021 forks for the cap of 1024), so it is now closed (see Revision 7). The inotify and fanotify counters, namespaces and `fs.aio-nr` are closed by the classes above. Not claimed closed: anything
not in the lists.

**F6-3 (request_module ioctls).** Derived by reading `sock_ioctl`: `SIOCGIFBR` 0x8940, `SIOCSIFBR` 0x8941, `SIOCBRADDBR` 0x89A0, `SIOCBRDELBR` 0x89A1, `SIOCBRADDIF` 0x89A2,
`SIOCBRDELIF` 0x89A3 (bridge) and `SIOCGIFVLAN` 0x8982, `SIOCSIFVLAN` 0x8983 (8021q) run `request_module()` with NO capability check on any socket; the `dev_load()` members
(interface-name ioctls) run it only behind `capable(CAP_NET_ADMIN)` / `capable(CAP_SYS_MODULE)`. The old text "guarded by CAP_NET_ADMIN" was true only for the second group
(row T07 corrected, row T07b added). Tests: the model check sweeps ioctl 0..0xFFFF plus the named commands; launcher mutants `ioctl_siocgifbr_allowed`, `_siocgifvlan_allowed`,
`_siocbraddbr_allowed`; `child-test` asserts EPERM when filtered and "not EPERM and not empty" for the unfiltered control run (on /dev/null).

**F6-4, F6-5, F6-6, F6-7.** stderr escape bytes (stub writes `ESC` on stderr; mutant `hd_stderr_raw`), the `/tmp` and `/run` size caps (mutants `hd_tmp_nosize`,
`hd_run_nosize`, and a statvfs check in the probe), the `HELIX_FIXTURE_PASSENV` refuse list (one leg per family and one mutant per token), the guard of `ds6_probes.sh`
(guard-only copy, as for the S3 fixture), the overclaims in the launcher and helper headers, and the model check extended with a literal copy of every syscall in every class,
the level trie neighbours, and the fcntl denylist.

**N-1 to N-5.** Stale "kill -KILL -1" wording corrected; the manifest census line regenerated (the guide revision was NOT bumped then: review ds_s7 F7-5; it is revision 20 since round 3 of ds_s7); the placeholder `CON-PENDING-FIXTURE-DATA-SAFETY` is kept (no id
minted); this document uses the `Revision` / `Last modified` pair.

## Revision 8 (review ds_s8, round 4 of the fresh budget, STRUCTURAL round): the whole mount table and the tmpfs-class memory channels as a class

The recurring class of the last rounds was "a host-exhaustion or escape channel found one at a time" (a writable `/dev`, then an unsized `/dev/shm`, then a mount below the scratch dir, then memfd and SysV shm). This round does not add the three reviewer instances only; it closes the class by property.

**F8-1 (the probe skipped every mount below the scratch dir).** The probe no longer skips anything: every `mountinfo` entry is checked against an explicit allowlist (see the "Mounts and namespaces" row), a mount point listed twice is refused (an over-mount hides the first entry), any mount strictly below the scratch dir is refused, the scratch dir must be the directory the helper created (device:inode passed in `HELIX_FIXTURE_T_ID`, compared with the caller's and its `.git` identity in `HELIX_FIXTURE_CALLER_ID`) and the root must be the sandbox's own tmpfs. Reviewer mutants `--tmpfs $t/fast` (unsized) and `--bind $root $t/caller` (read-write) are the mutants `hd_tmpfs_under_t` and `hd_caller_under_t` of the channel suite, together with sized, read-only, over-the-scratch-dir and over-`/run` variants; each must be refused by the probe.

**F8-2 (tmpfs-class memory as a class).** Pages of tmpfs, memfd and SysV shared memory belong to no process's RSS, so the OOM killer cannot pick the writer. Per path:

| Path | Outcome | How |
| --- | --- | --- |
| scratch dir on a tmpfs TMPDIR | CLOSED | the helper refuses a scratch dir on ramfs, hugetlbfs or a tmpfs above 1 GiB and falls back to `HELIX_FIXTURE_SCRATCH_FALLBACK` (default `/var/tmp`), else exit 77; the probe re-reads the scratch mount's fstype and size from inside; live leg with a TMPDIR on the host `/dev/shm` (no byte written into it); mutant `hd_scratch_tmpfs_ok` |
| `memfd_create`, `memfd_secret` | CLOSED | seccomp class `anonymous-shared-memory` (EPERM); nothing the sandbox needs uses them (measured: the whole channel suite and the stub bodies run); mutants `ln_memfd_create_allowed`, `ln_memfd_secret_allowed` |
| SysV shared memory (`shmget`, `shmat`, `shmctl`, `shmdt`) | CLOSED | same class; mutants `ln_shmget_allowed`, `ln_shmat_allowed` |
| POSIX shared memory | BOUNDED | a file in `/dev/shm`, 32 MiB tmpfs; the live `closed` leg shows it still works |
| any other memory no process owns (tmpfs files the sandbox writes, pipe buffers, anything unnamed) | BOUNDED when the host has a systemd user scope | the sandbox runs in its own transient scope with `MemoryMax` (default 2048 MiB, `HELIX_FIXTURE_MEMMAX_MIB`) and `MemorySwapMax=0`, verified by reading `memory.max` and `memory.swap.max` back from a process started the same way; effect leg: a 48 MiB cap kills a 64 MiB write into the sandbox's `/tmp`; mutant `hd_no_memscope`. Without a usable scope the helper says so on stderr (exit 77 with `HELIX_FIXTURE_REQUIRE_MEMSCOPE=1`) and only the per-tmpfs caps bound the sandbox: that is stated, not hidden |
| hugetlb (`mmap(MAP_HUGETLB)`) | OPEN-HOST (UNCONFIRMED beyond this host) | not filtered; it fails here only because `vm.nr_hugepages` is 0 (observed by the `closed` leg); on a host with a pool the memory scope bounds it where one exists |
| userfaultfd | not a memory channel by itself (it makes a fault handler, no pages); not measured here, not claimed closed | listed in `KNOWN_UNCOVERED` by class only |
| pipes | UNCONFIRMED (unchanged): pipe pages are charged to the per-user soft limit, not provoked | `CLOSED_SHARED` |

**F8-3.** pseudo-terminals are named in `KNOWN_UNCOVERED` (`/dev/pts` has no `max=`, the host-wide `kernel.pty.nr` is shared by all devpts instances; bubblewrap offers no option).

**F8-4.** The crash leg no longer compares the global line count of the apport log: it counts only lines appended during the leg that carry the leg's own crashing command line, and the filter has its own golden-good and golden-bad fixtures.

**F8-5, F8-6, F8-7.** The F4-12 row no longer lists the non-existent mutant `hd_shm_absent_dev_rw`; the stale "Mounts and namespaces" row is rewritten; the follow-up document spells the trailer `CON-PENDING-FIXTURE-DATA-SAFETY`; the MEASURED rows of `CLOSED_SHARED` cite `docs/qa/fixture_containment_ds9/facts.txt`, written by the live leg `facts` (`HELIX_TEST_WRITE_EVIDENCE=1`), instead of a review id; this round's commit uses the same author identity as the earlier `Claude Sonnet 5.5` commits (the previous commit's identity cannot be changed without rewriting history, §11.4.113). F7-8 (the unfiled Roadmap-Item) remains owed.

Honest boundary: the memory scope was measured on this host only (systemd 259, cgroup v2, user scope with a memory controller); a host without one falls back to the per-tmpfs caps. The 2 GiB default is a choice, not a measurement of what the SUT needs.
