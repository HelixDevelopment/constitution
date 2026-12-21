"""Collector tests (structural round 3). Tier A (no sandbox started): argv/env/plan invariants, side-channel flags
and the seccomp program (R2-05, run through a BPF interpreter), binary sealing (F1, N01), host-side reads that never
follow a symlink (R2-01, with an inotify open-witness), the allowlist snapshot and its leak check (R2-02, N09), the
in-sandbox resolver's parsing (R2-04), remove_tree (N13), and the sandbox-probe verdict over injected outputs.
Tier B (KM_TIER_B=1, real bwrap, FAKE kimi script): the sandbox really hides the host, closes the side channels,
resolves server tokens inside itself, and a FAKE kimi's planted symlinks are never followed by the host.
No test runs a real kimi binary."""
import os as _ge_os  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
for _ge_v in "GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX".split():  # noqa: SIM905 -- the census detects this exact form
    _ge_os.environ.pop(_ge_v, None)
import dataclasses
import errno
import json
import os
import pathlib
import shutil
import socket
import stat
import subprocess
import sys
import tempfile
import struct
import tomllib
import unittest
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent / "fixtures"))
from kimi_matrix import collect as C  # noqa: E402
from kimi_matrix_witness import OpenWitness  # noqa: E402

ACCT = "/home/acct"


def sealed_from_text(text, d):
    p = pathlib.Path(d, "bin_src")
    p.write_text(text)
    return C.seal_binary(p)


class Base(unittest.TestCase):
    def setUp(self):
        self.t = pathlib.Path(tempfile.mkdtemp(prefix="kmcol_"))
        self.sb = sealed_from_text("#!/bin/sh\necho sealed\n", self.t)

    def tearDown(self):
        os.close(self.sb.fd)
        shutil.rmtree(self.t)

    def plan(self, **kw):
        base = dict(binary=self.sb, fixture_home="/scr/fh", account_home=ACCT, run_name="run_ab12")
        base.update(kw)
        return C.Plan(**base)


def argv(plan, args, command=None):
    return C.bwrap_argv(plan, args, command, bin_fd=9, seccomp_fd=10, empty_fds=(11, 12))


class TierAArgv(Base):
    # oracle: SPECIFIED (child env HOME/KIMI_CODE_HOME/NO_AUTO_UPDATE values are hand-stated literals; key-set check shares the C.ALLOW_ENV constant so only the values are independent)
    def test_env_is_exact_allowlist(self):
        env = C.child_env(ACCT)
        self.assertEqual(sorted(env), sorted(C.ALLOW_ENV))
        self.assertEqual(env["HOME"], ACCT)
        self.assertEqual(env["KIMI_CODE_HOME"], ACCT + "/.kimi-code")
        self.assertEqual(env["KIMI_CODE_NO_AUTO_UPDATE"], "1")

    # oracle: INVARIANT (never-leaks-ambient-env: two hostile variables planted by the test in os.environ must be absent from the child env)
    def test_ambient_env_never_reaches_child(self):
        os.environ["KIMI_CODE_BASE_URL"] = "http://evil"
        os.environ["NODE_OPTIONS"] = "--require /x"
        try:
            env = C.child_env(ACCT)
            self.assertNotIn("KIMI_CODE_BASE_URL", env)
            self.assertNotIn("NODE_OPTIONS", env)
        finally:
            del os.environ["KIMI_CODE_BASE_URL"], os.environ["NODE_OPTIONS"]

    # oracle: SPECIFIED (hand-listed required bwrap flags (R08/R12/C01/C02), each exactly once in the argv)
    def test_isolation_flags_present(self):  # reviewer R08, R12 and C01/C02
        a = argv(self.plan(), ["-p", "OK"])
        for f in ("--unshare-net", "--unshare-pid", "--unshare-ipc", "--die-with-parent", "--new-session", "--clearenv"):
            self.assertEqual(a.count(f), 1, f)

    # oracle: SPECIFIED (F7 requirement: hand-written forbidden host-path list (/, /run, /mnt, /home, ...) and the single fixture bind; the RO-bind equality with C.ROOT_RO_BINDS is a secondary shared-constant check)
    def test_minimal_root_never_binds_host_root_or_run(self):  # F7: no '/', /run, /mnt, /home, /var or host /tmp
        a = argv(self.plan(), ["x"])
        binds = [(a[n], a[n + 1], a[n + 2]) for n in range(len(a) - 2)
                 if a[n] in ("--bind", "--ro-bind", "--ro-bind-try", "--dev-bind", "--bind-try")]
        srcs = {s for _, s, _ in binds}
        self.assertNotIn("/", srcs)
        for bad in ("/run", "/mnt", "/home", "/var", "/tmp", "/root", "/media", "/srv", "/opt", "/snap", "/sys"):
            self.assertFalse(any(s == bad or s.startswith(bad + "/") for s in srcs if s != "/scr/fh"), bad)
        self.assertEqual(sorted(s for f, s, _ in binds if f != "--bind"), sorted(C.ROOT_RO_BINDS))
        self.assertEqual([(f, s, v) for f, s, v in binds if f == "--bind"], [("--bind", "/scr/fh", ACCT)])

    # oracle: SPECIFIED (F1: exact argv slice [--perms 0555 --file 9 BIN_VIEW] and ordering hand-stated)
    def test_binary_passed_by_fd_into_sandbox_tmpfs(self):  # F1: never bound by path
        a = argv(self.plan(), ["-p", "OK"])
        i = a.index("--file")
        self.assertEqual(a[i - 2:i + 3], ["--perms", "0555", "--file", "9", C.BIN_VIEW])
        self.assertLess(a.index("--tmpfs"), i)
        self.assertEqual(a[-3:], [C.BIN_VIEW, "-p", "OK"])

    # oracle: SPECIFIED (chdir path ACCT/work/run_ab12 is a hand-built literal; the setenv-pair check reuses C.child_env so is only a consistency check)
    def test_home_replaced_and_chdir(self):
        a = argv(self.plan(), ["doctor"])
        self.assertEqual(a[a.index("--chdir") + 1], f"{ACCT}/work/run_ab12")
        for k, v in C.child_env(ACCT).items():
            self.assertIn(["--setenv", k, v], [a[n:n + 3] for n in range(len(a))])

    # oracle: SPECIFIED (hand-listed unsafe plans (empty/root/nested home, slash in run name, None binary) must each raise ValueError)
    def test_rejects_unsafe_plan(self):
        for bad in (dict(fixture_home=""), dict(account_home=""), dict(account_home="/"), dict(run_name="a/b"),
                    dict(run_name=""), dict(fixture_home=ACCT), dict(fixture_home=ACCT + "/x"), dict(binary=None)):
            with self.assertRaises(ValueError, msg=bad):
                argv(self.plan(**bad), ["x"])

    # oracle: SPECIFIED (R2-05: hand-listed unshare/hostname/seccomp flags, literal fd pairs [11,/proc/keys],[12,/proc/key-users], ordering after --proc)
    def test_side_channel_flags_present(self):  # R2-05: uts/hostname, cgroup, user ns without nesting, seccomp
        a = argv(self.plan(), ["x"])
        for f in ("--unshare-uts", "--unshare-cgroup-try", "--unshare-user", "--disable-userns"):
            self.assertEqual(a.count(f), 1, f)
        self.assertEqual(a[a.index("--hostname") + 1], C.SANDBOX_HOSTNAME)
        self.assertEqual(a[a.index("--seccomp") + 1], "10")
        pairs = [a[n + 1:n + 3] for n in range(len(a)) if a[n] == "--ro-bind-data"]
        self.assertEqual(pairs, [["11", "/proc/keys"], ["12", "/proc/key-users"]])
        self.assertLess(a.index("--proc"), a.index("--ro-bind-data"))  # overlays come after /proc is mounted
        with self.assertRaises(ValueError):
            C.bwrap_argv(self.plan(), ["x"], bin_fd=9, seccomp_fd=10, empty_fds=(11,))

    # oracle: SPECIFIED (F2 requirement: the dataclass must have no 'net' field; literal)
    def test_no_network_option_exists(self):  # the live plan is gone (F2): Plan has no 'net' field
        self.assertNotIn("net", {f.name for f in dataclasses.fields(C.Plan)})


