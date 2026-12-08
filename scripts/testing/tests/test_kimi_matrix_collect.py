"""Collector tests. Tier A (no sandbox started): argv/env/plan invariants, binary sealing (F1), snapshot redaction
by parser (F8), and the sandbox-probe verdict logic over injected outputs (reviewer R02-R04, R08, R12; F7).
Tier B (KM_TIER_B=1, real bwrap, FAKE kimi script): the sandbox really hides the host, has no network, shows no
host socket and no credential path, and runs the SEALED binary bytes even when the source file is replaced after
sealing. No test runs a real kimi binary."""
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
import tomllib
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
from kimi_matrix import collect as C  # noqa: E402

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


class TierAArgv(Base):
    def test_env_is_exact_allowlist(self):
        env = C.child_env(ACCT)
        self.assertEqual(sorted(env), sorted(C.ALLOW_ENV))
        self.assertEqual(env["HOME"], ACCT)
        self.assertEqual(env["KIMI_CODE_HOME"], ACCT + "/.kimi-code")
        self.assertEqual(env["KIMI_CODE_NO_AUTO_UPDATE"], "1")

    def test_ambient_env_never_reaches_child(self):
        os.environ["KIMI_CODE_BASE_URL"] = "http://evil"
        os.environ["NODE_OPTIONS"] = "--require /x"
        try:
            env = C.child_env(ACCT)
            self.assertNotIn("KIMI_CODE_BASE_URL", env)
            self.assertNotIn("NODE_OPTIONS", env)
        finally:
            del os.environ["KIMI_CODE_BASE_URL"], os.environ["NODE_OPTIONS"]

    def test_isolation_flags_present(self):  # reviewer R08, R12 and C01/C02
        a = C.bwrap_argv(self.plan(), ["-p", "OK"], bin_fd=9)
        for f in ("--unshare-net", "--unshare-pid", "--unshare-ipc", "--die-with-parent", "--new-session", "--clearenv"):
            self.assertEqual(a.count(f), 1, f)

    def test_minimal_root_never_binds_host_root_or_run(self):  # F7: no '/', /run, /mnt, /home, /var or host /tmp
        a = C.bwrap_argv(self.plan(), ["x"], bin_fd=9)
        binds = [(a[n], a[n + 1], a[n + 2]) for n in range(len(a) - 2)
                 if a[n] in ("--bind", "--ro-bind", "--ro-bind-try", "--dev-bind", "--bind-try")]
        srcs = {s for _, s, _ in binds}
        self.assertNotIn("/", srcs)
        for bad in ("/run", "/mnt", "/home", "/var", "/tmp", "/root", "/media", "/srv", "/opt", "/snap", "/sys"):
            self.assertFalse(any(s == bad or s.startswith(bad + "/") for s in srcs if s != "/scr/fh"), bad)
        self.assertEqual(sorted(s for f, s, _ in binds if f != "--bind"), sorted(C.ROOT_RO_BINDS))
        self.assertEqual([(f, s, v) for f, s, v in binds if f == "--bind"], [("--bind", "/scr/fh", ACCT)])

    def test_binary_passed_by_fd_into_sandbox_tmpfs(self):  # F1: never bound by path
        a = C.bwrap_argv(self.plan(), ["-p", "OK"], bin_fd=9)
        i = a.index("--file")
        self.assertEqual(a[i - 2:i + 3], ["--perms", "0555", "--file", "9", C.BIN_VIEW])
        self.assertLess(a.index("--tmpfs"), i)
        self.assertEqual(a[-3:], [C.BIN_VIEW, "-p", "OK"])

    def test_home_replaced_and_chdir(self):
        a = C.bwrap_argv(self.plan(), ["doctor"], bin_fd=9)
        self.assertEqual(a[a.index("--chdir") + 1], f"{ACCT}/work/run_ab12")
        for k, v in C.child_env(ACCT).items():
            self.assertIn(["--setenv", k, v], [a[n:n + 3] for n in range(len(a))])

    def test_rejects_unsafe_plan(self):
        for bad in (dict(fixture_home=""), dict(account_home=""), dict(account_home="/"), dict(run_name="a/b"),
                    dict(run_name=""), dict(fixture_home=ACCT), dict(fixture_home=ACCT + "/x"), dict(binary=None)):
            with self.assertRaises(ValueError, msg=bad):
                C.bwrap_argv(self.plan(**bad), ["x"], bin_fd=9)

    def test_no_network_option_exists(self):  # the live plan is gone (F2): Plan has no 'net' field
        self.assertNotIn("net", {f.name for f in dataclasses.fields(C.Plan)})


