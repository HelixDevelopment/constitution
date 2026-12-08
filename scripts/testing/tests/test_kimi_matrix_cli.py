"""CLI tests. Tier A: arming/refusal rules and the whole default-mode run with an injected RECORDING runner
(no process is started), proving that every kimi invocation the CLI plans is offline and credential-free,
whatever HOME is. Tier B (KM_TIER_B=1): an end-to-end run in the real sandbox with a FAKE kimi."""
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
from kimi_matrix import cli, collect as C  # noqa: E402

FX = pathlib.Path(__file__).resolve().parent / "fixtures" / "kimi_matrix"
HOSTCFG = """default_model = "kimi-code/k3"
[providers."managed:kimi-code"]
type = "kimi"
api_key = "sk-SHOULD-NEVER-LEAVE-1234567890"
base_url = "https://api.kimi.ai/coding/v1"
[providers."managed:kimi-code".oauth]
storage = "file"
key = "oauth/kimi-code-env-0000000000000000"
oauth_host = "https://auth.kimi.ai"
[[hooks]]
event = "PreToolUse"
command = "bash /x/jev-gate.sh"
[mcp_servers.jev]
command = "python3"
"""


def make_acct(root):
    acct = pathlib.Path(root, "acct")
    k = acct / ".kimi-code"
    (k / "bin").mkdir(parents=True)
    (k / "credentials").mkdir()
    (k / "config.toml").write_text(HOSTCFG)
    (k / "region").write_text("global")
    (k / "credentials" / "kimi-code-env-0000000000000000.json").write_text(json.dumps({"access_token": "a.b.c", "expires_at": 4000000000}))
    trap = k / "bin" / "kimi"
    trap.write_text("#!/bin/sh\nexit 97\n")
    trap.chmod(0o755)
    return acct


class Recorder:
    """Stands in for subprocess.run: records argv and answers with real captured shapes. Starts nothing."""
    def __init__(self):
        self.calls = []

    def __call__(self, argv, **kw):
        self.calls.append((list(argv), kw))
        if "/bin/sh" in argv:
            return subprocess.CompletedProcess(argv, 0, "IFACES=lo,\nENV=" + ",".join(sorted(C.ALLOW_ENV)) + ",\nCRED=0\n", "")
        args = argv[len(argv) - argv[::-1].index(C.BIN_VIEW):]  # after the LAST BIN_VIEW (the first is the bind target)
        sub = args[0] if args else ""
        out = {"--version": "v291_version.out", "doctor": "v291_doctor_host_snapshot.out", "provider": "v291_provider_list_host_snapshot.out",
               "acp": "v291_acp_initialize.out", "-p": "v291_p_no_credential.out"}.get(sub)
        return subprocess.CompletedProcess(argv, 1 if sub == "-p" else 0, (FX / out).read_text() if out else "", "")