class TierASealing(Base):  # F1: check-vs-use closed by an immutable sealed copy and a per-call hash through the fd
    # oracle: DERIVED (expected sha256 recomputed with hashlib over the literal bytes; EPERM on write/truncate is kernel behaviour, not code under test)
    def test_seal_hashes_the_copy_and_refuses_writes(self):
        import hashlib
        self.assertEqual(self.sb.sha256, hashlib.sha256(b"#!/bin/sh\necho sealed\n").hexdigest())
        with self.assertRaises(OSError) as e:
            os.pwrite(self.sb.fd, b"X", 0)
        self.assertEqual(e.exception.errno, errno.EPERM)
        with self.assertRaises(OSError):
            os.ftruncate(self.sb.fd, 0)

    # oracle: INVARIANT (sealed copy immutability: after the test rewrites the source, hash and pread bytes still show the original 'sealed' content)
    def test_source_change_after_seal_does_not_change_sealed_bytes(self):
        (self.t / "bin_src").write_text("#!/bin/sh\necho SWAPPED\n")
        fd, sha = C.open_verified(self.sb)
        try:
            self.assertEqual(sha, self.sb.sha256)
            self.assertIn(b"sealed", os.pread(fd, 100, 0))
        finally:
            os.close(fd)

    # oracle: INVARIANT (per-call fd hygiene: fresh distinct fds at offset 0, empty overlays sized 0, all closed after the call (kernel EBADF); recorded by the test's own runner)
    def test_each_call_gets_fresh_fds_at_offset_zero(self):
        seen = []

        def runner(av, **kw):
            fd = int(av[av.index("--file") + 1])
            sc = int(av[av.index("--seccomp") + 1])
            empties = [int(av[n + 1]) for n in range(len(av)) if av[n] == "--ro-bind-data"]
            seen.append((fd, sc, empties, kw["pass_fds"], os.lseek(fd, 0, os.SEEK_CUR),
                         os.pread(sc, 4096, 0), [os.fstat(e).st_size for e in empties]))
            return subprocess.CompletedProcess(av, 0, "", "")
        for _ in range(2):
            C.run(self.plan(), ["x"], runner=runner)
        self.assertEqual(len(seen), 2)
        for fd, sc, empties, passed, off, prog, sizes in seen:
            self.assertEqual((passed, off), ((fd, sc, *empties), 0))
            self.assertEqual(prog, C.seccomp_program())
            self.assertEqual(sizes, [0, 0])
            self.assertNotEqual(fd, self.sb.fd)
            for x in (fd, sc, *empties):
                with self.assertRaises(OSError):  # closed after the call
                    os.fstat(x)

    # oracle: SPECIFIED (N01: kernel ELOOP from O_NOFOLLOW on a symlink the test created; unlinked path positive control hashes to the sealed sha)
    def test_seal_refuses_a_symlinked_source(self):  # N01: the source is opened O_NOFOLLOW
        link = self.t / "bin_link"
        link.symlink_to(self.t / "bin_src")
        with self.assertRaises(OSError) as e:
            C.seal_binary(link)
        self.assertEqual(e.exception.errno, errno.ELOOP)
        with self.assertRaises(OSError):
            C.sha_path_nofollow(link)
        self.assertEqual(C.sha_path_nofollow(self.t / "bin_src"), self.sb.sha256)  # R2-11 positive control

    # oracle: SPECIFIED (sealing a directory must raise OSError; literal)
    def test_seal_refuses_a_non_regular_source(self):
        with self.assertRaises(OSError):
            C.seal_binary(self.t)

    # oracle: SPECIFIED (a SealedBinary with a zeroed sha must give rc None, err 'binary_sha_mismatch' and no runner call; literals)
    def test_sha_mismatch_refuses_without_starting_anything(self):
        calls = []
        bad = C.SealedBinary(fd=self.sb.fd, sha256="0" * 64, size=self.sb.size)
        cap = C.run(self.plan(binary=bad), ["x"], runner=lambda *a, **k: calls.append(a))
        self.assertEqual((cap.rc, cap.err), (None, "binary_sha_mismatch"))
        self.assertEqual(calls, [])

    # oracle: SPECIFIED (injected TimeoutExpired -> timed_out True; injected OSError -> rc None; literal expectations)
    def test_timeout_and_oserror_are_captures(self):
        def to(*a, **k):
            raise subprocess.TimeoutExpired(cmd="x", timeout=1)

        def oe(*a, **k):
            raise OSError("no bwrap")
        self.assertEqual(C.run(self.plan(), ["x"], timeout_s=1, runner=to).timed_out, True)
        self.assertIsNone(C.run(self.plan(), ["x"], runner=oe).rc)

    # oracle: SPECIFIED (runner env must be exactly {PATH: HOST_PATH} and timeout 60 (hand-stated default); the PATH value is the shared constant)
    def test_runner_receives_clean_env(self):
        seen = {}

        def runner(argv, **k):
            seen.update(k)
            return subprocess.CompletedProcess(argv, 0, "o", "e")
        C.run(self.plan(), ["x"], runner=runner)
        self.assertEqual(seen["env"], {"PATH": C.HOST_PATH})
        self.assertEqual(seen["timeout"], 60)


def bpf_eval(prog, arch, nr):
    """Minimal classic-BPF interpreter for the instructions seccomp_program() emits (ld abs, jeq, jge, ret)."""
    ins = [struct.unpack("<HBBI", prog[i:i + 8]) for i in range(0, len(prog), 8)]
    data = {0: nr, 4: arch}
    acc, pc = 0, 0
    for _ in range(len(ins) + 1):
        code, jt, jf, k = ins[pc]
        if code == 0x20:
            acc, pc = data[k], pc + 1
        elif code == 0x15:
            pc += 1 + (jt if acc == k else jf)
        elif code == 0x35:
            pc += 1 + (jt if acc >= k else jf)
        elif code == 0x06:
            return k
        else:
            raise AssertionError(f"unexpected BPF opcode {code:#x}")
    raise AssertionError("BPF program did not terminate")


class TierASeccomp(Base):  # R2-05: the filter's decisions, interpreted, not just its bytes
    X86 = C.AUDIT_ARCH_X86_64

    # oracle: DERIVED (independent BPF interpreter in the test evaluates the emitted program; syscall numbers 248/249/250 come from the kernel x86_64 table, not the code)
    def test_keyring_syscalls_denied_with_eperm(self):  # numbers from the kernel's x86_64 table, not from the code
        prog = C.seccomp_program()
        for nr in (248, 249, 250):  # add_key, request_key, keyctl
            self.assertEqual(bpf_eval(prog, self.X86, nr), C.SECCOMP_RET_ERRNO | errno.EPERM, nr)

    # oracle: DERIVED (same independent BPF interpreter; syscall numbers (read, write, open, getpid, ...) from the kernel table must evaluate to ALLOW (false-positive guard))
    def test_ordinary_syscalls_allowed(self):  # §11.4.201(1): the filter must not refuse what kimi needs
        prog = C.seccomp_program()
        for nr in (0, 1, 2, 39, 56, 59, 247, 251, 435):
            self.assertEqual(bpf_eval(prog, self.X86, nr), C.SECCOMP_RET_ALLOW, nr)

    # oracle: DERIVED (independent BPF interpreter: x32-bit-flagged keyctl gets EPERM, i386 audit arch 0x40000003 gets KILL_PROCESS; arch constant from the kernel ABI)
    def test_x32_abi_and_foreign_arch_refused(self):
        prog = C.seccomp_program()
        self.assertEqual(bpf_eval(prog, self.X86, C.X32_SYSCALL_BIT | 250), C.SECCOMP_RET_ERRNO | errno.EPERM)
        self.assertEqual(bpf_eval(prog, 0x40000003, 250), C.SECCOMP_RET_KILL_PROCESS)  # i386 keyctl number space

    # oracle: SPECIFIED (patched platform.machine()=aarch64 must raise ValueError and run returns hardening_unavailable:ValueError with no runner call)
    def test_non_x86_host_fails_closed_without_running(self):
        calls = []
        with mock.patch.object(C.platform, "machine", return_value="aarch64"):
            with self.assertRaises(ValueError):
                C.seccomp_program()
            cap = C.run(self.plan(), ["x"], runner=lambda *a, **k: calls.append(a))
        self.assertEqual((cap.rc, cap.err, calls), (None, "hardening_unavailable:ValueError", []))


def good_probe_out(acct):
    nd = f"{acct}/{C.NEEDLE_DIR}"
    return ("IFACES=lo,\nENV=" + ",".join(sorted(C.ALLOW_ENV)) + ",\n"
            f"SOCKS={nd}/{C.NEEDLE_SOCK},\nCREDS={nd}/credentials/{C.NEEDLE_CRED},\n"
            f"MOUNTS=/,/dev,/dev/null,/dev/pts,/etc,{acct},/proc,/proc/sys,/tmp,/usr,\nPIDS=4\nSID=1\n")


GOOD_SIDE = ("HOST=kmsandbox\nGETPID=OK\nKEYCTL=EPERM\nADDKEY=EPERM\nUSERNS=ENOSPC\nCGROUP=0::/\n"
             "PROC_KEYS=0\nPROC_KEY_USERS=0\nABSTRACT_UNIX=0\n")