class TierASealing(Base):  # F1: check-vs-use closed by an immutable sealed copy and a per-call hash through the fd
    def test_seal_hashes_the_copy_and_refuses_writes(self):
        import hashlib
        self.assertEqual(self.sb.sha256, hashlib.sha256(b"#!/bin/sh\necho sealed\n").hexdigest())
        with self.assertRaises(OSError) as e:
            os.pwrite(self.sb.fd, b"X", 0)
        self.assertEqual(e.exception.errno, errno.EPERM)
        with self.assertRaises(OSError):
            os.ftruncate(self.sb.fd, 0)

    def test_source_change_after_seal_does_not_change_sealed_bytes(self):
        (self.t / "bin_src").write_text("#!/bin/sh\necho SWAPPED\n")
        fd, sha = C.open_verified(self.sb)
        try:
            self.assertEqual(sha, self.sb.sha256)
            self.assertIn(b"sealed", os.pread(fd, 100, 0))
        finally:
            os.close(fd)

    def test_each_call_gets_fresh_fd_at_offset_zero(self):
        seen = []

        def runner(argv, **kw):
            fd = int(argv[argv.index("--file") + 1])
            seen.append((fd, kw["pass_fds"], os.lseek(fd, 0, os.SEEK_CUR)))
            return subprocess.CompletedProcess(argv, 0, "", "")
        for _ in range(2):
            C.run(self.plan(), ["x"], runner=runner)
        self.assertEqual(len(seen), 2)
        for fd, passed, off in seen:
            self.assertEqual((passed, off), ((fd,), 0))
            self.assertNotEqual(fd, self.sb.fd)
            with self.assertRaises(OSError):  # closed after the call
                os.fstat(fd)

    def test_sha_mismatch_refuses_without_starting_anything(self):
        calls = []
        bad = C.SealedBinary(fd=self.sb.fd, sha256="0" * 64, size=self.sb.size)
        cap = C.run(self.plan(binary=bad), ["x"], runner=lambda *a, **k: calls.append(a))
        self.assertEqual((cap.rc, cap.err), (None, "binary_sha_mismatch"))
        self.assertEqual(calls, [])

    def test_timeout_and_oserror_are_captures(self):
        def to(*a, **k):
            raise subprocess.TimeoutExpired(cmd="x", timeout=1)

        def oe(*a, **k):
            raise OSError("no bwrap")
        self.assertEqual(C.run(self.plan(), ["x"], timeout_s=1, runner=to).timed_out, True)
        self.assertIsNone(C.run(self.plan(), ["x"], runner=oe).rc)

    def test_runner_receives_clean_env(self):
        seen = {}

        def runner(argv, **k):
            seen.update(k)
            return subprocess.CompletedProcess(argv, 0, "o", "e")
        C.run(self.plan(), ["x"], runner=runner)
        self.assertEqual(seen["env"], {"PATH": C.HOST_PATH})
        self.assertEqual(seen["timeout"], 60)


def good_probe_out(acct):
    nd = f"{acct}/{C.NEEDLE_DIR}"
    return ("IFACES=lo,\nENV=" + ",".join(sorted(C.ALLOW_ENV)) + ",\n"
            f"SOCKS={nd}/{C.NEEDLE_SOCK},\nCREDS={nd}/credentials/{C.NEEDLE_CRED},\n"
            f"MOUNTS=/,/dev,/dev/null,/dev/pts,/etc,{acct},/proc,/proc/sys,/tmp,/usr,\nPIDS=4\nSID=1\n")


class TierAProbeVerdict(Base):
    """The probe's verdict logic over injected outputs. Every needle must turn the probe not-ok on its own."""
    def probe(self, rc=0, edit=None):
        fh = self.t / "fh"
        out = good_probe_out(ACCT)
        if edit:
            out = edit(out)
        return C.sandbox_probe(self.plan(fixture_home=str(fh)),
                               runner=lambda argv, **k: subprocess.CompletedProcess(argv, rc, out, ""))

    def test_good_output_ok_and_needles_planted(self):
        r = self.probe()
        self.assertTrue(r["ok"], r)
        nd = self.t / "fh" / C.NEEDLE_DIR
        self.assertTrue(stat.S_ISSOCK((nd / C.NEEDLE_SOCK).lstat().st_mode))
        self.assertTrue((nd / "credentials" / C.NEEDLE_CRED).is_file())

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