class TierARefusals(unittest.TestCase):
    def setUp(self):
        self.t = pathlib.Path(tempfile.mkdtemp(prefix="kmcli_"))
        self.acct = make_acct(self.t)
        self.repo = self.t / "repo"
        (self.repo / "docs" / "qa").mkdir(parents=True)

    def tearDown(self):
        shutil.rmtree(self.t)

    def main(self, *argv, runner=None):
        return cli.main(list(argv), runner=runner or Recorder(), acct=str(self.acct), repo_root=self.repo, scratch_base=str(self.t))

    def test_budget_without_live_refused(self):
        self.assertEqual(self.main("--budget", "1", "--evid-dir", str(self.t / "e")), 3)

    def test_negative_or_junk_budget_refused(self):
        self.assertEqual(self.main("--budget", "-1", "--evid-dir", str(self.t / "e")), 3)
        with self.assertRaises(SystemExit):
            self.main("--budget", "x")

    def test_live_needs_budget_approval_and_pin(self):
        e = str(self.t / "e")
        self.assertEqual(self.main("--live", "--evid-dir", e), 3)
        self.assertEqual(self.main("--live", "--budget", "1", "--evid-dir", e), 3)
        tok = self.t / "tok"
        tok.write_text("wrong")
        self.assertEqual(self.main("--live", "--budget", "1", "--approval", str(tok), "--pin-sha", "0" * 64, "--evid-dir", e), 3)
        self.assertTrue(tok.exists())  # a refused token is not consumed

    def real_sha(self):
        import hashlib
        return hashlib.sha256((self.acct / ".kimi-code" / "bin" / "kimi").read_bytes()).hexdigest()

    def test_live_pin_mismatch_refused_even_with_valid_token(self):  # mutation L03
        tok = self.t / "tok"
        tok.write_text(cli.approval_text(self.real_sha(), 1))  # token valid for the real binary
        r = Recorder()
        self.assertEqual(self.main("--live", "--budget", "1", "--approval", str(tok), "--pin-sha", "0" * 64,
                                   "--evid-dir", str(self.t / "e"), runner=r), 3)
        self.assertEqual(r.calls, [])  # nothing ran
        self.assertTrue(tok.exists())

    def test_live_wrong_token_refused_even_with_correct_pin(self):  # mutation L04
        for text in ("wrong", cli.approval_text(self.real_sha(), 2), cli.approval_text("0" * 64, 1)):
            tok = self.t / "tok"
            tok.write_text(text)
            r = Recorder()
            self.assertEqual(self.main("--live", "--budget", "1", "--approval", str(tok), "--pin-sha", self.real_sha(),
                                       "--evid-dir", str(self.t / "e"), runner=r), 3, text)
            self.assertEqual(r.calls, [])
            self.assertTrue(tok.exists())

    def test_override_needs_evid_dir_outside_docs_qa(self):
        self.assertEqual(self.main("--kimi-home", str(self.acct / ".kimi-code")), 3)
        self.assertEqual(self.main("--bin", "/x/kimi", "--evid-dir", str(self.repo / "docs" / "qa" / "x")), 3)

    def test_evid_dir_must_be_new(self):
        e = self.t / "e"
        e.mkdir()
        self.assertEqual(self.main("--evid-dir", str(e)), 3)


