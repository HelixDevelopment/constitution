"""Collector tests. Tier A (pure): argv/env/plan invariants that make spend and real-state writes impossible.
Tier B (KM_TIER_B=1, real bwrap, FAKE kimi script): the sandbox really hides the account home, has no network,
passes exactly the allowlisted env, and lands every kimi write in the fixture. No test runs a real kimi binary."""
import json
import os
import pathlib
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
from kimi_matrix import collect as C  # noqa: E402

ACCT = "/home/acct"


def plan(**kw):
    base = dict(bin_path="/opt/k/kimi", fixture_home="/scr/fh", account_home=ACCT, run_name="run_ab12", net=False, ro_binds=())
    base.update(kw)
    return C.Plan(**base)


class TierAArgv(unittest.TestCase):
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

    def test_offline_argv_invariants(self):
        a = C.bwrap_argv(plan(), ["-p", "OK"])
        self.assertEqual(a[0], "bwrap")
        self.assertIn("--unshare-net", a)
        self.assertIn("--die-with-parent", a)
        self.assertIn("--clearenv", a)
        i = a.index("--bind")
        self.assertEqual(a[i + 1:i + 3], ["/scr/fh", ACCT])  # the account home is replaced by the fixture
        j = a.index("--ro-bind", a.index("--tmpfs"))
        self.assertEqual(a[j + 1:j + 3], ["/opt/k/kimi", C.BIN_VIEW])
        self.assertEqual(a[-3:], [C.BIN_VIEW, "-p", "OK"])
        self.assertEqual(a[a.index("--chdir") + 1], f"{ACCT}/work/run_ab12")
        for k, v in C.child_env(ACCT).items():
            self.assertIn(["--setenv", k, v], [a[n:n + 3] for n in range(len(a))])

    def test_bind_order_home_before_binary(self):
        a = C.bwrap_argv(plan(), ["doctor"])
        self.assertLess(a.index("--bind"), a.index(C.BIN_VIEW))

    def test_live_drops_only_unshare_net(self):
        off, on = C.bwrap_argv(plan(), ["x"]), C.bwrap_argv(plan(net=True), ["x"])
        self.assertEqual([t for t in off if t != "--unshare-net"], on)

    def test_never_binds_real_kimi_home(self):
        realbin = ACCT + "/.kimi-code/bin/kimi"
        for p in (plan(bin_path=realbin), plan(bin_path=realbin, net=True)):
            a = C.bwrap_argv(p, ["x"])
            srcs = [(a[n], a[n + 1]) for n in range(len(a) - 1) if a[n] in ("--bind", "--ro-bind", "--dev-bind")]
            under = [s for s in srcs if s[1] == ACCT or s[1].startswith(ACCT + "/")]
            self.assertEqual(under, [("--ro-bind", realbin)], a)  # only the binary, read-only, from the real home

    def test_rejects_unsafe_plan(self):
        for bad in (dict(fixture_home=""), dict(account_home=""), dict(account_home="/"), dict(run_name="a/b"),
                    dict(run_name=""), dict(fixture_home=ACCT), dict(fixture_home=ACCT + "/x"), dict(bin_path=""),
                    dict(ro_binds=((ACCT + "/.kimi-code/credentials", "/tmp/c"),)), dict(ro_binds=(("/opt/c", ACCT + "/c"),))):
            with self.assertRaises(ValueError, msg=bad):
                C.bwrap_argv(plan(**bad), ["x"])

    def test_timeout_is_capture_not_crash(self):
        def runner(*a, **k):
            raise subprocess.TimeoutExpired(cmd="x", timeout=1)
        cap = C.run(plan(), ["x"], timeout_s=1, runner=runner)
        self.assertEqual((cap.rc, cap.timed_out), (None, True))

    def test_oserror_is_capture_not_crash(self):
        def runner(*a, **k):
            raise OSError("no bwrap")
        self.assertIsNone(C.run(plan(), ["x"], runner=runner).rc)

    def test_runner_receives_clean_env(self):
        seen = {}

        def runner(argv, **k):
            seen.update(k)
            return subprocess.CompletedProcess(argv, 0, "o", "e")
        C.run(plan(), ["x"], runner=runner)
        self.assertEqual(seen["env"], {"PATH": C.HOST_PATH})
        self.assertEqual(seen["timeout"], 60)

    def test_snapshot_blanks_api_keys_and_skips_credentials(self):
        with tempfile.TemporaryDirectory() as t:
            src, dst = pathlib.Path(t, "src"), pathlib.Path(t, "dst")
            (src / "credentials").mkdir(parents=True)
            (src / "credentials" / "c.json").write_text("{}")
            (src / "config.toml").write_text('a = 1\n[p]\napi_key = "sk-SECRETSECRET"\n  api_key="x"\n')
            (src / "region").write_text("global")
            (src / "mcp.json").write_text("{}")
            info = C.snapshot_kimi_home(src, dst)
            self.assertEqual(info["api_keys_blanked"], 2)
            self.assertNotIn("SECRET", (dst / "config.toml").read_text())
            self.assertFalse((dst / "credentials").exists())
            self.assertEqual(sorted(info["copied"]), ["config.toml", "mcp.json", "region"])

    def test_canaries_merge_and_preserve(self):
        with tempfile.TemporaryDirectory() as t:
            k = pathlib.Path(t)
            (k / "config.toml").write_text('[[hooks]]\nevent = "PreToolUse"\ncommand = "jev-gate"\n')
            (k / "mcp.json").write_text('{"mcpServers":{"jev":{"command":"x"}}}')
            C.add_canaries(k, "/v/home", "/v/canary.py")
            import tomllib
            cfg = tomllib.loads((k / "config.toml").read_text())
            self.assertEqual([h["event"] for h in cfg["hooks"]], ["PreToolUse", "SessionStart"])
            mj = json.loads((k / "mcp.json").read_text())
            self.assertEqual(sorted(mj["mcpServers"]), ["jev", C.CANARY_MCP])

    def test_canaries_refuse_foreign_mcp_json(self):
        with tempfile.TemporaryDirectory() as t:
            k = pathlib.Path(t)
            (k / "config.toml").write_text("")
            (k / "mcp.json").write_text("[1]")
            with self.assertRaises(ValueError):
                C.add_canaries(k, "/v/home", "/v/canary.py")

    def test_readonly_credential_read(self):
        with tempfile.TemporaryDirectory() as t:
            p = pathlib.Path(t, "c.json")
            p.write_text('{"expires_at": 5}')
            os.chmod(p, 0o400)
            d, st = C.read_json_readonly(p)
            self.assertEqual(d, {"expires_at": 5})
            self.assertEqual(st, C.stat_sig(p))
            self.assertEqual(C.read_json_readonly(pathlib.Path(t, "nope.json")), (None, None))
            pathlib.Path(t, "bad.json").write_text("{")
            self.assertEqual(C.read_json_readonly(pathlib.Path(t, "bad.json"))[0], None)