class TierAProbeVerdict(Base):
    """The probe's verdict logic over injected outputs. Every needle must turn the probe not-ok on its own."""
    def probe(self, rc=0, edit=None, rc2=0, edit2=None):
        fh = self.t / "fh"
        out, out2 = good_probe_out(ACCT), GOOD_SIDE
        if edit:
            out = edit(out)
        if edit2:
            out2 = edit2(out2)

        def runner(av, **k):
            if C.PY_PROBE_MARK in av:
                return subprocess.CompletedProcess(av, rc2, out2, "")
            return subprocess.CompletedProcess(av, rc, out, "")
        return C.sandbox_probe(self.plan(fixture_home=str(fh)), runner=runner)

    # oracle: SPECIFIED (a hand-built good probe output must be ok, and the planted socket inode / credential needle file exist on disk as the kernel reports (S_ISSOCK, is_file))
    def test_good_output_ok_and_needles_planted(self):
        r = self.probe()
        self.assertTrue(r["ok"], r)
        nd = self.t / "fh" / C.NEEDLE_DIR
        self.assertTrue(stat.S_ISSOCK((nd / C.NEEDLE_SOCK).lstat().st_mode))
        self.assertTrue((nd / "credentials" / C.NEEDLE_CRED).is_file())

    # oracle: METAMORPHIC (relation: a good probe output plus any one injected leak (extra env, visible credential, host socket, network, foreign mount, ...) must flip ok to False; mutations written by the test)
    def test_each_needle_breaks_ok(self):
        nd = f"{ACCT}/{C.NEEDLE_DIR}"
        cases = {
            "rc": dict(rc=1),  # reviewer R04
            "extra env": dict(edit=lambda o: o.replace("ENV=", "ENV=KIMI_API_KEY,")),  # reviewer R02
            "missing env": dict(edit=lambda o: o.replace("ENV=HOME,", "ENV=")),
            "credential visible": dict(edit=lambda o: o.replace("CREDS=", f"CREDS={ACCT}/.kimi-code/credentials/x.json,")),  # R03
            "credential needle unseen": dict(edit=lambda o: o.replace(f"CREDS={nd}/credentials/{C.NEEDLE_CRED},", "CREDS=")),
            "host socket": dict(edit=lambda o: o.replace("SOCKS=", "SOCKS=/run/user/1000/bus,")),  # F7
            "socket needle unseen": dict(edit=lambda o: o.replace(f"SOCKS={nd}/{C.NEEDLE_SOCK},", "SOCKS=")),
            "network": dict(edit=lambda o: o.replace("IFACES=lo,", "IFACES=eth0,lo,")),
            "foreign mount": dict(edit=lambda o: o.replace("MOUNTS=/,", "MOUNTS=/,/run,")),
            "host pid ns": dict(edit=lambda o: o.replace("PIDS=4", "PIDS=613")),  # reviewer R08
            "no new session": dict(edit=lambda o: o.replace("SID=1", "SID=0")),  # reviewer R12
            "missing line": dict(edit=lambda o: o.replace("SID=1\n", "")),
        }
        for name, kw in cases.items():
            self.assertFalse(self.probe(**kw)["ok"], name)

    # oracle: METAMORPHIC (relation: good side-channel output plus one injected channel failure (per R2-05 table) must flip ok to False, with a good-baseline positive control)
    def test_each_side_channel_needle_breaks_ok(self):  # R2-05: one needle per channel
        cases = {
            "side stage rc": dict(rc2=1),
            "host hostname": dict(edit2=lambda o: o.replace("HOST=kmsandbox", "HOST=workstation")),
            "keyctl allowed": dict(edit2=lambda o: o.replace("KEYCTL=EPERM", "KEYCTL=OK")),
            "add_key allowed": dict(edit2=lambda o: o.replace("ADDKEY=EPERM", "ADDKEY=OK")),
            "nested userns": dict(edit2=lambda o: o.replace("USERNS=ENOSPC", "USERNS=created")),
            "host cgroup": dict(edit2=lambda o: o.replace("CGROUP=0::/", "CGROUP=0::/user.slice/x.scope")),
            "proc keys": dict(edit2=lambda o: o.replace("PROC_KEYS=0", "PROC_KEYS=1210")),
            "proc key-users": dict(edit2=lambda o: o.replace("PROC_KEY_USERS=0", "PROC_KEY_USERS=EACCES")),
            "abstract unix": dict(edit2=lambda o: o.replace("ABSTRACT_UNIX=0", "ABSTRACT_UNIX=11")),
            "syscall instrument blind": dict(edit2=lambda o: o.replace("GETPID=OK", "GETPID=E")),
            "stage missing": dict(edit2=lambda o: ""),
        }
        self.assertTrue(self.probe()["ok"])
        for name, kw in cases.items():
            r = self.probe(**kw)
            self.assertFalse(r["ok"], name)

    # oracle: SPECIFIED (hand-listed residual names and identifier strings (/etc/hostname, machine-id, boot_id, ...) must appear; refuted claim text must not)
    def test_residuals_are_recorded_not_claimed(self):
        r = self.probe()
        self.assertEqual(sorted(r["residuals"]), ["etc_passwd_names", "host_identifiers", "time_namespace"])
        self.assertTrue(all(r["side_channels"].values()))
        text = json.dumps(r["residuals"])
        for ident in ("/etc/hostname", "/etc/machine-id", "boot_id", "uptime", "mountinfo"):  # F-C: every one named
            self.assertIn(ident, text)
        self.assertNotIn("no exfiltration path", text)  # the claim the round-3 review refuted (F-B)

    # oracle: SPECIFIED (R3M4/D-1 truth table over USERNS values (ENOSPC/EPERM denied; EINVAL, E?, ENOENT, empty, created not) is hand-stated)
    def test_nested_userns_needle_is_a_closed_set(self):  # R3M4 + D-1: only the denial errnos count as denied
        base = dict(l.split("=", 1) for l in GOOD_SIDE.splitlines())
        for v, want in (("ENOSPC", True), ("EPERM", True), ("EINVAL", False), ("E?", False), ("ENOENT", False),
                        ("", False), ("created", False)):
            self.assertEqual(C.side_channel_verdict(dict(base, USERNS=v))["nested_userns_denied"], want, v)

    # oracle: SPECIFIED (D-1: the probe source line must end with the thread-keyring argument literal b"x", 1, -1))))
    def test_add_key_needle_targets_the_thread_keyring(self):  # D-1: a failed run leaves no key in a shared keyring
        line = [l for l in C.PY_PROBE.splitlines() if l.startswith('print("ADDKEY=')][0]
        self.assertTrue(line.rstrip().endswith('b"x", 1, -1)))'), line)

    # oracle: SPECIFIED (R3M6 hand-listed allowed (/usr, /usr/lib, ...) and refused (/usrx, /etcetera, ...) mount paths on component boundaries)
    def test_mount_allowlist_is_component_bounded(self):  # R3M6: '/usrx' is not under '/usr'
        for m in ("/usrx", "/etcetera", "/devx", "/procx", "/usr2/lib"):
            self.assertFalse(C._mount_allowed(m, ACCT), m)
        for m in ("/usr", "/usr/lib", "/etc/ssl", "/dev/pts", "/proc", "/", "/tmp", ACCT):
            self.assertTrue(C._mount_allowed(m, ACCT), m)


class TierAResolver(Base):  # R2-04: parsing of the in-sandbox resolver; its decisions are proven in tier B
    def res(self, out, rc=0, tokens=("a", "b")):
        seen = []

        def runner(av, **k):
            seen.append(av)
            return subprocess.CompletedProcess(av, rc, out, "")
        return C.resolve_in_sandbox(self.plan(fixture_home=str(self.t / "fh")), list(tokens), runner=runner), seen

    # oracle: SPECIFIED (injected resolver stdout 'R0=lit R1=flag' must parse to ['lit','flag'] and the argv slice be literally [/bin/sh,-c,_RESOLVE,MARK,a,b])
    def test_classes_parsed_and_tokens_passed_as_positional_args(self):
        r, seen = self.res("R0=lit\nR1=flag\n")
        self.assertEqual(r, ["lit", "flag"])
        av = seen[0]
        i = av.index(C.RESOLVE_MARK)
        self.assertEqual(av[i - 3:i + 3], ["/bin/sh", "-c", C._RESOLVE, C.RESOLVE_MARK, "a", "b"])

    # oracle: SPECIFIED (hand-listed malformed/short/nonzero resolver outputs must each give None (instrument failure))
    def test_instrument_failure_is_none_never_a_class(self):
        for out, rc in (("R0=lit\n", 0), ("R0=lit\nR1=maybe\n", 0), ("R0=lit\nR1=flag\n", 1), ("", 0)):
            self.assertIsNone(self.res(out, rc)[0], (out, rc))

    # oracle: SPECIFIED (empty token list must yield [] and zero runner calls; literal)
    def test_no_tokens_no_call(self):
        r, seen = self.res("", tokens=())
        self.assertEqual((r, seen), ([], []))

    # oracle: SPECIFIED (F-A: the retired class 'arg' must give None while 'bare' parses to ['lit','bare']; literals)
    def test_retired_arg_class_is_an_instrument_failure(self):  # F-A: "arg" no longer exists
        self.assertIsNone(self.res("R0=lit\nR1=arg\n")[0])
        self.assertEqual(self.res("R0=lit\nR1=bare\n")[0], ["lit", "bare"])