class TierADefaultRunIsOffline(unittest.TestCase):
    """R5-I1 class closure: whatever target the CLI resolves (here the account's own binary path, i.e. what a
    HOME-from-passwd mutant would pick), every planned kimi invocation is offline and has no credential."""
    def setUp(self):
        self.t = pathlib.Path(tempfile.mkdtemp(prefix="kmcli_"))
        self.acct = make_acct(self.t)
        self.repo = self.t / "repo"
        (self.repo / "docs" / "qa").mkdir(parents=True)
        self.rec = Recorder()
        self.ev = self.t / "evid"
        self.rc = cli.main(["--evid-dir", str(self.ev)], runner=self.rec, acct=str(self.acct), repo_root=self.repo, scratch_base=str(self.t))

    def tearDown(self):
        shutil.rmtree(self.t)

    def test_every_invocation_offline_sandboxed_clean_env(self):
        self.assertTrue(self.rec.calls)
        for argv, kw in self.rec.calls:
            self.assertEqual(argv[0], "bwrap")
            self.assertIn("--unshare-net", argv)
            self.assertIn("--clearenv", argv)
            self.assertEqual(kw["env"], {"PATH": C.HOST_PATH})

    def test_real_binary_only_bound_readonly(self):
        real = str(self.acct / ".kimi-code" / "bin" / "kimi")
        for argv, _ in self.rec.calls:
            self.assertEqual([argv[n - 1] for n in range(1, len(argv)) if argv[n] == real], ["--ro-bind"])

    def test_no_fixture_ever_held_a_credential_or_secret(self):
        homes = {argv[argv.index("--bind") + 1] for argv, _ in self.rec.calls}
        self.assertTrue(homes)
        for h in homes:
            self.assertFalse(pathlib.Path(h).exists(), "scratch homes are removed after the run")
        summ = json.loads((self.ev / "summary.json").read_text())
        self.assertEqual(summ["model_calls_made"], 0)
        self.assertEqual(summ["network"], "unshared for every kimi invocation")
        self.assertEqual(summ["credentials_in_sandbox"], "never")
        self.assertNotIn("SHOULD-NEVER-LEAVE", (self.ev / "summary.json").read_text())
        self.assertEqual(summ["snapshot"]["api_keys_blanked"], 1)

    def test_real_state_untouched(self):
        cred = self.acct / ".kimi-code" / "credentials" / "kimi-code-env-0000000000000000.json"
        summ = json.loads((self.ev / "summary.json").read_text())
        self.assertEqual(summ["real_state_tripwire"]["credential_unchanged"], True)
        self.assertEqual(cred.read_text(), json.dumps({"access_token": "a.b.c", "expires_at": 4000000000}))

    def test_verdicts_from_recorded_shapes(self):
        summ = json.loads((self.ev / "summary.json").read_text())
        ch = summ["checks"]
        self.assertEqual(ch["K0"]["verdict"], "BLIND")  # the trap binary is not a validated kimi
        self.assertEqual(ch["K1"]["verdict"], "PASS")
        self.assertEqual(ch["K2"]["verdict"], "PASS")
        self.assertEqual(ch["K3"]["verdict"], "PASS")
        self.assertEqual(ch["K4"]["verdict"], "NOT_RUN_BUDGET_ZERO")
        self.assertEqual(ch["K5"]["verdict"], "NOT_RUN_BUDGET_ZERO")
        self.assertEqual(ch["K6"]["verdict"], "BLIND")  # the recorder writes no wire
        self.assertEqual(ch["K8"]["verdict"], "PASS")
        self.assertEqual(ch["K9"]["verdict"], "PASS")  # read-only: unexpired access token, no refresh token
        self.assertEqual(self.rc, 2)
        for k, v in ch.items():
            self.assertEqual(json.loads((self.ev / f"{k}.json").read_text()), v)
            import hashlib
            self.assertEqual((self.ev / f"{k}.json.sha256").read_text().strip(), hashlib.sha256((self.ev / f"{k}.json").read_bytes()).hexdigest())

    def test_static_iterations_recorded(self):
        summ = json.loads((self.ev / "summary.json").read_text())
        self.assertEqual(summ["checks"]["K1"]["iterations"], ["PASS"] * 3)
        self.assertEqual(sum(1 for a, _ in self.rec.calls if a[-1] == "doctor"), 3)
        self.assertEqual(sum(1 for a, _ in self.rec.calls if "-p" in a), 3)


class TierANondeterminism(unittest.TestCase):
    def test_flapping_check_fails(self):
        t = pathlib.Path(tempfile.mkdtemp(prefix="kmcli_"))
        try:
            acct = make_acct(t)
            n = {"d": 0}
            base = Recorder()

            def flappy(argv, **kw):
                r = base(argv, **kw)
                if argv[-1] == "doctor":
                    n["d"] += 1
                    if n["d"] == 2:
                        return subprocess.CompletedProcess(argv, 1, r.stdout, "")
                return r
            ev = t / "e"
            cli.main(["--evid-dir", str(ev)], runner=flappy, acct=str(acct), repo_root=t, scratch_base=str(t))
            k1 = json.loads((ev / "K1.json").read_text())
            self.assertEqual((k1["verdict"], k1["iterations"]), ("FAIL", ["PASS", "FAIL", "PASS"]))
        finally:
            shutil.rmtree(t)