FAKE_KIMI = r"""#!/bin/sh
# FAKE kimi for tier-B sandbox tests. Records what it can see; never a real kimi.
case "$1" in
 probe)
   echo "IFACES=$(tail -n +3 /proc/net/dev | cut -d: -f1 | tr -d ' ' | sort | tr '\n' ,)"
   echo "ENV=$(env | cut -d= -f1 | sort | tr '\n' ,)"
   echo "HOME_LS=$(ls -A "$HOME" | sort | tr '\n' ,)"
   echo "CWD=$PWD"
   mkdir -p "$HOME/.cache/kimi-code" && echo x > "$HOME/.cache/kimi-code/written"
   echo "KIMI_LS=$(ls -A "$KIMI_CODE_HOME" | sort | tr '\n' ,)"
   ;;
 *) echo "fake $*";;
esac
"""


@unittest.skipUnless(os.environ.get("KM_TIER_B") == "1" and shutil.which("bwrap"), "tier B needs KM_TIER_B=1 and bwrap")
class TierBRealSandbox(unittest.TestCase):
    def setUp(self):
        self.t = pathlib.Path(tempfile.mkdtemp(prefix="kmtb_"))
        self.fh = self.t / "fh"
        (self.fh / ".kimi-code").mkdir(parents=True)
        (self.fh / ".kimi-code" / "FIXTURE_MARK").write_text("1")
        self.bin = self.t / "fake_kimi"
        self.bin.write_text(FAKE_KIMI)
        self.bin.chmod(self.bin.stat().st_mode | stat.S_IXUSR)
        self.acct = C.account_home()

    def tearDown(self):
        shutil.rmtree(self.t)

    def run_probe(self, net=False):
        p = C.Plan(bin_path=str(self.bin), fixture_home=str(self.fh), account_home=self.acct, run_name="run_tb01", net=net, ro_binds=())
        C.prepare_fixture(p)
        cap = C.run(p, ["probe"], timeout_s=30)
        self.assertEqual(cap.rc, 0, cap.err)
        return dict(l.split("=", 1) for l in cap.out.splitlines() if "=" in l)

    def test_sandbox_hides_account_home_and_network(self):
        r = self.run_probe()
        self.assertEqual(r["IFACES"], "lo,")
        self.assertTrue(set(C.ALLOW_ENV) <= set(r["ENV"].strip(",").split(",")), r["ENV"])
        self.assertTrue(set(r["ENV"].strip(",").split(",")) <= set(C.ALLOW_ENV) | {"PWD", "SHLVL", "OLDPWD", "_"}, r["ENV"])
        self.assertIn("FIXTURE_MARK", r["KIMI_LS"])
        self.assertNotIn("credentials", r["KIMI_LS"])
        self.assertEqual(r["CWD"], f"{self.acct}/work/run_tb01")
        self.assertTrue((self.fh / ".cache" / "kimi-code" / "written").exists())  # writes land in the fixture
        self.assertFalse(pathlib.Path(self.acct, ".cache", "kimi-code", "written").exists())

    def test_probe_helper_agrees(self):
        p = C.Plan(bin_path=str(self.bin), fixture_home=str(self.fh), account_home=self.acct, run_name="run_tb02", net=False, ro_binds=())
        pr = C.sandbox_probe(p)
        self.assertTrue(pr["ok"], pr)
        self.assertEqual(pr["interfaces"], ["lo"])

    def test_probe_detects_network(self):  # control needle: the probe must see a network when one is there
        p = C.Plan(bin_path=str(self.bin), fixture_home=str(self.fh), account_home=self.acct, run_name="run_tb03", net=True, ro_binds=())
        pr = C.sandbox_probe(p)
        self.assertFalse(pr["ok"])
        self.assertNotEqual(pr["interfaces"], ["lo"])


if __name__ == "__main__":
    unittest.main()