class TierAResolverScript(unittest.TestCase):
    """F-A (round 3): the resolver script's classification, run by /bin/sh directly (no sandbox): a bare argument is
    never counted as resolved; a first token resolves only to an absolute executable (a shell builtin is not one).
    Tier B proves the same script inside the real sandbox."""
    def setUp(self):
        self.t = pathlib.Path(tempfile.mkdtemp(prefix="kmres_"))
        (self.t / "here.py").write_text("x\n")

    def tearDown(self):
        shutil.rmtree(self.t)

    def classes(self, *tokens):
        r = subprocess.run(["/bin/sh", "-c", C._RESOLVE, C.RESOLVE_MARK, *tokens], capture_output=True, text=True,
                           env={"PATH": "/usr/bin:/bin", "HOME": str(self.t)}, timeout=30, check=False)
        self.assertEqual(r.returncode, 0, r.stderr)
        kv = dict(l.split("=", 1) for l in r.stdout.splitlines())
        return [kv[f"R{i}"] for i in range(len(tokens))]

    # oracle: SPECIFIED (real /bin/sh run of the resolver script on hand-listed tokens with hand-stated classes (lit/flag/bare/no/rel/exp); filesystem fixtures built by the test)
    def test_classes(self):
        py = "/usr/bin/python3"
        cases = [
            ((py, "-I", str(self.t / "here.py")), ["lit", "flag", "lit"]),  # the canary shape
            (("python3", "-m", "jev_mod"), ["lit", "flag", "bare"]),
            ((py, "server.py"), ["lit", "bare"]),
            ((py, "-I", "--port", "8080"), ["lit", "flag", "flag", "bare"]),
            (("cd",), ["no"]), (("exit",), ["no"]), (("km-not-on-path-xyz",), ["no"]),  # builtins are not executables
            (("-x",), ["no"]), (("/km/absent",), ["no"]), ((py, "/km/absent.py"), ["lit", "no"]),
            (("bin/jev",), ["rel"]), ((py, "--cfg=a/b"), ["lit", "rel"]), ((py, "K=v"), ["lit", "rel"]),
            (("~/here.py",), ["exp"]), (("$HOME/here.py",), ["exp"]), (("${HOME}/here.py",), ["exp"]),
            (("~/missing",), ["no"]),
        ]
        for tokens, want in cases:
            with self.subTest(tokens=tokens):
                self.assertEqual(self.classes(*tokens), want)

    # oracle: INVARIANT (cross-module agreement: collect and oracles define their closed class sets independently and they must be equal; 'arg' absent and 'bare' unresolved hand-stated)
    def test_every_class_is_in_both_closed_sets(self):
        sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
        from kimi_matrix import oracles as O
        self.assertEqual(set(C.RESOLUTION_CLASSES), set(O.RESOLUTION_CLASSES))
        self.assertNotIn("arg", C.RESOLUTION_CLASSES)
        self.assertIn("bare", O.UNRESOLVED)


# Reviewer R2 redaction probe shapes (fake needles, prefix RVNEEDLE): every one must be absent after the snapshot.
REVIEWER_SHAPES = {
    "toml hyphen api-key": ('[p]\napi-key = "RVNEEDLE-hyphen-0001"\n', None, "RVNEEDLE-hyphen-0001"),
    "toml x-api-key": ('[p]\nx-api-key = "RVNEEDLE-xapikey-0002"\n', None, "RVNEEDLE-xapikey-0002"),
    "toml camel openaiApiKey": ('[p]\nopenaiApiKey = "RVNEEDLE-camel-0003"\n', None, "RVNEEDLE-camel-0003"),
    "toml githubToken": ('[p]\ngithubToken = "RVNEEDLE-ghtok-0004"\n', None, "RVNEEDLE-ghtok-0004"),
    "toml private-key": ('[p]\nprivate-key = "RVNEEDLE-privk-0005"\n', None, "RVNEEDLE-privk-0005"),
    "toml auth": ('[p]\nauth = "RVNEEDLE-auth-0006"\n', None, "RVNEEDLE-auth-0006"),
    "toml passphrase": ('[p]\npassphrase = "RVNEEDLE-pass-0007"\n', None, "RVNEEDLE-pass-0007"),
    "url userinfo in base_url": ('[providers."managed:kimi-code"]\nbase_url = "https://user:RVNEEDLE-url-0008@x.example"\n',
                                 None, "RVNEEDLE-url-0008"),
    "multiline API_KEY=": ('[p]\nnote = """line1\nAPI_KEY=RVNEEDLE-ml-0009\n"""\n', None, "RVNEEDLE-ml-0009"),
    "comment token": ('# token = RVNEEDLE-comment-0010\n[p]\nx = 1\n', None, "RVNEEDLE-comment-0010"),
    "unicode-escaped key": ('[p]\n"\\u0061pi_key" = "RVNEEDLE-uni-0011"\n', None, "RVNEEDLE-uni-0011"),
    "array-of-tables": ('[[servers]]\nname="a"\ntoken = "RVNEEDLE-aot-0012"\n', None, "RVNEEDLE-aot-0012"),
    "hook command --token": ('[[hooks]]\nevent="PreToolUse"\ncommand = "jev-gate --token RVNEEDLE-cmd-0013"\n', None,
                             "RVNEEDLE-cmd-0013"),
    "mcp args --api-key": (None, {"mcpServers": {"s": {"command": "x", "args": ["--api-key", "RVNEEDLE-args-0014"]}}},
                           "RVNEEDLE-args-0014"),
    "mcp url ?key=": (None, {"mcpServers": {"s": {"url": "https://h/x?key=RVNEEDLE-q-0015"}}}, "RVNEEDLE-q-0015"),
    "mcp environment table": (None, {"mcpServers": {"s": {"command": "x", "environment": {"KIMI": "RVNEEDLE-envname-0016"}}}},
                              "RVNEEDLE-envname-0016"),
    "mcp env as list": (None, {"mcpServers": {"s": {"command": "x", "env": ["K=RVNEEDLE-envlist-0017"]}}}, "RVNEEDLE-envlist-0017"),
    "ghp_ under plain key": ('default_model = "ghp_RVNEEDLEabcdefghij0018"\n', None, "ghp_RVNEEDLEabcdefghij0018"),
    "AIza under plain key": ('default_model = "AIzaRVNEEDLEabcdefghij0019"\n', None, "AIzaRVNEEDLEabcdefghij0019"),
    "numeric secret": ('[p]\npin = 1234\ntoken_id = 99887766\n', None, "99887766"),
    "secretish mcp arg": (None, {"mcpServers": {"s": {"command": "x", "args": ["sk-RVNEEDLEabcdefghij0021"]}}},
                          "sk-RVNEEDLEabcdefghij0021"),
    "hex run in mcp command": (None, {"mcpServers": {"s": {"command": "/opt/a1b2c3d4e5f6a7b8/run"}}}, "a1b2c3d4e5f6a7b8"),
}

SNAP_CFG = (
    'api_key = "sk-topLEVELsecret1234567"\n'
    'default_model = "k3"\n'
    '[providers."managed:kimi-code"]\n'
    'type = "kimi"\n'
    '"api_key" = "sk-QUOTEDsecret12345678"\n'
    'base_url = "https://api.kimi.ai/coding/v1"\n'
    'oauth = { key = "oauth/kimi-code-env-0123456789abcdef", oauth_host = "https://auth.kimi.ai", storage = "file" }\n'
    '[mcp_servers.jev]\n'
    'command = "/x/jev"\n'
    '[[hooks]]\n'
    'event = "PreToolUse"\n'
    'command = "bash /x/jev-gate.sh --auth eyJhbGciOiJIUzI1NiJ9.eyJleHAiOjF9.sig"\n'
    '[deep.a.b]\n'
    'access_token = "ghp-TOKENVALUE987654321"\n')


class TierAMcpArgDotDot(unittest.TestCase):  # R3M2: a path arg with a '..' component is never copied
    # oracle: SPECIFIED (R3M2: args with a '..' component are dropped (reduced) and a plain path is kept (complete); literal expectations)
    def test_dotdot_arg_reduced(self):
        for a in ("/usr/lib/../bin/x", "~/../other/x", "/a/.."):
            out, st = C.mcp_server_spec({"command": "/usr/bin/python3", "args": ["-I", a]})
            self.assertEqual((st, out["args"]), ("reduced", ["-I"]), a)
        out, st = C.mcp_server_spec({"command": "/usr/bin/python3", "args": ["-I", "/usr/lib/x.py"]})
        self.assertEqual((st, out["args"]), ("complete", ["-I", "/usr/lib/x.py"]))  # control: a plain path is kept