class TierAGuards(unittest.TestCase):
    def setUp(self):
        self.t = pathlib.Path(tempfile.mkdtemp(prefix="kmcli_"))
        self.acct = make_acct(self.t)

    def tearDown(self):
        shutil.rmtree(self.t)

    def test_failed_sandbox_probe_runs_nothing_else(self):
        base = Recorder()

        def leaky(argv, **kw):
            r = base(argv, **kw)
            if "/bin/sh" in argv:
                return subprocess.CompletedProcess(argv, 0, r.stdout.replace("IFACES=lo,", "IFACES=eth0,lo,"), "")
            return r
        ev = self.t / "e"
        rc = cli.main(["--evid-dir", str(ev)], runner=leaky, acct=str(self.acct), repo_root=self.t, scratch_base=str(self.t))
        s = json.loads((ev / "summary.json").read_text())
        self.assertEqual(rc, 2)
        for k in ("K1", "K2", "K3", "K6", "K7", "K8", "K9", "K10"):
            self.assertEqual(s["checks"][k]["verdict"], "BLIND", k)
        self.assertEqual([a[-1] for a, _ in base.calls if "/bin/sh" not in a], ["--version"])

    def test_real_state_change_is_a_fail(self):
        base = Recorder()
        cfg = self.acct / ".kimi-code" / "config.toml"

        def toucher(argv, **kw):
            if argv[-1] == "doctor":
                cfg.write_text(cfg.read_text() + "\n# changed\n")
            return base(argv, **kw)
        ev = self.t / "e"
        rc = cli.main(["--evid-dir", str(ev)], runner=toucher, acct=str(self.acct), repo_root=self.t, scratch_base=str(self.t))
        s = json.loads((ev / "summary.json").read_text())
        self.assertFalse(s["real_state_tripwire"]["all_unchanged"])
        self.assertEqual(s["checks"]["TRIP"]["verdict"], "FAIL")
        self.assertEqual(rc, 1)


class TierAApproval(unittest.TestCase):
    def test_token_text_binds_sha_and_budget(self):
        self.assertNotEqual(cli.approval_text("a" * 64, 1), cli.approval_text("a" * 64, 2))
        self.assertNotEqual(cli.approval_text("a" * 64, 1), cli.approval_text("b" * 64, 1))

    def test_armed_live_plans_exactly_one_networked_call(self):
        import hashlib
        t = pathlib.Path(tempfile.mkdtemp(prefix="kmcli_"))
        try:
            acct = make_acct(t)
            sha = hashlib.sha256((acct / ".kimi-code" / "bin" / "kimi").read_bytes()).hexdigest()
            tok = t / "tok"
            tok.write_text(cli.approval_text(sha, 1))
            rec = Recorder()
            ev = t / "e"
            cli.main(["--live", "--budget", "1", "--approval", str(tok), "--pin-sha", sha, "--evid-dir", str(ev)],
                     runner=rec, acct=str(acct), repo_root=t, scratch_base=str(t), live_base=str(t))
            self.assertFalse(tok.exists())  # one-shot: consumed when armed
            net = [a for a, _ in rec.calls if "--unshare-net" not in a]
            self.assertEqual(len(net), 1)
            self.assertIn("-p", net[0])
            self.assertEqual(sum(1 for a, _ in rec.calls if "-p" in a), 4)  # 3 offline zero-call probes + 1 armed turn
            home = net[0][net[0].index("--bind") + 1]
            self.assertFalse(pathlib.Path(home).exists(), "the live fixture (holding a credential copy) is removed")
            s = json.loads((ev / "summary.json").read_text())
            self.assertEqual(s["model_calls_attempted"], 1)
            self.assertEqual(s["checks"]["K4"]["verdict"], "BLIND")  # the recorder wrote no wire
            self.assertNotIn("a.b.c", (ev / "summary.json").read_text())
        finally:
            shutil.rmtree(t)


