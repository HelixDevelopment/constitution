# fixture_contain.sh and fixture_launch.py

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-18 |
| Last modified | 2026-12-19T12:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Exit codes](#exit-codes)
- [What is covered and what is not](#what-is-covered-and-what-is-not)
- [Tests](#tests)

## Overview

`scripts/lib/fixture_contain.sh` re-runs a fixture script (the SUT) inside a bubblewrap sandbox built from an empty root, so a
defect in the fixture cannot change the caller's repository. `scripts/lib/fixture_launch.py` runs before bubblewrap: it closes
inherited descriptors, joins a new session keyring, sets `RLIMIT_CORE` to (1, 1), and loads a seccomp denylist through libseccomp
(`--seccomp`). Inside the sandbox the SUT calls `fixture_contain.sh probe`, which refuses (exit 2, message starting `probe:`) when the
sandbox is weaker than designed: host namespace inodes, mounts, environment, descriptors, stdin, capabilities, seccomp, sockets.

## Usage

```bash
bash scripts/lib/fixture_contain.sh run <script under scripts/gates/> [args...]   # from the SUT's own preamble
bash scripts/lib/fixture_contain.sh probe                                          # inside the sandbox only
bash scripts/lib/fixture_contain.sh sanitize < in > out                            # the output filter (every byte but tab, newline, 0x20-0x7E becomes '?')
python3 -I scripts/lib/fixture_launch.py selfcheck | dump | session-id | child-test [--control] | export-bpf <file> | policy-sweep
```

Environment: `HELIX_FIXTURE_ROBIND` (colon list of absolute paths bound read-only; sockets, fifos and devices are refused),
`HELIX_FIXTURE_PASSENV` (names passed into the sandbox; bus, agent, `GIT_*` and `LD_*` names are refused).

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | the SUT's own exit status 0 |
| 1 | the SUT's own status (any non-zero status of the SUT is passed on) |
| 2 | a defect: the probe refused, the sandbox arguments were rejected although a minimal sandbox works, a bad `HELIX_FIXTURE_ROBIND`, or the scratch directory could not be removed |
| 77 | no usable sandbox on this host (bubblewrap missing, user namespaces off, libseccomp unusable): nothing was run; SKIP `topology_unsupported` |

## What is covered and what is not

See `docs/findings/fixture_containment_inventory.md` (closed covered list with the probe check of each row, and the KNOWN-UNCOVERED
list). The seccomp filter is a denylist of whole syscalls plus default-deny argument policies for socket, socketpair, setsockopt, getsockopt and ioctl (the kernel module autoload class, see revision 5 of the inventory: the request_module class table, the model check and the recorded residuals R1 and R2). `/usr/bin/bash` must exist and resolve below `/usr`, else exit 77. A SIGKILL of the helper leaves its scratch directory; exit, TERM, INT and HUP remove it.

## Tests

`tests/test_fixture_containment.sh` (the SUT cannot change its caller; 100+ mutants), `tests/test_fixture_containment_channels.sh`
(per-channel helper and launcher mutants and the reviewer probes, with a stub SUT), `tests/test_fixture_launch_filter.sh` (the filter
unit test with the compiled-program model check and 25 mutants), `tests/test_fixture_output_sanitizer.sh` (the output filter for all 256 byte values and 21 mutants); helper files `tests/fixtures/bpf_model_check.py`, `tests/fixtures/ds6_probes.sh` (runs only inside the sandbox) and `tests/fixtures/review_s3_probes.sh`.

## Round 2 of review ds_s6 (revision 3)

- The seccomp filter now also denies the async-io and POSIX mq syscalls, `flock`, and the fcntl lock, lease and directory-notification commands
  (`FCNTL_DENIED`, a denylist policy), and the bridge and 8021q `SIOC*` ioctls (they reach `request_module()` with no capability check).
- The launcher sets `RLIMIT_SIGPENDING` 1024, `RLIMIT_MEMLOCK` 0 and `RLIMIT_MSGQUEUE` 0 (the probe asserts them).
- Every call a probe or `child-test` makes is kernel-safe (cannot reach `request_module()` even without the filter); the unsafe socket cases are checked only by the
  model check. `child-test` is run inside a plain bubblewrap by the tests. See the inventory, revision 6.

## Round 3 of review ds_s7 (revision 4)

- Every writable tmpfs of the sandbox now has a size cap and the probe checks all of them with `statvfs`: `/tmp` 256 MiB, `/run` 64 MiB, `/dev/shm` 32 MiB (a tmpfs of its own over the `--dev` mount); `/dev`
  itself is read-only. The helper needs `/usr/bin/prlimit` (util-linux; absent means exit 77) and runs the SUT under `prlimit --nproc=1024`, set inside the sandbox.
- New tests in `tests/test_fixture_containment_channels.sh`: the effect of each cap, the process cap, `--die-with-parent` (SIGKILL the helper, no sandbox process remains) and `--new-session` (a pty leg), each with mutants.
- `fixture_launch.py dump` also prints `CLOSED_SHARED`. See the inventory, revision 7.

## Round 4 of review ds_s8 (revision 5)

* The probe checks the whole mount table (no skipped subtree) and the identity of the scratch dir; see the inventory, Revision 8.
* New environment variables of `run`: `HELIX_FIXTURE_MEMMAX_MIB` (default 2048, range 32 to 1048576: the `MemoryMax` of the sandbox's transient user scope), `HELIX_FIXTURE_REQUIRE_MEMSCOPE=1` (exit 77 instead of a stderr note when no scope can be created), `HELIX_FIXTURE_SCRATCH_FALLBACK` (default `/var/tmp`: used when the TMPDIR is a ramfs, hugetlbfs or a tmpfs above 1 GiB).
* `memfd_create`, `memfd_secret` and the SysV shm calls are denied (class `anonymous-shared-memory`).