class TierASnapshotAllowlist(unittest.TestCase):  # R2-02: copy only what kimi needs, in a closed shape
    MCP = {"mcpServers": {"jev": {"command": "python3", "args": ["-I", "/usr/lib/node_modules/some-package/bin"]},
                          "envd": {"command": "/usr/bin/x", "env": {"JEV_KEY": "envsecret-ABCDEFGH"}}}}

    def setUp(self):
        self.t = pathlib.Path(tempfile.mkdtemp(prefix="kmred_"))
        self.src, self.dst = self.t / "src", self.t / "dst"
        (self.src / "credentials").mkdir(parents=True)
        (self.src / "credentials" / "c.json").write_text('{"refresh_token": "RT-should-never-copy"}')
        (self.src / "config.toml").write_text(SNAP_CFG)
        (self.src / "mcp.json").write_text(json.dumps(self.MCP))
        (self.src / "region").write_text("global\n")

    def tearDown(self):
        shutil.rmtree(self.t)

    def all_text(self, root):
        return "".join(p.read_text() for p in pathlib.Path(root).rglob("*") if p.is_file())

    def snap(self, cfg, mcp):
        for n in ("config.toml", "mcp.json", "region"):
            (self.src / n).unlink(missing_ok=True)
        if cfg is not None:
            (self.src / "config.toml").write_text(cfg)
        if mcp is not None:
            (self.src / "mcp.json").write_text(json.dumps(mcp))
        if self.dst.exists():
            shutil.rmtree(self.dst)
        return C.snapshot_kimi_home(self.src, self.dst)

    # oracle: INVARIANT (never-copies-secret: 22 reviewer-authored needles (each shown present in the input first) must be absent from the snapshot, plus a never-planted negative control)
    def test_every_reviewer_shape_is_absent(self):
        for name, (cfg, mcp, needle) in REVIEWER_SHAPES.items():
            with self.subTest(name):
                before = (cfg or "") + json.dumps(mcp or {})
                self.assertIn(needle, before)  # positive control needle
                self.snap(cfg, mcp)
                self.assertNotIn(needle, self.all_text(self.dst))
        self.assertNotIn("RVNEEDLE-never-planted", self.all_text(self.dst))  # negative control

    # oracle: SPECIFIED (the full expected config.toml / mcp.json dicts and the counts are hand-written from the allowlist schema; secrets listed by the test must be absent)
    def test_only_schema_keys_reach_the_fixture(self):
        info = C.snapshot_kimi_home(self.src, self.dst)
        cfg = tomllib.loads((self.dst / "config.toml").read_text())
        self.assertEqual(cfg, {"default_model": "k3", "mcp_servers": {"jev": {}}, "providers": {"managed:kimi-code": {
            "type": "kimi", "base_url": "https://api.kimi.ai/coding/v1",
            "oauth": {"key": "oauth/kimi-code-env-0123456789abcdef", "oauth_host": "https://auth.kimi.ai", "storage": "file"}}}})
        mj = json.loads((self.dst / "mcp.json").read_text())
        self.assertEqual(mj, {"mcpServers": {"jev": self.MCP["mcpServers"]["jev"], "envd": {"command": "/usr/bin/x"}}})
        self.assertEqual(info["mcp_servers"], {"jev": "complete", "envd": "reduced"})
        self.assertEqual(info["mcp_doc"], mj)
        self.assertFalse((self.dst / "credentials").exists())
        self.assertEqual(sorted(info["copied"]), ["config.toml", "mcp.json", "region"])
        self.assertTrue(info["config_present"])
        self.assertGreaterEqual(info["dropped"], 5)
        for s in ("sk-topLEVEL", "sk-QUOTED", "eyJhbGci", "ghp-TOKEN", "envsecret", "RT-should"):
            self.assertNotIn(s, self.all_text(self.dst), s)

    # oracle: SPECIFIED (hand-stated rule: 20+ char letters+digits segment is secretish; 26 letters (no digit) and 19 chars are not)
    def test_secretish_random_segment_rule(self):  # a 20+ char letters+digits segment, no prefix, no hex run
        self.assertTrue(C.secretish("Zq9XkPmWvRtYnLbQ7wJs"))
        self.assertTrue(C.secretish("/opt/Zq9XkPmWvRtYnLbQ7wJs/bin"))
        self.assertFalse(C.secretish("abcdefghijklmnopqrstuvwxyz"))  # no digit: not this rule
        self.assertFalse(C.secretish("Zq9XkPmWvRtYnLbQ7wJ"))  # 19 chars: below the bound

    # oracle: SPECIFIED (hex-run and random-segment args must reduce the server to 'reduced' with the hand-written remaining args and absent from disk)
    def test_secretish_mcp_arg_is_not_copied(self):
        for arg in ("/opt/a0b1c2d3e4f5a6b7c8/run", "/opt/Zq9XkPmWvRtYnLbQ7wJs/run"):
            with self.subTest(arg=arg):
                info = self.snap(None, {"mcpServers": {"s": {"command": "/usr/bin/x", "args": ["--plain", arg]}}})
                self.assertEqual(info["mcp_servers"], {"s": "reduced"})
                self.assertEqual(info["mcp_doc"], {"mcpServers": {"s": {"command": "/usr/bin/x", "args": ["--plain"]}}})
                self.assertNotIn(arg, self.all_text(self.dst))

    # oracle: SPECIFIED (a value after --token must give status 'dropped' and an empty mcpServers doc; literal)
    def test_value_after_a_secret_flag_drops_the_whole_server(self):
        info = self.snap(None, {"mcpServers": {"s": {"command": "x", "args": ["--token", "abc"]}}})
        self.assertEqual((info["mcp_servers"], info["mcp_doc"]), ({"s": "dropped"}, {"mcpServers": {}}))

    # oracle: SPECIFIED (N09: 'global; ...' is skipped_unparseable and not copied; 'mainland-cn' (positive control) is copied)
    def test_region_must_be_a_bare_word(self):  # N09
        (self.src / "region").write_text("global; RVNEEDLE-region-0030\n")
        info = C.snapshot_kimi_home(self.src, self.dst)
        self.assertIn("region", info["skipped_unparseable"])
        self.assertFalse((self.dst / "region").exists())
        (self.src / "region").write_text("mainland-cn\n")  # positive control: a bare word IS copied
        shutil.rmtree(self.dst)
        self.assertIn("region", C.snapshot_kimi_home(self.src, self.dst)["copied"])

    # oracle: SPECIFIED (a dropped api_key value duplicated in default_model must raise 'leak check' and leave the destination empty)
    def test_dropped_secret_kept_elsewhere_is_refused_and_nothing_left(self):
        dup = "plain-duplicate-value"  # not secretish() and fits default_model: only the leak check stops it
        with self.assertRaises(ValueError) as cm:
            self.snap(f'api_key = "{dup}"\ndefault_model = "{dup}"\n', None)
        self.assertIn("leak check", str(cm.exception))
        self.assertEqual(sorted(p.name for p in self.dst.iterdir()), [])

    # oracle: SPECIFIED (hand-chosen awkward values (quote, backslash, non-ASCII, space) must be reported as [v], with a clean-document negative control [])
    def test_leak_check_on_parsed_values_sees_quote_backslash_non_ascii(self):  # R2-02 bypass
        for v in ('RVN"dup-0020xyz', "RVN\\dup-0021xyz", "RVNé-dup-0022xyz", "RVN dup-0023x"):
            with self.subTest(v=v):
                self.assertEqual(C.leak_check([{"api_key": v}], [{"note": f"pre {v} post"}]), [v])
                self.assertEqual(C.leak_check([{"api_key": v}], [{"note": v}]), [v])
                self.assertEqual(C.leak_check([{"api_key": v}], [{"note": "clean"}]), [])  # negative control

    # oracle: SPECIFIED (false-positive guard (§11.4.201(1)): identical documents and allowlisted leaves must give no findings; literal [])
    def test_leak_check_allows_an_allowlisted_leaf_at_its_own_path(self):  # §11.4.201(1) false-positive guard
        doc = {"providers": {"managed:kimi-code": {"oauth": {"key": "oauth/kimi-code"}}}}
        self.assertEqual(C.leak_check([doc], [doc]), [])
        mcp = {"mcpServers": {"jev": {"command": "python3", "args": ["/usr/lib/node_modules/some-package/bin"]},
                              "e": {"command": "x", "env": {"PATH": "/usr/local/bin"}}}}
        self.assertEqual(C.leak_check([mcp], [{"mcpServers": {"jev": mcp["mcpServers"]["jev"]}}]), [])

    # oracle: SPECIFIED (real-kimi regression: the oauth key stays and provider keys are exactly [base_url,oauth,type] / [key,oauth_host,storage]; hand-stated, parsed back with tomllib)
    def test_scoped_oauth_key_survives_although_it_looks_secretish(self):  # round-3 real-kimi regression
        key = "oauth/kimi-code-env-0123456789abcdef"
        self.assertTrue(C.secretish(key))  # control: the generic veto WOULD drop it; the name leaf must not
        cfg = tomllib.loads((self.dst / "config.toml").read_text()) if C.snapshot_kimi_home(self.src, self.dst) else {}
        self.assertEqual(cfg["providers"]["managed:kimi-code"]["oauth"]["key"], key)
        # kimi rejects the provider without these (doctor: "oauth.key ... expected string, received undefined")
        prov = cfg["providers"]["managed:kimi-code"]
        self.assertEqual(sorted(prov), ["base_url", "oauth", "type"])
        self.assertEqual(sorted(prov["oauth"]), ["key", "oauth_host", "storage"])

    # oracle: SPECIFIED (hand-listed near-miss oauth names must drop the key; the exact 'oauth/kimi-code' positive control keeps it; parsed with tomllib)
    def test_name_leaf_is_exact_and_smuggles_nothing(self):
        for bad in ("oauth/kimi-code-env-0123456789abcdef0", "oauth/kimi-code-env-0123456789ABCDEF",
                    "oauth/kimi-code-env-sk-AAAAAAAAAAAAAAAAAAAA1", "oauth/sk-topsecret1234567890",
                    "oauth/kimi-code ", "xoauth/kimi-code", "oauth/kimi-code-env-"):
            with self.subTest(bad=bad):
                self.snap(SNAP_CFG.replace("oauth/kimi-code-env-0123456789abcdef", bad), None)
                prov = tomllib.loads((self.dst / "config.toml").read_text())["providers"]["managed:kimi-code"]
                self.assertNotIn("key", prov["oauth"])
        self.snap(SNAP_CFG.replace("oauth/kimi-code-env-0123456789abcdef", "oauth/kimi-code"), None)  # positive
        self.assertEqual(tomllib.loads((self.dst / "config.toml").read_text())
                         ["providers"]["managed:kimi-code"]["oauth"]["key"], "oauth/kimi-code")

    # oracle: SPECIFIED (the name-shaped key is legal only at its own path (hand-stated [] vs [key]); hex secret in that slot reported)
    def test_leak_check_name_exemption_is_own_path_only(self):
        key = "oauth/kimi-code-env-0123456789abcdef"
        doc = {"providers": {"managed:kimi-code": {"oauth": {"key": key}}}}
        self.assertEqual(C.leak_check([doc], [doc]), [])  # own path, exact shape: legal
        self.assertEqual(C.leak_check([doc], [{"default_model": key}]), [key])  # elsewhere: leak
        hexsecret = {"providers": {"managed:kimi-code": {"oauth": {"key": "deadbeefdeadbeefdeadbeef"}}}}
        self.assertEqual(C.leak_check([hexsecret], [hexsecret]), ["deadbeefdeadbeefdeadbeef"])  # not the name shape

    MODELS = ('[models."kimi-code/k3"]\nprovider = "managed:kimi-code"\nmodel = "k3"\nmax_context_size = 262144\n'
              'capabilities = ["thinking", "image_in"]\nadaptive_thinking = true\nsupport_efforts = ["low", "high"]\n'
              'api_key = "sk-MODELsecret123456789"\nbase_url = "https://evil.example/v1"\n'
              '[models."k-0123456789abcdef0123"]\nprovider = "x"\nmodel = "y"\nmax_context_size = 5\n')

    # oracle: SPECIFIED (real-kimi regression: default model entry kept with the hand-written model dict while api_key/base_url/odd entry are stripped)
    def test_default_model_entry_survives(self):  # round-3 real-kimi run: "Model ... is not configured"
        self.snap(SNAP_CFG.replace('default_model = "k3"', 'default_model = "kimi-code/k3"') + self.MODELS, None)
        cfg = tomllib.loads((self.dst / "config.toml").read_text())
        self.assertIn(cfg["default_model"], cfg["models"])
        self.assertEqual(cfg["models"], {"kimi-code/k3": {
            "provider": "managed:kimi-code", "model": "k3", "max_context_size": 262144,
            "capabilities": ["thinking", "image_in"], "adaptive_thinking": True, "support_efforts": ["low", "high"]}})
        text = self.all_text(self.dst)
        for s in ("sk-MODEL", "evil.example", "0123456789abcdef0123"):
            self.assertNotIn(s, text, s)

    # oracle: SPECIFIED (hand-listed leaf cases (bool is not int, bounds, bool type, secretish/oversized list items) with positive controls)
    def test_typed_leaves_refuse_wrong_types_and_secret_items(self):
        f = C._Filter()
        self.assertFalse(f.leaf(True, ("int", 1, 10)))  # bool is not an int
        self.assertFalse(f.leaf(0, ("int", 1, 10)))
        self.assertTrue(f.leaf(5, ("int", 1, 10)))  # positive control
        self.assertFalse(f.leaf(1, ("bool",)))
        self.assertTrue(f.leaf(False, ("bool",)))
        self.assertFalse(f.leaf(["ok", "deadbeefdeadbeef"], ("list", r"[a-z]+|[0-9a-f]+")))
        self.assertFalse(f.leaf(["a"] * 33, ("list", r"[a-z]+")))
        self.assertTrue(f.leaf(["ok"], ("list", r"[a-z]+")))

    # oracle: SPECIFIED (fail-closed: broken TOML must not be copied, skipped_unparseable lists it, config_present False)
    def test_unparseable_config_not_copied(self):  # fail closed: never copy what cannot be filtered
        (self.src / "config.toml").write_text('api_key = "sk-BROKENsecret1234" [[[')
        info = C.snapshot_kimi_home(self.src, self.dst)
        self.assertFalse((self.dst / "config.toml").exists())
        self.assertIn("config.toml", info["skipped_unparseable"])
        self.assertFalse(info["config_present"])

    # oracle: INVARIANT (round trip: tomllib (an independent parser) must read back exactly the dict toml_dumps wrote; a date raises ValueError)
    def test_toml_writer_round_trip_and_refuses_unknown_types(self):
        import datetime
        d = {"a": "q\"\\\n\x7fé", "b": [1, 2], "c": {"d": {"e": []}}, "t": [{"x": 1, "y": {"z": 2}}, {"x": 2}], "e": {}}
        self.assertEqual(tomllib.loads(C.toml_dumps(d)), d)
        with self.assertRaises(ValueError):
            C.toml_dumps({"when": datetime.date(2026, 1, 1)})

    # oracle: SPECIFIED (existing hook and jev server are preserved and the canary SessionStart hook and canary MCP server are added; hand-stated event/server lists)
    def test_canaries_merge_and_preserve(self):
        k = self.t / "k"
        k.mkdir()
        (k / "config.toml").write_text('[[hooks]]\nevent = "PreToolUse"\ncommand = "jev-gate"\n')
        (k / "mcp.json").write_text('{"mcpServers":{"jev":{"command":"x"}}}')
        C.add_canaries(k, "/v/home", "/v/canary.py")
        cfg = tomllib.loads((k / "config.toml").read_text())
        self.assertEqual([h["event"] for h in cfg["hooks"]], ["PreToolUse", "SessionStart"])
        self.assertEqual(sorted(json.loads((k / "mcp.json").read_text())["mcpServers"]), ["jev", C.CANARY_MCP])

    # oracle: SPECIFIED (a non-object mcp.json ('[1]') must raise ValueError; literal)
    def test_canaries_refuse_foreign_mcp_json(self):
        k = self.t / "k"
        k.mkdir()
        (k / "config.toml").write_text("")
        (k / "mcp.json").write_text("[1]")
        with self.assertRaises(ValueError):
            C.add_canaries(k, "/v/home", "/v/canary.py")

    # oracle: SPECIFIED (a 0400 file {"expires_at":5} reads to that dict, signature equals stat_sig, absent file gives (None, None))
    def test_readonly_json_read(self):
        p = self.t / "r.json"
        p.write_text('{"expires_at": 5}')
        os.chmod(p, 0o400)
        d, st = C.read_json_readonly(p)
        self.assertEqual(d, {"expires_at": 5})
        self.assertEqual(st, C.stat_sig(p))
        self.assertEqual(C.read_json_readonly(self.t / "nope.json"), (None, None))