class TierARedaction(unittest.TestCase):  # F8: parser-based, any depth, any key form, mcp.json env/headers
    SECRETS = ("sk-topLEVELsecret1234567", "sk-QUOTEDsecret12345678", "sk-DOTTEDsecret12345678",
               "sk-INLINEsecret12345678", "ghp-TOKENVALUE987654321", "eyJhbGciOiJIUzI1NiJ9.eyJleHAiOjF9.sig",
               "PASSWORDVALUE-xyz-123456")
    OTHERS = ("envsecret-ABCDEFGH", "hdrsecret-ABCDEFGH", "RT-should-never-copy")
    CFG = '''api_key = "sk-topLEVELsecret1234567"
default_model = "k3"
[providers."managed:kimi-code"]
"api_key" = "sk-QUOTEDsecret12345678"
base_url = "https://api.kimi.ai/coding/v1"
oauth = { key = "oauth/kimi-code-env-1", oauth_host = "https://auth.kimi.ai" }
[services]
search.api_key = "sk-DOTTEDsecret12345678"
fetch = { base_url = "https://x", apiKey = "sk-INLINEsecret12345678" }
[[hooks]]
event = "PreToolUse"
command = "bash /x/jev-gate.sh --auth eyJhbGciOiJIUzI1NiJ9.eyJleHAiOjF9.sig"
[deep.a.b]
access_token = "ghp-TOKENVALUE987654321"
db_password = "PASSWORDVALUE-xyz-123456"
n = 3
ok = true
f = 1.5
list = ["a", "b"]
'''
    MCP = {"mcpServers": {"jev": {"command": "python3", "env": {"JEV_KEY": "envsecret-ABCDEFGH", "PATH": "/usr/bin"},
                                   "headers": {"X-Custom": "hdrsecret-ABCDEFGH"}}}}

    def setUp(self):
        self.t = pathlib.Path(tempfile.mkdtemp(prefix="kmred_"))
        self.src, self.dst = self.t / "src", self.t / "dst"
        (self.src / "credentials").mkdir(parents=True)
        (self.src / "credentials" / "c.json").write_text('{"refresh_token": "RT-should-never-copy"}')
        (self.src / "config.toml").write_text(self.CFG)
        (self.src / "mcp.json").write_text(json.dumps(self.MCP))
        (self.src / "region").write_text("global\n")

    def tearDown(self):
        shutil.rmtree(self.t)

    def all_text(self, root):
        return "".join(p.read_text() for p in pathlib.Path(root).rglob("*") if p.is_file())

    def test_positive_control_secrets_present_before(self):  # control needle: the scan can see every planted secret
        before = self.all_text(self.src)
        for s in self.SECRETS + self.OTHERS:
            self.assertIn(s, before, s)

    def test_no_secret_survives_and_structure_kept(self):
        info = C.snapshot_kimi_home(self.src, self.dst)
        after = self.all_text(self.dst)
        for s in self.SECRETS + self.OTHERS:
            self.assertNotIn(s, after, s)
        self.assertFalse((self.dst / "credentials").exists())
        cfg = tomllib.loads((self.dst / "config.toml").read_text())
        self.assertEqual(cfg["providers"]["managed:kimi-code"]["base_url"], "https://api.kimi.ai/coding/v1")
        self.assertEqual(cfg["providers"]["managed:kimi-code"]["oauth"]["key"], "oauth/kimi-code-env-1")
        self.assertEqual(cfg["providers"]["managed:kimi-code"]["api_key"], "")
        self.assertEqual(cfg["deep"]["a"]["b"], {"access_token": "", "db_password": "", "n": 3, "ok": True, "f": 1.5, "list": ["a", "b"]})
        self.assertEqual(cfg["hooks"][0]["event"], "PreToolUse")
        mj = json.loads((self.dst / "mcp.json").read_text())
        self.assertEqual(mj["mcpServers"]["jev"]["command"], "python3")
        self.assertEqual(mj["mcpServers"]["jev"]["env"], {"JEV_KEY": "", "PATH": ""})
        self.assertGreaterEqual(info["redacted"], 9)
        self.assertEqual(sorted(info["copied"]), ["config.toml", "mcp.json", "region"])

    def test_non_secret_lookalikes_kept(self):  # §11.4.201(1) false-positive guard: names that only contain a word
        (self.src / "config.toml").write_text('max_tokens = 4096\ntoken_budget_note = "x"\n[oauth]\nkey = "oauth/kimi-code"\n'
                                              'storage = "file"\n[m]\nsupport_efforts = ["low"]\n')
        C.snapshot_kimi_home(self.src, self.dst)
        cfg = tomllib.loads((self.dst / "config.toml").read_text())
        self.assertEqual((cfg["max_tokens"], cfg["oauth"]["key"], cfg["m"]["support_efforts"]), (4096, "oauth/kimi-code", ["low"]))

    def test_secret_copied_under_a_plain_key_is_refused(self):  # F8 last line: the post-write leak check
        dup = "plainDUPLICATEsecret-777"  # not secret-shaped, so only the key-based blanking removes it
        (self.src / "config.toml").write_text(f'api_key = "{dup}"\nnote = "{dup}"\n')
        self.assertIn(dup, self.all_text(self.src))  # control needle
        with self.assertRaises(ValueError) as cm:
            C.snapshot_kimi_home(self.src, self.dst)
        self.assertIn("leak check", str(cm.exception))
        self.assertNotIn(dup, self.all_text(self.dst))
        self.assertEqual(sorted(p.name for p in self.dst.iterdir()), [])

    def test_unparseable_config_not_copied(self):  # fail closed: never copy what cannot be redacted
        (self.src / "config.toml").write_text('api_key = "sk-BROKENsecret1234" [[[')
        info = C.snapshot_kimi_home(self.src, self.dst)
        self.assertFalse((self.dst / "config.toml").exists())
        self.assertIn("config.toml", info["skipped_unparseable"])

    def test_toml_writer_round_trip_and_refuses_unknown_types(self):
        import datetime
        d = {"a": "q\"\\\n\x7fé", "b": [1, 2], "c": {"d": {"e": []}}, "t": [{"x": 1, "y": {"z": 2}}, {"x": 2}], "e": {}}
        self.assertEqual(tomllib.loads(C.toml_dumps(d)), d)
        with self.assertRaises(ValueError):
            C.toml_dumps({"when": datetime.date(2026, 1, 1)})

    def test_canaries_merge_and_preserve(self):
        k = self.t / "k"
        k.mkdir()
        (k / "config.toml").write_text('[[hooks]]\nevent = "PreToolUse"\ncommand = "jev-gate"\n')
        (k / "mcp.json").write_text('{"mcpServers":{"jev":{"command":"x"}}}')
        C.add_canaries(k, "/v/home", "/v/canary.py")
        cfg = tomllib.loads((k / "config.toml").read_text())
        self.assertEqual([h["event"] for h in cfg["hooks"]], ["PreToolUse", "SessionStart"])
        self.assertEqual(sorted(json.loads((k / "mcp.json").read_text())["mcpServers"]), ["jev", C.CANARY_MCP])

    def test_canaries_refuse_foreign_mcp_json(self):
        k = self.t / "k"
        k.mkdir()
        (k / "config.toml").write_text("")
        (k / "mcp.json").write_text("[1]")
        with self.assertRaises(ValueError):
            C.add_canaries(k, "/v/home", "/v/canary.py")

    def test_readonly_json_read(self):
        p = self.t / "r.json"
        p.write_text('{"expires_at": 5}')
        os.chmod(p, 0o400)
        d, st = C.read_json_readonly(p)
        self.assertEqual(d, {"expires_at": 5})
        self.assertEqual(st, C.stat_sig(p))
        self.assertEqual(C.read_json_readonly(self.t / "nope.json"), (None, None))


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

    def test_probe_ok_on_real_sandbox(self):
        pr = C.sandbox_probe(self.plan("run_tb02"))
        self.assertTrue(pr["ok"], pr)
        self.assertEqual(pr["interfaces"], ["lo"])
        self.assertEqual(pr["sockets"], [f"{self.acct}/{C.NEEDLE_DIR}/{C.NEEDLE_SOCK}"])

    def test_sealed_bytes_run_after_source_swap(self):  # F1 end to end
        self.binp.write_text("#!/bin/sh\necho SWAPPED\n")
        cap = C.run(self.plan("run_tb03"), ["hello"], timeout_s=60)
        self.assertEqual(cap.out.strip(), "fake-original hello", cap.err)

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

    def test_probe_needle_catches_a_host_socket(self):  # control needle on the real path: a socket bound in IS found
        # Planted OUTSIDE /tmp on purpose (F11): the sandbox mounts its own tmpfs on /tmp after the root binds, so a
        # host path under /tmp is shadowed by design and would make this control needle blind under TMPDIR=/tmp.
        extra, pr = self._probe_with_host_socket(pathlib.Path(__file__).resolve().parent, "run_tb04")
        self.assertFalse(pr["ok"])
        self.assertIn(str(extra / "agent.sock"), pr["sockets"])

    def test_host_path_under_tmp_is_shadowed(self):  # the guarantee the placement above relies on
        extra, pr = self._probe_with_host_socket("/tmp", "run_tb05")
        self.assertNotIn(str(extra / "agent.sock"), pr["sockets"])
        self.assertTrue(pr["ok"], pr)


if __name__ == "__main__":
    unittest.main()