FAKE = r"""#!/usr/bin/env python3
# FAKE kimi for tier-B end-to-end tests: emits real captured shapes, runs SessionStart hooks from config.toml,
# and records MCP discovery for every mcp.json server, like kimi 2.9.x does with no network. Never a real kimi.
import json, os, pathlib, subprocess, sys, time, tomllib
FX = pathlib.Path("@FXDIR@")  # absolute host path baked in: the sandbox binds only the binary file itself
a = sys.argv[1:]
kh = pathlib.Path(os.environ["KIMI_CODE_HOME"])
if a[:1] == ["--version"]: print((FX / "v291_version.out").read_text(), end="")
elif a[:1] == ["doctor"]: print((FX / "v291_doctor_host_snapshot.out").read_text(), end="")
elif a[:2] == ["provider", "list"]: print((FX / "v291_provider_list_host_snapshot.out").read_text(), end="")
elif a[:1] == ["acp"]: sys.stdin.read(); print((FX / "v291_acp_initialize.out").read_text(), end="")
elif a[:1] == ["-p"]:
    cfg = tomllib.loads((kh / "config.toml").read_text())
    d = kh / "sessions" / ("wd_" + pathlib.Path.cwd().name + "_0c1e") / "session_x" / "agents" / "main"
    d.mkdir(parents=True)
    ev = [{"type": "metadata", "created_at": int(time.time() * 1000)}]
    mj = kh / "mcp.json"
    for s in (json.loads(mj.read_text()).get("mcpServers", {}) if mj.exists() else {}):
        if not (FX.parent / "DROP_CANARY").exists() or s != "kmcanary":  # env never reaches kimi (--clearenv)
            ev.append({"type": "mcp.tools_discovered", "serverName": s})
    (d / "wire.jsonl").write_text("".join(json.dumps(e) + "\n" for e in ev))
    for h in cfg.get("hooks", []):
        if h.get("event") == "SessionStart": subprocess.run(["/bin/sh", "-c", h["command"]])
    print((FX / "v291_p_no_credential.out").read_text(), end="")
    print((FX / "v291_p_no_credential.err").read_text(), end="", file=sys.stderr)
    sys.exit(1)
"""


@unittest.skipUnless(os.environ.get("KM_TIER_B") == "1" and shutil.which("bwrap"), "tier B needs KM_TIER_B=1 and bwrap")
class TierBEndToEnd(unittest.TestCase):
    def setUp(self):
        self.t = pathlib.Path(tempfile.mkdtemp(prefix="kmcli_tb_"))
        self.kh = self.t / "kh"
        self.kh.mkdir()
        (self.kh / "config.toml").write_text(HOSTCFG)
        (self.kh / "region").write_text("global")
        bd = self.t / "bin"
        bd.mkdir()
        shutil.copytree(FX, bd / "fx")
        self.bin = bd / "kimi"
        self.bin.write_text(FAKE.replace("@FXDIR@", str(bd / "fx")))
        self.bin.chmod(self.bin.stat().st_mode | stat.S_IXUSR)

    def tearDown(self):
        shutil.rmtree(self.t)

    def run_cli(self, drop_canary=False):
        ev = self.t / "evid"
        if drop_canary:
            (self.t / "bin" / "DROP_CANARY").write_text("1")
        rc = cli.main(["--kimi-home", str(self.kh), "--bin", str(self.bin), "--evid-dir", str(ev)], scratch_base=str(self.t))
        return rc, json.loads((ev / "summary.json").read_text())

    def test_zero_call_k6_k7(self):
        rc, s = self.run_cli()
        self.assertTrue(s["sandbox_probe"]["ok"], s["sandbox_probe"])
        self.assertEqual(s["checks"]["K6"]["verdict"], "PROVISIONAL")
        self.assertEqual(s["checks"]["K7"]["verdict"], "FAIL")
        self.assertIn("dead_key_mcp_servers", s["checks"]["K7"]["reason"])
        self.assertEqual(s["checks"]["K9"]["verdict"], "BLIND")  # no credential under the fixture kimi home
        self.assertEqual(s["checks"]["K10"]["reason"], "no_second_account: no sibling kimi home found")  # siblings of --kimi-home only
        for k in ("K1", "K2", "K8"):
            self.assertEqual(s["checks"][k]["verdict"], "PASS", k)
        self.assertEqual(rc, 1)

    def test_jev_in_mcp_json_loads(self):
        (self.kh / "mcp.json").write_text(json.dumps({"mcpServers": {"jev": {"command": "python3"}}}))
        _, s = self.run_cli()
        self.assertEqual(s["checks"]["K7"]["verdict"], "PROVISIONAL")

    def test_canary_needle_blind(self):
        _, s = self.run_cli(drop_canary=True)
        self.assertEqual(s["checks"]["K7"]["verdict"], "BLIND")


if __name__ == "__main__":
    unittest.main()