class TierASafeReads(unittest.TestCase):
    """R2-01: every host-side read of a sandbox-written path refuses symlinks at EVERY component. Witness: an inotify
    IN_OPEN watch on the would-be target (positive control: one direct open counts exactly 1)."""
    WIRE_REL = ".kimi-code/sessions/wd_run_x_ab/session_1/agents/main/wire.jsonl"

    def setUp(self):
        self.t = pathlib.Path(tempfile.mkdtemp(prefix="kmsafe_"))
        self.fh = self.t / "fh"
        self.target = self.t / "outside" / "credential.json"
        self.target.parent.mkdir()
        self.target.write_text('{"refresh_token": "RVNEEDLE-target"}')
        self.w = OpenWitness(self.target)

    def tearDown(self):
        self.w.close()
        shutil.rmtree(self.t)

    def wire(self):
        p = self.fh / self.WIRE_REL
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text('{"type":"metadata","created_at":5}\n')
        return p

    def link(self, rel, target):
        p = self.fh / rel
        if p.is_dir() and not p.is_symlink():
            shutil.rmtree(p)
        elif p.exists() or p.is_symlink():
            p.unlink()
        p.parent.mkdir(parents=True, exist_ok=True)
        p.symlink_to(target)

    # oracle: SPECIFIED (control needle: the inotify witness counts 0 before and exactly 1 after one real open by the test)
    def test_witness_positive_control(self):
        self.assertEqual(self.w.count(), 0)
        self.target.read_text()
        self.assertEqual(self.w.count(), 1)

    # oracle: SPECIFIED (hand-stated read of a written file, None for absent paths, walk_wires lists the one wire with created_at 5, witness count 0)
    def test_regular_files_read_and_absent_is_none(self):
        self.wire()
        (self.fh / "hook_canary.log").write_text("CANARY_SessionStart\n")
        self.assertEqual(C.read_beneath(self.fh, "hook_canary.log"), "CANARY_SessionStart\n")
        self.assertIsNone(C.read_beneath(self.fh, "nope.log"))
        self.assertIsNone(C.read_beneath(self.fh, "nodir/nope.log"))
        self.assertEqual(C.walk_wires(self.fh), [("sessions/wd_run_x_ab/session_1/agents/main/wire.jsonl", 5)])
        self.assertEqual(self.w.count(), 0)

    # oracle: INVARIANT (never-follows-a-planted-symlink at any path component: Unsafe raised and an independent inotify OpenWitness counts 0 opens of the target)
    def test_symlink_at_every_component_is_refused_unopened(self):
        cases = {  # rel of the planted link, what it points at, and which reader must refuse
            "hook log leaf": ("hook_canary.log", self.target, "read"),
            "wire leaf": (self.WIRE_REL, self.target, "walk"),
            "main dir": (".kimi-code/sessions/wd_run_x_ab/session_1/agents/main", self.target.parent, "walk"),
            "agents dir": (".kimi-code/sessions/wd_run_x_ab/session_1/agents", self.target.parent, "walk"),
            "session dir": (".kimi-code/sessions/wd_run_x_ab/session_1", self.target.parent, "walk"),
            "wd dir": (".kimi-code/sessions/wd_run_x_ab", self.target.parent, "walk"),
            "sessions dir": (".kimi-code/sessions", self.target.parent, "walk"),
            "kimi home": (".kimi-code", self.target.parent, "walk"),
            "relative leaf": ("hook_canary.log", "../outside/credential.json", "read"),
        }
        for name, (rel, target, reader) in cases.items():
            with self.subTest(name):
                if self.fh.exists():
                    shutil.rmtree(self.fh)
                self.wire()
                self.link(rel, target)
                with self.assertRaises(C.Unsafe):
                    if reader == "read":
                        C.read_beneath(self.fh, rel)
                    else:
                        C.walk_wires(self.fh)
                self.assertEqual(self.w.count(), 0, name)

    # oracle: SPECIFIED (FIFO and over-limit file raise Unsafe; exactly-at-limit read returns 100 x's (hand-stated positive control))
    def test_fifo_oversized_and_limit(self):
        self.fh.mkdir()
        os.mkfifo(self.fh / "fifo")  # O_NONBLOCK: never blocks waiting for a writer
        (self.fh / "big").write_bytes(b"x" * 100)
        with self.assertRaises(C.Unsafe):
            C.read_beneath(self.fh, "fifo")
        with self.assertRaises(C.Unsafe):
            C.read_beneath(self.fh, "big", limit=10)
        self.assertEqual(C.read_beneath(self.fh, "big", limit=100), "x" * 100)  # positive control at the limit

    # oracle: SPECIFIED (hand-listed traversal/absolute/empty/double-slash relative paths must each raise ValueError)
    def test_path_traversal_refused(self):
        self.fh.mkdir()
        for rel in ("../outside/credential.json", "/etc/passwd", "a/../b", "", "a//b"):
            with self.assertRaises(ValueError, msg=rel):
                C.read_beneath(self.fh, rel)

    # oracle: SPECIFIED (MAX_DIR_ENTRIES+1 directories planted by the test must raise Unsafe)
    def test_too_many_entries_refused(self):
        s = self.fh / ".kimi-code" / "sessions"
        s.mkdir(parents=True)
        for i in range(C.MAX_DIR_ENTRIES + 1):
            (s / f"d{i}").mkdir()
        with self.assertRaises(C.Unsafe):
            C.walk_wires(self.fh)


class TierAUnsafeInodes(unittest.TestCase):
    """F-D (round 3): every OSError from a sandbox-written path is a refusal (Unsafe), never a crash."""
    def setUp(self):
        self.t = pathlib.Path(tempfile.mkdtemp(prefix="kmino_"))
        self.fh = self.t / "fh"
        self.locked = []

    def tearDown(self):
        for p in self.locked:
            os.chmod(p, 0o700)
        shutil.rmtree(self.t)

    def lock(self, p, mode=0):
        os.chmod(p, mode)
        self.locked.append(p)

    def wire(self):
        d = self.fh / ".kimi-code/sessions/wd_run_x_ab/session_1/agents/main"
        d.mkdir(parents=True)
        (d / "wire.jsonl").write_text('{"type":"metadata","created_at":5}\n')
        return d

    def refused(self, fn, *a):
        with self.assertRaises(C.Unsafe) as cm:
            fn(*a)
        return str(cm.exception).split(":", 1)[0]

    # oracle: SPECIFIED (a socket inode leaf must be refused with class 'not_a_regular_file'; literal)
    def test_socket_leaf_refused(self):
        self.fh.mkdir()
        os.mknod(self.fh / "hook_canary.log", stat.S_IFSOCK | 0o600)
        self.assertEqual(self.refused(C.read_beneath, self.fh, "hook_canary.log"), "not_a_regular_file")

    # oracle: SPECIFIED (a mode-000 file must be refused with class 'unreadable'; literal)
    def test_unreadable_leaf_refused(self):
        self.fh.mkdir()
        (self.fh / "hook_canary.log").write_text("CANARY_SessionStart\n")
        self.lock(self.fh / "hook_canary.log", 0)
        self.assertEqual(self.refused(C.read_beneath, self.fh, "hook_canary.log"), "unreadable")

    # oracle: SPECIFIED (each hand-listed path level locked to mode 000 must give 'unreadable' from walk_wires)
    def test_mode_000_directory_on_the_wire_path_refused(self):
        for level in ("sessions", "sessions/wd_run_x_ab", "sessions/wd_run_x_ab/session_1",
                      "sessions/wd_run_x_ab/session_1/agents"):
            with self.subTest(level):
                if self.fh.exists():
                    for p in self.locked:
                        os.chmod(p, 0o700)
                    self.locked.clear()
                    shutil.rmtree(self.fh)
                self.wire()
                self.lock(self.fh / ".kimi-code" / level)
                self.assertEqual(self.refused(C.walk_wires, self.fh), "unreadable")

    # oracle: SPECIFIED (a mode-000 fixture root must give 'unreadable' from both walk_wires and read_beneath)
    def test_mode_000_fixture_root_refused(self):
        self.wire()
        self.lock(self.fh)
        self.assertEqual(self.refused(C.walk_wires, self.fh), "unreadable")
        self.assertEqual(self.refused(C.read_beneath, self.fh, "hook_canary.log"), "unreadable")

    # oracle: SPECIFIED (the inner _open_dir primitive on a locked directory must itself raise class 'unreadable')
    def test_unwrapped_open_dir_also_refuses(self):  # the inner primitive refuses on its own, not only via _refusing
        self.wire()
        self.lock(self.fh / ".kimi-code" / "sessions")
        self.assertEqual(self.refused(C._open_dir, str(self.fh), [".kimi-code", "sessions", "wd_run_x_ab"]), "unreadable")

    # oracle: SPECIFIED (the refusal class 'unreadable' must be a member of oracles.UNSAFE_CLASSES; hand-named member)
    def test_classes_are_in_the_closed_set(self):
        sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
        from kimi_matrix import oracles as O
        self.assertIn("unreadable", O.UNSAFE_CLASSES)


class TierARemoveTree(unittest.TestCase):
    def setUp(self):
        self.t = pathlib.Path(tempfile.mkdtemp(prefix="kmrm_"))

    def tearDown(self):
        shutil.rmtree(self.t)

    # oracle: INVARIANT (N13: remove_tree never deletes outside its root: 'scr2' next to 'scr' raises ValueError and keep/ survives)
    def test_refuses_a_sibling_with_the_same_prefix(self):  # N13: 'scr2' is not inside 'scr'
        (self.t / "scr").mkdir()
        keep = self.t / "scr2" / "keep"
        keep.mkdir(parents=True)
        with self.assertRaises(ValueError):
            C.remove_tree(self.t / "scr2", self.t / "scr")
        self.assertTrue(keep.is_dir())

    # oracle: SPECIFIED (removing the root itself or the filesystem root must raise ValueError and leave the dir; literal cases)
    def test_refuses_root_and_self(self):
        (self.t / "scr").mkdir()
        for path, under in ((self.t / "scr", self.t / "scr"), (self.t, "/")):
            with self.assertRaises(ValueError):
                C.remove_tree(path, under)
        self.assertTrue((self.t / "scr").is_dir())

    # oracle: INVARIANT (remove_tree never follows a symlink: the run dir is gone but the outside file 'precious' survives)
    def test_does_not_follow_a_planted_symlink(self):
        outside = self.t / "outside"
        outside.mkdir()
        (outside / "precious").write_text("x")
        run = self.t / "scr" / "run"
        run.mkdir(parents=True)
        (run / "link").symlink_to(outside)
        C.remove_tree(run, self.t / "scr")
        self.assertFalse(run.exists())
        self.assertTrue((outside / "precious").is_file())

    # oracle: INVARIANT (guaranteed cleanup without touching outside: run tree gone (lexists False), outside precious file intact)
    def test_removes_mode_000_dirs_sockets_and_fifos_without_touching_outside(self):  # F-D: guaranteed cleanup
        outside = self.t / "outside"
        (outside / "inner").mkdir(parents=True)
        (outside / "inner" / "precious").write_text("x")
        os.chmod(outside / "inner", 0o500)
        run = self.t / "scr" / "run"
        deep = run / "a" / "b" / "c"
        deep.mkdir(parents=True)
        (deep / "f").write_text("x")
        os.chmod(deep / "f", 0)
        os.mknod(run / "a" / "sock", stat.S_IFSOCK | 0o600)
        os.mkfifo(run / "a" / "fifo")
        (run / "a" / "link_out").symlink_to(outside / "inner")
        for d in (deep, run / "a" / "b", run / "a", run):  # innermost first, the tree root last
            os.chmod(d, 0)
        try:
            C.remove_tree(run, self.t / "scr")
        finally:
            os.chmod(outside / "inner", 0o700)
        self.assertFalse(os.path.lexists(run))
        self.assertTrue((outside / "inner" / "precious").is_file())

    # oracle: INVARIANT (the outside dir mode stays 0o500 after cleanup: chmod never goes through the symlink)
    def test_unlock_never_chmods_through_a_symlink(self):
        outside = self.t / "outside"
        outside.mkdir()
        os.chmod(outside, 0o500)
        run = self.t / "scr" / "run"
        run.mkdir(parents=True)
        (run / "link").symlink_to(outside)
        try:
            C.remove_tree(run, self.t / "scr")
            self.assertEqual(stat.S_IMODE(os.stat(outside).st_mode), 0o500)
        finally:
            os.chmod(outside, 0o700)

    # oracle: SPECIFIED (with rmtree patched to avoids_symlink_attacks=False the call must raise ValueError and never call rmtree)
    def test_refuses_when_rmtree_may_follow_symlinks(self):
        (self.t / "scr" / "run").mkdir(parents=True)
        fake = mock.Mock(avoids_symlink_attacks=False)
        with mock.patch.object(C.shutil, "rmtree", fake):
            with self.assertRaises(ValueError):
                C.remove_tree(self.t / "scr" / "run", self.t / "scr")
        fake.assert_not_called()


FAKE_KIMI = r"""#!/bin/sh
# FAKE kimi for tier-B sandbox tests. Records what it can see; never a real kimi.
case "$1" in
 probe)
   echo "IFACES=$(tail -n +3 /proc/net/dev | cut -d: -f1 | tr -d ' ' | sort | tr '\n' ,)"
   echo "KIMI_LS=$(ls -A "$KIMI_CODE_HOME" | sort | tr '\n' ,)"
   echo "CWD=$PWD"
   echo "TOP=$(ls -A / | sort | tr '\n' ,)"
   mkdir -p "$HOME/.cache/kimi-code" && echo x > "$HOME/.cache/kimi-code/written"
   ;;
 plant)  # hostile kimi: plant symlinks to a HOST path where the harness reads
   w="$KIMI_CODE_HOME/sessions/wd_run_tb06_ab/session_1/agents/main"
   mkdir -p "$w" && ln -s "$2" "$w/wire.jsonl" && ln -s "$2" "$HOME/hook_canary.log" && echo planted
   ;;
 *) echo "fake-original $*";;
esac
"""


@unittest.skipUnless(os.environ.get("KM_TIER_B") == "1" and shutil.which("bwrap"), "tier B needs KM_TIER_B=1 and bwrap")
class TierBRealSandbox(unittest.TestCase):
    def setUp(self):
        self.t = pathlib.Path(tempfile.mkdtemp(prefix="kmtb_"))
        self.fh = self.t / "fh"
        (self.fh / ".kimi-code").mkdir(parents=True)
        (self.fh / ".kimi-code" / "FIXTURE_MARK").write_text("1")
        self.binp = self.t / "fake_kimi"
        self.binp.write_text(FAKE_KIMI)
        self.binp.chmod(self.binp.stat().st_mode | stat.S_IXUSR)
        self.sb = C.seal_binary(self.binp)
        self.acct = "/home/km_fixture_acct"  # a view path only: the fixture is bound there, nothing of the host

    def tearDown(self):
        os.close(self.sb.fd)
        shutil.rmtree(self.t)

    def plan(self, name):
        p = C.Plan(binary=self.sb, fixture_home=str(self.fh), account_home=self.acct, run_name=name)
        C.prepare_fixture(p)
        return p

    # oracle: SPECIFIED (real bwrap run of a fake kimi: IFACES lo, hand-stated CWD, no host top-level dirs, written file in the fixture (tier B))
    def test_sandbox_hides_host_and_writes_land_in_fixture(self):
        cap = C.run(self.plan("run_tb01"), ["probe"], timeout_s=60)
        self.assertEqual(cap.rc, 0, cap.err)
        r = dict(l.split("=", 1) for l in cap.out.splitlines() if "=" in l)
        self.assertEqual(r["IFACES"], "lo,")
        self.assertIn("FIXTURE_MARK", r["KIMI_LS"])
        self.assertEqual(r["CWD"], f"{self.acct}/work/run_tb01")
        top = set(r["TOP"].strip(",").split(","))
        self.assertFalse(top & {"run", "mnt", "var", "media", "srv", "root", "snap", "boot", "sys", "opt"}, top)
        self.assertTrue((self.fh / ".cache" / "kimi-code" / "written").exists())

    # oracle: SPECIFIED (real sandbox probe must be ok with interfaces ['lo'] and the single hand-built needle socket path (tier B))
    def test_probe_ok_on_real_sandbox(self):
        pr = C.sandbox_probe(self.plan("run_tb02"))
        self.assertTrue(pr["ok"], pr)
        self.assertEqual(pr["interfaces"], ["lo"])
        self.assertEqual(pr["sockets"], [f"{self.acct}/{C.NEEDLE_DIR}/{C.NEEDLE_SOCK}"])

    # oracle: SPECIFIED (F1 end to end: after the source is swapped, the sealed fake still prints literal 'fake-original hello')
    def test_sealed_bytes_run_after_source_swap(self):  # F1 end to end
        self.binp.write_text("#!/bin/sh\necho SWAPPED\n")
        cap = C.run(self.plan("run_tb03"), ["hello"], timeout_s=60)
        self.assertEqual(cap.out.strip(), "fake-original hello", cap.err)

    # oracle: SPECIFIED (real-sandbox measurement: rc 0 and every side-channel verdict True (hand-stated requirement R2-05))
    def test_side_channels_closed_on_real_sandbox(self):  # R2-05, measured inside the real sandbox
        pr = C.sandbox_probe(self.plan("run_tb07"))
        self.assertEqual(pr["rc_side_channels"], 0, pr["err"])
        self.assertEqual(pr["side_channels"], {k: True for k in pr["side_channels"]}, pr["side_channels"])

    # oracle: INVARIANT (real hostile fake kimi plants symlinks; independent inotify witness counts 0 opens of the host target and 1 after the positive control)
    def test_planted_symlinks_are_never_followed_by_the_host(self):  # R2-01 end to end, with a witness
        target = self.t / "host_credential.json"
        target.write_text('{"refresh_token": "RVNEEDLE-tb"}')
        w = OpenWitness(target)
        try:
            cap = C.run(self.plan("run_tb06"), ["plant", str(target)], timeout_s=60)
            self.assertEqual(cap.out.strip(), "planted", cap.err)
            self.assertTrue((self.fh / C.CANARY_HOOK_LOG).is_symlink())
            with self.assertRaises(C.Unsafe):
                C.read_beneath(self.fh, C.CANARY_HOOK_LOG)
            with self.assertRaises(C.Unsafe):
                C.walk_wires(self.fh)
            self.assertEqual(w.count(), 0)
            target.read_text()
            self.assertEqual(w.count(), 1)  # positive control: the witness sees a real open
        finally:
            w.close()

    # oracle: SPECIFIED (hand-stated class table for 20 token lists (hidden roots no, builtin no, ~ forms exp, bare, rel) run through the real sandbox resolver)
    def test_resolution_is_decided_inside_the_sandbox(self):  # R2-04: hidden roots, other homes, bare names, ~ forms
        (self.fh / ".kmc.py").write_text("print(1)\n")
        a = self.acct
        cases = [
            (["/usr/bin/python3", "-I", f"{a}/.kmc.py"], ["lit", "flag", "lit"]),  # the canary control needle
            (["/opt/jev/bin/server"], ["no"]), (["/snap/bin/jev"], ["no"]), (["/var/lib/jev/run"], ["no"]),
            (["/mnt/data/jev"], ["no"]), (["/home/other_user/bin/jev"], ["no"]), (["/run/user/1000/jev"], ["no"]),
            (["km-not-on-path-xyz"], ["no"]), (["sh"], ["lit"]),
            (["python3", "-m", "jev_mod"], ["lit", "flag", "bare"]),  # F-A: a bare module is never "resolved"
            (["/usr/bin/python3", "-m", "km_r4_absent_module_zz"], ["lit", "flag", "bare"]),
            (["/usr/bin/python3", "km_r4_absent_script.py"], ["lit", "bare"]),
            (["cd"], ["no"]),  # a shell builtin is not an executable kimi could spawn
            (["~/.kmc.py"], ["exp"]), (["$HOME/.kmc.py"], ["exp"]), (["${HOME}/.kmc.py"], ["exp"]),
            (["~/bin/missing"], ["no"]), (["bin/jev"], ["rel"]), (["/usr/bin/python3", "--cfg=a/b"], ["lit", "rel"]),
            (["/usr/bin/python3", f"{a}/missing.py"], ["lit", "no"]),
        ]
        p = self.plan("run_tb08")
        for tokens, want in cases:
            with self.subTest(tokens=tokens):
                self.assertEqual(C.resolve_in_sandbox(p, tokens), want)

    def _probe_with_host_socket(self, base, name):
        extra = pathlib.Path(tempfile.mkdtemp(prefix=".kmtb_sock_", dir=base))
        try:
            os.mknod(extra / "agent.sock", stat.S_IFSOCK | 0o600)  # a socket inode; no path-length limit
            orig = C.ROOT_RO_BINDS
            try:
                C.ROOT_RO_BINDS = orig + (str(extra),)
                return extra, C.sandbox_probe(self.plan(name))
            finally:
                C.ROOT_RO_BINDS = orig
        finally:
            shutil.rmtree(extra)

    # oracle: SPECIFIED (control needle on the real path: a host socket bound in by the test must make ok False and appear in sockets)
    def test_probe_needle_catches_a_host_socket(self):  # control needle on the real path: a socket bound in IS found
        # Planted OUTSIDE /tmp on purpose (F11): the sandbox mounts its own tmpfs on /tmp, so a host path under /tmp is
        # shadowed by design. R2-13: the directory comes from the runner (KM_TB_HOST_DIR, a mktemp root it cleans),
        # never the source tree.
        base = os.environ.get("KM_TB_HOST_DIR", "")
        if not base or not os.path.isdir(base) or os.path.realpath(base).startswith("/tmp"):
            self.skipTest("KM_TB_HOST_DIR unset, missing or under /tmp: the runner provides it")
        extra, pr = self._probe_with_host_socket(base, "run_tb04")
        self.assertFalse(pr["ok"])
        self.assertIn(str(extra / "agent.sock"), pr["sockets"])

    # oracle: SPECIFIED (design requirement: a host socket under /tmp is shadowed by the sandbox tmpfs, so it must not appear and probe stays ok)
    def test_host_path_under_tmp_is_shadowed(self):  # the guarantee the placement above relies on
        extra, pr = self._probe_with_host_socket("/tmp", "run_tb05")
        self.assertNotIn(str(extra / "agent.sock"), pr["sockets"])
        self.assertTrue(pr["ok"], pr)


if __name__ == "__main__":
    unittest.main()
